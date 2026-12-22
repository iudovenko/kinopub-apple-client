//
//  ErrorHandler.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubKit
import KinoPubLogging

/// ErrorHandler holds the error toast shown by `handleError(state:)`: a human message instead of raw system text.
@MainActor
@Observable
final class ErrorHandler {

  /// The toast currently on screen (or the last one, with `showError == false`).
  struct State {
    /// Localized, human readable message.
    var error: String?
    var showError: Bool = false
    /// Changes with every new error, so the same message twice re-arms the auto-hide timer.
    var id = UUID()
    var systemImage: String = "exclamationmark.triangle.fill"
    /// Optional "Retry" action, only offered for errors where trying again can help.
    var retry: (() -> Void)?
    /// The object that reported the error: only it may clear it with `reset(owner:)`.
    var owner: ObjectIdentifier?
  }

  /// The current state of the ErrorHandler.
  var state: State = State(error: nil, showError: false)

  /// Set by the app: is the signed-in session still considered valid, and a way to re-check it quietly.
  var sessionIsAlive: () -> Bool = { false }
  var refreshSession: () -> Void = {}
  @ObservationIgnored private var lastSessionRefresh = Date.distantPast

  /// `true` while the full screen player is on top: errors from the screens underneath are dropped (no toast,
  /// announcement or haptic over the video); they are stale by the time the player closes.
  var isSuppressed = false {
    didSet {
      if isSuppressed, state.showError { state.showError = false }
    }
  }

  /// Shows a human message for `error`. Cancellations are ignored.
  /// - Parameters:
  ///   - error: The error to show.
  ///   - retry: Offered as a "Retry" button when the error is transient (offline, timeout, server).
  ///   - owner: The reporting object, so its own `reset(owner:)` does not clear errors of other screens.
  func setError(_ error: Error, retry: (() -> Void)? = nil, owner: AnyObject? = nil) {
    let nsError = error as NSError
    Journal.log("error", "\(owner.map { "\(type(of: $0))" } ?? "-") \(nsError.domain) \(nsError.code) \(String(describing: error).prefix(300))")
    guard let userFacing = Self.userFacingError(for: error) else { return }
    show(userFacing, retry: retry, owner: owner)
  }

  /// Shows an already mapped error (e.g. `UserFacingError(kind: .noStream)`).
  /// The announcement and the haptic come from the visible screen's `handleError(state:)`.
  func show(_ shown: UserFacingError, retry: (() -> Void)? = nil, owner: AnyObject? = nil) {
    guard !isSuppressed else { return }
    let alive = sessionIsAlive()
    let userFacing = shown.adjusted(sessionIsAlive: alive)
    if shown.kind == .unauthorized, alive, Date().timeIntervalSince(lastSessionRefresh) > 60 {
      // Make sure the token really is fine: a rejected refresh token opens the sign-in sheet by itself.
      lastSessionRefresh = .now
      refreshSession()
    }
    state = State(error: userFacing.message,
                  showError: true,
                  id: UUID(),
                  systemImage: userFacing.systemImage,
                  retry: userFacing.isRetryable ? retry : nil,
                  owner: owner.map(ObjectIdentifier.init))
  }

  /// Resets the error state.
  func reset() {
    state = State(error: nil, showError: false)
  }

  /// Clears the error only if `owner` reported it (the handler is shared by every screen).
  func reset(owner: AnyObject) {
    guard state.owner == ObjectIdentifier(owner) else { return }
    reset()
  }

  /// The package mapping plus app-only error types (KinoPubKit is not a dependency of KinoPubUI).
  static func userFacingError(for error: Error) -> UserFacingError? {
    if let downloadError = error as? DownloadError {
      switch downloadError {
      case .httpStatus(let status): return UserFacingError.map(status: status, message: nil)
      case .invalidPlaylist: return UserFacingError(kind: .noStream)
      }
    }
    if error is HLSPlaylistError { return UserFacingError(kind: .noStream) }
    return UserFacingError(error)
  }
}
