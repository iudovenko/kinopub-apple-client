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

private struct AppContextKey: EnvironmentKey {
  static let defaultValue: AppContextProtocol = AppContext.shared
}

extension EnvironmentValues {
  var appContext: AppContextProtocol {
    get { self[AppContextKey.self] }
    set { self[AppContextKey.self] = newValue }
  }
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
    let configuration = BundleConfiguration()
    let keychainStorage = KeychainStorageImpl()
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
    APIProbe.runIfRequested(apiClient)
    if UserDefaults.standard.bool(forKey: "clearRecoCache") { RecommendationsStore.wipeDiskCache() }
    if UserDefaults.standard.bool(forKey: "clearSnapshots") { SnapshotCache<[String]>.clearAll() }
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
      return APIClient(baseUrl: baseURL, plugins: plugins, session: OfflineURLSession(), sessionGate: SessionStart.gate)
    }
    if let status = UserDefaults.standard.object(forKey: "simulateHTTPStatus") as? Int ?? Int(UserDefaults.standard.string(forKey: "simulateHTTPStatus") ?? "") {
      return APIClient(baseUrl: baseURL, plugins: plugins, session: FaultyURLSession(status: status), sessionGate: SessionStart.gate)
    }
    #endif
    return APIClient(baseUrl: baseURL, plugins: plugins, sessionGate: SessionStart.gate)
  }
}

/// The session's request gate: requests wait while the token is refreshed (see `SessionGate`).
enum SessionStart {
  nonisolated(unsafe) static var gate = SessionGate()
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

/// Debug helper behind `-simulateOffline YES`: every request fails like it does without internet.
struct OfflineURLSession: URLSessionProtocol {
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    throw URLError(.notConnectedToInternet)
  }
}
#endif
