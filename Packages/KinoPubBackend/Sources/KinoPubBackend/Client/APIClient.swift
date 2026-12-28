//
//  APIClient.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

public class APIClient {
  private let session: URLSessionProtocol
  private let requestBuilder: RequestBuilder
  private let baseUrl: URL
  private var plugins: [APIClientPlugin]
  public let health: ServerHealth
  private let gate: BackgroundGate
  /// Closed while the token is refreshed: other requests wait for the new token (the token requests themselves go).
  public let sessionGate: SessionGate
  /// 401 answers in a row (see `UnauthorizedStreak`).
  public let unauthorizedStreak: UnauthorizedStreak
  private let sleeper: @Sendable (TimeInterval) async throws -> Void
  private let now: @Sendable () -> Date
  private let jitter: @Sendable () -> Double

  public init(baseUrl: String, plugins: [APIClientPlugin] = [], session: URLSessionProtocol = URLSessionImpl(session: .shared),
              health: ServerHealth = ServerHealth(), gate: BackgroundGate = BackgroundGate(),
              sessionGate: SessionGate = SessionGate(),
              unauthorizedStreak: UnauthorizedStreak = UnauthorizedStreak(),
              sleeper: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
              now: @escaping @Sendable () -> Date = { .now },
              jitter: @escaping @Sendable () -> Double = { .random(in: 0..<0.5) }) {
    self.baseUrl = URL(string: baseUrl)!
    self.plugins = plugins
    self.session = session
    self.health = health
    self.gate = gate
    self.sessionGate = sessionGate
    self.unauthorizedStreak = unauthorizedStreak
    self.sleeper = sleeper
    self.now = now
    self.jitter = jitter
    self.requestBuilder = RequestBuilder(baseURL: self.baseUrl)
  }

  public func performRequest<T: Decodable>(with requestData: Endpoint, decodingType: T.Type) async throws -> T {
    guard let request = requestBuilder.build(with: requestData) else {
      throw APIClientError.invalidUrlParams
    }
    // Before the token is read (plugins): a request sent during a refresh would carry the old one.
    if !requestData.path.hasPrefix("/oauth2/") {
      await sessionGate.wait()
    }

    // Each plugin prepares the result of the previous one (it used to start again from the bare request).
    let preparedRequest = plugins.reduce(request) { $1.prepare($0) }
    // Notify plugins
    plugins.forEach { $0.willSend(preparedRequest) }

    let isGet = requestData.method.uppercased() == "GET"
    let advisory = requestData.isAdvisory
    let (data, response): (Data, URLResponse)
    if RequestPriority.current == .background, isGet {
      // Warming work stays quiet while the server is struggling, and takes turns when it is not.
      guard await health.allowsBackground(now: now()) else { throw APIClientError.serverBusy }
      (data, response) = try await gate.run {
        try await self.send(preparedRequest, isIdempotent: !advisory, priority: .background, recordsHealth: !advisory)
      }
    } else {
      (data, response) = try await send(preparedRequest, isIdempotent: isGet && !advisory, priority: .userInitiated,
                                        recordsHealth: !advisory)
    }

    // Notify plugins
    plugins.forEach { $0.didReceive(response, data: data) }
    if !requestData.path.hasPrefix("/oauth2/"), !advisory {
      await unauthorizedStreak.record(status: (response as? HTTPURLResponse)?.statusCode)
    }

    // A rejected call (401 "unauthorized", a 5xx with a JSON body) must not reach the lenient decoders: they accept
    // almost any object and turned such a body into an empty page, which screens showed as "nothing found".
    if let status = (response as? HTTPURLResponse)?.statusCode, status >= 400 {
      if let backendError = try? JSONDecoder().decode(BackendError.self, from: data) {
        throw APIClientError.networkError(backendError)
      }
      throw APIClientError.decodingError(DecodingError.dataCorrupted(
        .init(codingPath: [], debugDescription: "Error status \(status).")))
    }

    return try decode(T.self, from: data, throwDecodingErrorImmediately: false)
  }

  /// Per attempt and in total, so a bad server costs seconds and not minutes (the system default is 60 s per
  /// attempt, and the attempts used to add up).
  struct Budget {
    let attempt: TimeInterval
    let total: TimeInterval
    let retries: Int
    static let user = Budget(attempt: 20, total: 35, retries: 2)
    static let background = Budget(attempt: 25, total: 40, retries: 1)
  }

  /// Sends the request, retrying idempotent calls on transient failures (timeouts, connection loss, 502/503/504)
  /// with a short exponential backoff plus jitter, inside the time budget. The backend is known to return 5xx HTML
  /// pages and to be slow at times.
  /// `isIdempotent: false` sends once (writes, advisory calls); `recordsHealth: false` leaves `ServerHealth` alone.
  private func send(_ request: URLRequest, isIdempotent: Bool, priority: RequestPriority,
                    recordsHealth: Bool = true) async throws -> (Data, URLResponse) {
    let budget = priority == .background ? Budget.background : Budget.user
    let deadline = now().addingTimeInterval(budget.total)
    var attempt = 0
    var retriedUnauthorized = false
    while true {
      var attemptRequest = request
      attemptRequest.timeoutInterval = max(1, min(budget.attempt, deadline.timeIntervalSince(now())))
      let started = now()
      func backoff() -> TimeInterval { Double(attempt) + jitter() }
      do {
        let result = try await session.data(for: attemptRequest)
        let status = (result.1 as? HTTPURLResponse)?.statusCode
        let transient = Self.isTransient(statusCode: status)
        if recordsHealth { await health.record(duration: now().timeIntervalSince(started), failed: transient, now: now()) }
        if isIdempotent, attempt < budget.retries, transient {
          attempt += 1
          let delay = backoff()
          if now().addingTimeInterval(delay) >= deadline { return result }
          try await sleeper(delay)
          continue
        }
        // The server sometimes answers a single call with 401 "unauthorized" on a perfectly valid token (the next
        // identical call succeeds). One retry for reads; a truly rejected token still fails after about a second.
        if isIdempotent, status == 401, !retriedUnauthorized, !Task.isCancelled {
          retriedUnauthorized = true
          try await sleeper(1)
          continue
        }
        return result
      } catch {
        let transient = Self.isTransient(error: error)
        if recordsHealth, !Task.isCancelled { await health.record(duration: now().timeIntervalSince(started), failed: transient, now: now()) }
        guard isIdempotent, attempt < budget.retries, transient, !Task.isCancelled else { throw error }
        attempt += 1
        let delay = backoff()
        if now().addingTimeInterval(delay) >= deadline { throw error }
        try await sleeper(delay)
      }
    }
  }

  static func isTransient(statusCode: Int?) -> Bool {
    guard let statusCode else { return false }
    return [502, 503, 504].contains(statusCode)
  }

  static func isTransient(error: Error) -> Bool {
    var underlying: Error = error
    if case APIClientError.networkError(let inner) = error {
      underlying = inner
    }
    guard let urlError = underlying as? URLError else { return false }
    switch urlError.code {
    case .timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost, .dnsLookupFailed:
      return true
    default:
      return false
    }
  }

  private func decode<T: Decodable>(_ type: T.Type,
                                    from data: Data,
                                    throwDecodingErrorImmediately: Bool) throws -> T where T: Decodable {
    do {
      let result = try JSONDecoder().decode(T.self, from: data)
      return result
    } catch {
      if throwDecodingErrorImmediately {
        throw APIClientError.decodingError(error)
      }

      if let backendError = try? JSONDecoder().decode(BackendError.self, from: data) {
        throw APIClientError.networkError(backendError)
      }

      throw APIClientError.decodingError(error)
    }
  }
}
