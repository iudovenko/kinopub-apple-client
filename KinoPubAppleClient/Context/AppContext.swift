//
//  AppContext.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 26.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubKit

// MARK: - Env key

extension EnvironmentValues {
  @Entry var appContext: AppContextProtocol = AppContext.shared
}

// MARK: - AppContextProtocol

typealias AppContextProtocol = AuthorizationServiceProvider
& VideoContentServiceProvider
& ConfigurationProvider
& KeychainStorageProvider
& AccessTokenServiceProvider
& DownloadManagerProvider
& DownloadedFilesDatabaseProvider
& FileSaverProvider
& UserServiceProvider
& UserActionsServiceProvider

// MARK: - AppContext

struct AppContext: AppContextProtocol {
  
  var configuration: Configuration
  var authService: AuthorizationService
  var contentService: VideoContentService
  var accessTokenService: AccessTokenService
  var userService: UserService
  var keychainStorage: KeychainStorage
  var fileSaver: FileSaving
  var downloadManager: DownloadManager<DownloadMeta>
  var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>
  var actionsService: UserActionsService
  
  static let shared: AppContext = {
    FirstShelvesMark.begin()
    let configuration = BundleConfiguration()
    var keychainStorage: KeychainStorage = KeychainStorageImpl()
    #if DEBUG
    // A made-up session in memory: the real keychain (the tester's own sign-in) is never read or wiped.
    if let revoked = RevokedSessionSimulation.current { keychainStorage = revoked.storage() }
    #endif
    let accessTokenService = AccessTokenServiceImpl(storage: keychainStorage)
    
    // Downloads
    
    let fileSaver = FileSaver()
    let downloadedFilesDatabase = DownloadedFilesDatabase<DownloadMeta>(fileSaver: fileSaver)
    let downloadManager = DownloadManager<DownloadMeta>(fileSaver: fileSaver, database: downloadedFilesDatabase)
    // Api Client
    // Closed from the start when a stored token is about to be refreshed (`AuthState.check` opens it).
    let storedToken: AccessToken? = accessTokenService.token()
    SessionStart.gate = SessionGate(closed: storedToken != nil)
    let apiClient = makeApiClient(with: configuration.baseURL, accessTokenService: accessTokenService)
    
    #if DEBUG
    FixtureImages.installIfRequested()
    APIProbe.runIfRequested(apiClient)
    if UserDefaults.standard.bool(forKey: "clearRecoCache") { RecommendationsStore.wipeDiskCache() }
    if UserDefaults.standard.bool(forKey: "clearSnapshots") || HangingURLSession.isRequested { SnapshotCache<[String]>.clearAll() }
    if HangingURLSession.isRequested { RecommendationsStore.wipeDiskCache() }
    DesignFixtures.seedIfRequested()
    if UserDefaults.standard.bool(forKey: "resetContinueHidden") { UserDefaultsContinueHiddenStore().reset(); NewEpisodesHidden.store().reset() }
    #endif
    var authService: AuthorizationService = AuthorizationServiceImpl(apiClient: apiClient,
                                                                     configuration: configuration,
                                                                     accessTokenService: accessTokenService)
    #if DEBUG
    if FixtureActivation.isOn { authService = FixtureAuthorizationService() }
    #endif
    return AppContext(configuration: configuration,
                      authService: authService,
                      contentService: VideoContentServiceImpl(apiClient: apiClient, isWriteBlocked: { ReadOnlyGuards.isEnabled }),
                      accessTokenService: accessTokenService,
                      userService: UserServiceImpl(apiClient: apiClient),
                      keychainStorage: keychainStorage,
                      fileSaver: fileSaver,
                      downloadManager: downloadManager,
                      downloadedFilesDatabase: downloadedFilesDatabase,
                      actionsService: UserActionsServiceImpl(apiClient: apiClient, isWriteBlocked: { ReadOnlyGuards.isEnabled }))
  }()
  
  // MARK: - API Client building
  
  private static func makeApiClient(with baseURL: String, accessTokenService: AccessTokenService) -> APIClient {
    let plugins: [APIClientPlugin] = [
      CURLLoggingPlugin(),
      ResponseLoggingPlugin(),
      AccessTokenPlugin(accessTokenService: accessTokenService)
    ]
    #if DEBUG
    if NetworkMonitor.isOfflineSimulated {
      return APIClient(baseUrl: baseURL, plugins: plugins, session: OfflineURLSession(), sessionGate: SessionStart.gate,
                       unauthorizedStreak: SessionStart.rejections)
    }
    if let revoked = RevokedSessionSimulation.current {
      return APIClient(baseUrl: baseURL, plugins: plugins, session: revoked, sessionGate: SessionStart.gate,
                       unauthorizedStreak: SessionStart.rejections)
    }
    if HangingURLSession.isRequested {
      return APIClient(baseUrl: baseURL, plugins: plugins, session: HangingURLSession(), sessionGate: SessionStart.gate,
                       unauthorizedStreak: SessionStart.rejections)
    }
    if let status = UserDefaults.standard.object(forKey: "simulateHTTPStatus") as? Int ?? Int(UserDefaults.standard.string(forKey: "simulateHTTPStatus") ?? "") {
      return APIClient(baseUrl: baseURL, plugins: plugins, session: FaultyURLSession(status: status), sessionGate: SessionStart.gate,
                       unauthorizedStreak: SessionStart.rejections)
    }
    #endif
    return APIClient(baseUrl: baseURL, plugins: plugins, sessionGate: SessionStart.gate,
                       unauthorizedStreak: SessionStart.rejections)
  }
}

/// The session's request gate: requests wait while the token is refreshed (see `SessionGate`).
enum SessionStart {
  nonisolated(unsafe) static var gate = SessionGate()
  /// 401 answers in a row across all clients; `AuthState.revalidate()` handles the streak.
  static let rejections = UnauthorizedStreak()
}

/// Debug switch behind `-readOnlyAccount YES`: writes to the user's account (watch marks, bookmarks) become no-ops,
/// so UI tests and manual runs cannot change the real history. Always `false` in Release.
enum ReadOnlyGuards {
  static var isEnabled: Bool {
    #if DEBUG
    return UserDefaults.standard.bool(forKey: "readOnlyAccount")
    #else
    return false
    #endif
  }
}

#if DEBUG
/// Debug helper behind `-simulateHTTPStatus 500`: every content GET is answered with that status and a JSON error
/// body (a sick server), sign-in and writes still go to the real server. Used by the UI tests of error states.
struct FaultyURLSession: URLSessionProtocol {
  let status: Int
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let path = request.url?.path ?? ""
    guard request.httpMethod == "GET" || request.httpMethod == nil, !path.contains("/oauth2/") else {
      return try await URLSession.shared.data(for: request)
    }
    let body = Data(#"{"status":\#(status),"error":"simulated"}"#.utf8)
    let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    return (body, response)
  }
}

/// Debug helper behind `-fixtureHomeLoading YES`: no request is ever answered (each waits until it is cancelled) and
/// the saved snapshots are wiped, so Home stays in its cold-start loading state (skeleton tests and references).
/// No account is needed; nothing leaves the device.
struct HangingURLSession: URLSessionProtocol {
  static var isRequested: Bool { UserDefaults.standard.bool(forKey: "fixtureHomeLoading") }

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    while true {
      try await Task.sleep(for: .seconds(3600))
    }
  }
}

/// Debug helper behind `-simulateRevokedSession reject|ok`: a made-up stored session the server no longer accepts.
/// Every call is answered 401 here, nothing reaches the network; the token call is refused (`reject`) or gives a
/// new token that is refused as well (`ok`).
struct RevokedSessionSimulation: URLSessionProtocol {
  let refreshSucceeds: Bool

  static var current: RevokedSessionSimulation? {
    switch UserDefaults.standard.string(forKey: "simulateRevokedSession") {
    case "reject": return RevokedSessionSimulation(refreshSucceeds: false)
    case "ok": return RevokedSessionSimulation(refreshSucceeds: true)
    default: return nil
    }
  }

  func storage() -> KeychainStorage {
    let storage = MemoryKeychainStorage()
    storage.setObject(Self.fakeToken, for: Key<AccessToken>.token)
    return storage
  }

  private static let fakeToken = try? JSONDecoder().decode(AccessToken.self, from: Data(
    #"{"access_token":"simulated-access","refresh_token":"simulated-refresh","expires_in":3600}"#.utf8))

  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let isToken = request.url?.path.contains("/oauth2/") == true
    let (status, body): (Int, String) = switch (isToken, refreshSucceeds) {
    case (true, true): (200, #"{"access_token":"simulated-access-2","refresh_token":"simulated-refresh-2","expires_in":3600}"#)
    case (true, false): (400, #"{"error":"invalid_grant"}"#)
    case (false, _): (401, #"{"status":401,"error":"unauthorized"}"#)
    }
    try await Task.sleep(for: .milliseconds(100))
    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}

/// Keychain stand-in for `RevokedSessionSimulation`.
final class MemoryKeychainStorage: KeychainStorage, @unchecked Sendable {
  private var values: [String: Data] = [:]
  func object<Value>(for key: Key<Value>) -> Value? where Value: Codable {
    values[key.rawValue].flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }
  func setObject<Value>(_ object: Value?, for key: Key<Value>) where Value: Codable {
    values[key.rawValue] = object.flatMap { try? JSONEncoder().encode($0) }
  }
  func clear() { values = [:] }
}

/// Debug helper behind `-simulateOffline YES`: every request fails like it does without internet.
struct OfflineURLSession: URLSessionProtocol {
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    throw URLError(.notConnectedToInternet)
  }
}
#endif
