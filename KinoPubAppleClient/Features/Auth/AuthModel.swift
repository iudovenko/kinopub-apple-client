//
//  AuthModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI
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
  /// Waiting for the site until the code runs out; then a new one is needed.
  enum Phase: Equatable { case fetching, waiting(expiresAt: Date), expired }
  private(set) var phase: Phase = .fetching

  private var tempVerificationResponse: VerificationResponse?
  /// One poll at a time: a new code or leaving the screen cancels the old one.
  private var pollTask: Task<Void, Never>?
  private var expiryTask: Task<Void, Never>?
  private var session = 0

  init(authService: AuthorizationService, authState: AuthState, errorHandler: ErrorHandler) {
    self.authService = authService
    self.authState = authState
    self.errorHandler = errorHandler
  }

  func fetchDeviceCode() {
    Logger.app.debug("Fetch device code...")
    errorHandler.reset()
    stop()
    session += 1
    let current = session
    phase = .fetching
    pollTask = Task {
      do {
        let response = try await authService.fetchDeviceCode()
        guard current == session else { return }
        self.deviceCode = response.userCode
        // The sign-in text promises it: the code is ready to paste on the site.
        PlatformPasteboard.copy(response.userCode)
        self.tempVerificationResponse = response
        Logger.app.debug("receive device code: \(response.userCode)")
        let expiresAt = Date().addingTimeInterval(TimeInterval(max(response.expiresIn, 1)))
        phase = .waiting(expiresAt: expiresAt)
        scheduleExpiry(at: expiresAt, session: current)
        scheduleCheck(for: response)
      } catch is CancellationError {
      } catch {
        guard current == session else { return }
        handleError(error)
        retryFetchDeviceCode(session: current)
      }
    }
  }

  /// «Получить новый код»: the old one stops being polled.
  func requestNewCode() {
    fetchDeviceCode()
  }

  /// The screen went away: nothing to poll anymore.
  func stop() {
    pollTask?.cancel()
    expiryTask?.cancel()
    pollTask = nil
    expiryTask = nil
  }

  /// The backend is sometimes slow or returns 5xx; retry instead of leaving the code field empty.
  private func retryFetchDeviceCode(session current: Int) {
    pollTask = Task {
      try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)
      guard !Task.isCancelled, current == session, phase == .fetching else { return }
      fetchDeviceCode()
    }
  }

  /// The code runs out on the device's clock (the server's «expired» answer is not one the client decodes).
  private func scheduleExpiry(at date: Date, session current: Int) {
    expiryTask = Task {
      try? await Task.sleep(for: .seconds(ActivationCountdown.remaining(until: date)))
      guard !Task.isCancelled, current == session else { return }
      pollTask?.cancel()
      phase = .expired
    }
  }

  /// The plain link (opened here where the platform can), the QR link and the address as it reads on screen.
  var activationURL: URL? { tempVerificationResponse.flatMap { URL(string: $0.verificationUri) } }
  var qrURL: URL? {
    tempVerificationResponse.flatMap {
      ActivationLink.qrURL(verificationUri: $0.verificationUri, userCode: $0.userCode, complete: $0.verificationUriComplete)
    }
  }
  var displayURL: String { tempVerificationResponse.map { ActivationLink.displayText($0.verificationUri) } ?? "" }

  private func requestToken(by response: VerificationResponse) async throws {
    Logger.app.debug("request token...")
    do {
      try await authService.fetchToken(by: response)
      RecoAccountEpoch.renew()
      authState.userState = .authorized
      authState.shouldShowAuthentication = false
      stop()
      Logger.app.debug("token requested")
    } catch is CancellationError {
    } catch {
      handleError(error, response: response)
    }
  }

  private func scheduleCheck(for response: VerificationResponse) {
    let timeout = UInt64(response.interval)
    let current = session
    Logger.app.debug("schedule next token scheck...")
    pollTask = Task {
      do {
        try await Task.sleep(nanoseconds: timeout * 1_000_000_000)
        guard current == session, case .waiting = phase else { return }
        try await requestToken(by: response)
      } catch is CancellationError {
        // A new code or the screen went away.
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
