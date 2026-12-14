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

  public init(baseUrl: String, plugins: [APIClientPlugin] = [], session: URLSessionProtocol = URLSessionImpl(session: .shared)) {
    self.baseUrl = URL(string: baseUrl)!
    self.plugins = plugins
    self.session = session
    self.requestBuilder = RequestBuilder(baseURL: self.baseUrl)
  }

  public func performRequest<T: Decodable>(with requestData: Endpoint, decodingType: T.Type) async throws -> T {
    guard let request = requestBuilder.build(with: requestData) else {
      throw APIClientError.invalidUrlParams
    }

    // Each plugin prepares the result of the previous one (it used to start again from the bare request).
    let preparedRequest = plugins.reduce(request) { $1.prepare($0) }
    // Notify plugins
    plugins.forEach { $0.willSend(preparedRequest) }

    let (data, response) = try await send(preparedRequest, isIdempotent: requestData.method.uppercased() == "GET")

    // Notify plugins
    plugins.forEach { $0.didReceive(response, data: data) }

    return try decode(T.self, from: data, throwDecodingErrorImmediately: false)
  }

  /// Maximum number of extra attempts for idempotent requests hitting transient failures.
  private let maxRetries = 2

  /// Sends the request, retrying idempotent calls on transient failures (timeouts, connection loss, 502/503/504)
  /// with a short exponential backoff. The backend is known to return 5xx HTML pages and to be slow at times.
  private func send(_ request: URLRequest, isIdempotent: Bool) async throws -> (Data, URLResponse) {
    var attempt = 0
    var retriedUnauthorized = false
    while true {
      do {
        let result = try await session.data(for: request)
        let status = (result.1 as? HTTPURLResponse)?.statusCode
        if isIdempotent, attempt < maxRetries, Self.isTransient(statusCode: status) {
          attempt += 1
          try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
          continue
        }
        // The server sometimes answers a single call with 401 "unauthorized" on a perfectly valid token (the next
        // identical call succeeds). One retry for reads; a truly rejected token still fails after about a second.
        if isIdempotent, status == 401, !retriedUnauthorized, !Task.isCancelled {
          retriedUnauthorized = true
          try await Task.sleep(nanoseconds: 1_000_000_000)
          continue
        }
        return result
      } catch {
        guard isIdempotent, attempt < maxRetries, Self.isTransient(error: error), !Task.isCancelled else {
          throw error
        }
        attempt += 1
        try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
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
