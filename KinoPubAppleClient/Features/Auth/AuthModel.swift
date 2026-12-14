//
//  AuthModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubLogging
import OSLog

@MainActor
@Observable
class AuthModel {

  private var authService: AuthorizationService
  private var authState: AuthState
  private var errorHandler: ErrorHandler

  var deviceCode: String = ""
  var close: Bool = false

  private var tempVerificationResponse: VerificationResponse?

  init(authService: AuthorizationService, authState: AuthState, errorHandler: ErrorHandler) {
    self.authService = authService
    self.authState = authState
    self.errorHandler = errorHandler
  }

  func fetchDeviceCode() {
    Logger.app.debug("Fetch device code...")
    errorHandler.reset()
    Task {
      do {
        let response = try await authService.fetchDeviceCode()
        self.deviceCode = response.userCode
        self.tempVerificationResponse = response
        Logger.app.debug("receive device code: \(response.userCode)")
        scheduleCheck(for: response)
      } catch {
        handleError(error)
        retryFetchDeviceCode()
      }
    }
  }

  /// The backend is sometimes slow or returns 5xx; retry instead of leaving the code field empty.
  private func retryFetchDeviceCode() {
    Task {
      try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
      guard deviceCode.isEmpty else { return }
      fetchDeviceCode()
    }
  }

  func openActivationURL() {
    guard let urlString = tempVerificationResponse?.verificationUri, let url = URL(string: urlString) else {
      return
    }

    Logger.app.debug("open activation url: \(url)")

    #if os(iOS)
    UIApplication.shared.open(url)
    #endif
  }

  private func requestToken(by response: VerificationResponse) async throws {
    Logger.app.debug("request token...")
    do {
      try await authService.fetchToken(by: response)
      RecoAccountEpoch.renew()
      authState.userState = .authorized
      authState.shouldShowAuthentication = false
      Logger.app.debug("token requested")
    } catch {
      handleError(error, response: response)
    }
  }

  private func scheduleCheck(for response: VerificationResponse) {
    let timeout = UInt64(response.interval)

    Logger.app.debug("schedule next token scheck...")
    Task {
      do {
        try await Task.sleep(nanoseconds: timeout * 1_000_000_000)
        try await requestToken(by: response)
      } catch is CancellationError {
        // The screen went away; nothing to poll anymore.
      } catch {
        handleError(error, response: response)
      }
    }
  }

  private func handleError(_ error: Error, response: VerificationResponse? = nil) {
    Logger.app.debug("got error: \(error)")

    guard let apiError = error as? APIClientError else {
      // Transport errors (timeouts, offline): keep polling if we already have a code, and tell the user.
      if let response {
        scheduleCheck(for: response)
        return
      }
      errorHandler.setError(error)
      return
    }

    if let response {
      switch apiError {
      case .networkError(let underlying) where underlying is BackendError:
        // A definitive answer from the backend: keep polling only while authorization is pending.
        if apiError.isAuthorizationPending {
          scheduleCheck(for: response)
          return
        }
      case .networkError, .decodingError:
        // Transient failure (timeout, 502 HTML page instead of JSON): keep polling, don't lose the activation.
        scheduleCheck(for: response)
        return
      default:
        break
      }
    }

    errorHandler.setError(apiError)
  }

}
