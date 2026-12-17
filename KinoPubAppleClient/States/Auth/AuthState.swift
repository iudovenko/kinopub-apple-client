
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
    didSet { if userState != oldValue { userStateSubject.send(userState) } }
  }
  /// Combine view of `userState` (current value first) for the catalogs that still subscribe with Combine.
  @ObservationIgnored private let userStateSubject = CurrentValueSubject<UserState, Never>(.unauthorized)
  var userStatePublisher: AnyPublisher<UserState, Never> { userStateSubject.eraseToAnyPublisher() }
  var shouldShowAuthentication: Bool = false
  
  private var authService: AuthorizationService
  private var accessTokenService: AccessTokenService
  
  /// Initializes the `AuthState` with the provided services.
  /// - Parameters:
  ///   - authService: The authorization service used for authentication.
  ///   - accessTokenService: The access token service used for managing access tokens.
  init(authService: AuthorizationService, accessTokenService: AccessTokenService) {
    self.authService = authService
    self.accessTokenService = accessTokenService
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
    if UserDefaults.standard.bool(forKey: "seedFixtures"), UserDefaults.standard.integer(forKey: "simulateHTTPStatus") >= 400 {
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
          try? await Task.sleep(nanoseconds: 1_500_000_000)
          continue
        }
        if isDefinitiveRejection(error) {
          await MainActor.run {
            userState = .unauthorized
            shouldShowAuthentication = true
            RecommendationsStore.wipePersisted()
            Logger.app.debug("Failed to refresh token, auth state: unauthorized")
          }
          return
        }
        // Transient failure (timeout, 5xx HTML page, offline): keep the stored session instead of forcing re-activation.
        Logger.app.debug("Token refresh failed transiently (attempt \(attempt)): \(error)")
        if attempt >= 3 {
          userState = .authorized
          shouldShowAuthentication = false
          return
        }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
      }
    }
  }

  /// `true` only when the backend itself answered with an error (e.g. invalid refresh token).
  private func isDefinitiveRejection(_ error: Error) -> Bool {
    if let apiError = error as? APIClientError, case .networkError(let underlying) = apiError {
      return underlying is BackendError
    }
    return error is BackendError
  }

  /// Logs out the user.
  func logout() {
    authService.logout()
    RecommendationsStore.wipePersisted()
    TopShelfPublisher.clear()
    userState = .unauthorized
    shouldShowAuthentication = true
  }
}
