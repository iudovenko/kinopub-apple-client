
//
//  AuthState.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 3.08.2023.
//

import Foundation
import Combine
import Observation
import KinoPubBackend
import KinoPubLogging
import OSLog

/// Represents the state of the user's authentication.
enum UserState {
  case unauthorized
  case authorized
}

/// A class that manages the authentication state of the user.
@MainActor
@Observable
final class AuthState {
  var userState: UserState = .unauthorized {
    didSet {
      guard userState != oldValue else { return }
      userStateSubject.send(userState)
      // The device's settings in the account, in the background (nothing waits for them).
      onUserStateChange(userState, justSignedIn)
      justSignedIn = false
    }
  }
  /// Told every change: `.authorized` with whether it is a new sign-in.
  @ObservationIgnored private let onUserStateChange: (UserState, Bool) -> Void
  @ObservationIgnored private var justSignedIn = false
  /// Combine view of `userState` (current value first) for the catalogs that still subscribe with Combine.
  @ObservationIgnored private let userStateSubject = CurrentValueSubject<UserState, Never>(.unauthorized)
  var userStatePublisher: AnyPublisher<UserState, Never> { userStateSubject.eraseToAnyPublisher() }
  var shouldShowAuthentication: Bool = false
  /// The stored session stopped working (the sign-in screen says so instead of showing a bare code).
  var sessionExpired = false
  /// Bumped by every new sign-in. Screens built before it (a first launch shows Home behind the sign-in screen, and
  /// its shelves fail there without a session) reload what they asked for.
  private(set) var signInCount = 0
  @ObservationIgnored private var isRevalidating = false
  /// When `revalidate()` last got a fresh token: rejections right after it mean the account itself is turned down.
  @ObservationIgnored private var lastRefreshedAt: Date?
  
  private var authService: AuthorizationService
  private var accessTokenService: AccessTokenService
  
  /// Initializes the `AuthState` with the provided services.
  /// - Parameters:
  ///   - authService: The authorization service used for authentication.
  ///   - accessTokenService: The access token service used for managing access tokens.
  init(authService: AuthorizationService, accessTokenService: AccessTokenService,
       onUserStateChange: @escaping (UserState, Bool) -> Void = { _, _ in }) {
    self.authService = authService
    self.accessTokenService = accessTokenService
    self.onUserStateChange = onUserStateChange
  }
  
  /// Checks the authentication state of the user.
  func check() async {
    Logger.app.debug("Start auth state checking...")
    // Whatever the outcome, requests stop waiting once the check is over.
    let gate = SessionStart.gate
    defer { Task { await gate.open() } }
    #if DEBUG
    // The sign-in screen with fixed codes (before the seeded sign-in below: the TV tests always seed).
    if FixtureActivation.isOn {
      userState = .unauthorized
      shouldShowAuthentication = true
      return
    }
    // Design fixtures on a simulated sick server: the screens are made of seeded snapshots, no account is needed
    // (a fresh simulator, e.g. an iPhone, can show them without signing in). Never in release builds.
    // `-fixtureHomeLoading YES` too: Home held in its loading state (nothing ever answers).
    if UserDefaults.standard.bool(forKey: "seedFixtures") && UserDefaults.standard.integer(forKey: "simulateHTTPStatus") >= 400
        || HangingURLSession.isRequested {
      userState = .authorized
      shouldShowAuthentication = false
      return
    }
    #endif
    guard let _: AccessToken = accessTokenService.token() else {
      userState = .unauthorized
      shouldShowAuthentication = true
      Logger.app.debug("Auth state: unauthorized")
      return
    }
    
    // Requests made meanwhile wait for the new token instead of being turned down with the old one.
    await gate.close()
    await refreshToken()
  }
  
  private func refreshToken() async {
    Logger.app.debug("Refreshing token...")
    var attempt = 0
    var rejections = 0
    while true {
      attempt += 1
      do {
        try await authService.refreshToken()
        userState = .authorized
        shouldShowAuthentication = false
        Logger.app.debug("Auth state: authorized")
        return
      } catch {
        // The server sometimes answers a valid refresh token with a single stray «401 unauthorized». One such
        // answer must not sign the user out (everything local is wiped with it): ask again, and only a
        // rejection that repeats counts.
        if isDefinitiveRejection(error), rejections < 2 {
          rejections += 1
          Logger.app.debug("Token refresh rejected (\(rejections)/3), asking again")
          try? await Task.sleep(for: .milliseconds(1500))
          continue
        }
        if isDefinitiveRejection(error) {
          sessionDidExpire()
          Logger.app.debug("Failed to refresh token, auth state: unauthorized")
          return
        }
        // Transient failure (timeout, 5xx HTML page, offline): keep the stored session instead of forcing re-activation.
        Logger.app.debug("Token refresh failed transiently (attempt \(attempt)): \(error)")
        if attempt >= 3 {
          userState = .authorized
          shouldShowAuthentication = false
          return
        }
        try? await Task.sleep(for: .seconds(2))
      }
    }
  }

  /// `true` only when the backend itself turned the refresh down (an error body, or 400 / 401 / 403 whatever the
  /// body: `{"error":"invalid_grant"}` is not a `BackendError`), not for timeouts, 5xx pages or being offline.
  private func isDefinitiveRejection(_ error: Error) -> Bool {
    if let apiError = error as? APIClientError {
      if case .networkError(let underlying) = apiError, underlying is BackendError { return true }
      if let status = apiError.httpStatus, [400, 401, 403].contains(status) { return true }
      return false
    }
    return error is BackendError
  }

  /// Calls keep being turned down with 401 (`UnauthorizedStreak`): check the session once. A refused refresh, or
  /// rejections again right after a fresh token, end it and open the sign-in screen; otherwise the screens reload.
  /// `afterStreak`: called for a streak of rejections (not for one 401 shown as an error): only then rejections
  /// right after a fresh token end the session without asking the server again.
  func revalidate(afterStreak: Bool = false) async {
    guard userState == .authorized, !isRevalidating else { return }
    if afterStreak, let lastRefreshedAt, Date().timeIntervalSince(lastRefreshedAt) < 120 {
      Logger.app.debug("Calls rejected again right after a fresh token: the session is over")
      sessionDidExpire()
      return
    }
    isRevalidating = true
    defer { isRevalidating = false }
    let gate = SessionStart.gate
    await gate.close()
    defer { Task { await gate.open() } }
    do {
      try await authService.refreshToken()
      lastRefreshedAt = .now
      await SessionStart.rejections.reset()
      Logger.app.debug("Session checked: new token, reloading")
      NotificationCenter.default.post(name: .networkRestored, object: nil)
    } catch where isDefinitiveRejection(error) {
      sessionDidExpire()
    } catch {
      Logger.app.debug("Session check failed transiently: \(error)")
    }
  }

  /// A new sign-in (activation code accepted).
  func signedIn() {
    sessionExpired = false
    lastRefreshedAt = nil
    justSignedIn = true
    userState = .authorized
    justSignedIn = false
    shouldShowAuthentication = false
    signInCount += 1
    Task { await SessionStart.rejections.reset() }
  }

  /// The stored session is no good: sign-in screen, saying why.
  private func sessionDidExpire() {
    lastRefreshedAt = nil
    sessionExpired = true
    userState = .unauthorized
    shouldShowAuthentication = true
    #if DEBUG
    // The simulated session must not wipe the tester's own cached recommendations.
    if RevokedSessionSimulation.current != nil { return }
    #endif
    RecommendationsStore.wipePersisted()
  }

  /// Logs out the user.
  func logout() {
    authService.logout()
    RecommendationsStore.wipePersisted()
    TopShelfPublisher.clear()
    sessionExpired = false
    lastRefreshedAt = nil
    userState = .unauthorized
    shouldShowAuthentication = true
  }
}
