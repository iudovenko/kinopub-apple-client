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

/// ErrorHandler holds the error toast shown by `handleError(state:)`: a human message instead of raw system text.
final class ErrorHandler: ObservableObject {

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
  }

  /// The current state of the ErrorHandler.
  @Published var state: State = State(error: nil, showError: false)

  /// Shows a human message for `error`. Cancellations are ignored.
  /// - Parameters:
  ///   - error: The error to show.
  ///   - retry: Offered as a "Retry" button when the error is transient (offline, timeout, server).
  func setError(_ error: Error, retry: (() -> Void)? = nil) {
    guard let userFacing = Self.userFacingError(for: error) else { return }
    show(userFacing, retry: retry)
  }

  /// Shows an already mapped error (e.g. `UserFacingError(kind: .noStream)`).
  func show(_ userFacing: UserFacingError, retry: (() -> Void)? = nil) {
    let message = userFacing.message
    state = State(error: message,
                  showError: true,
                  id: UUID(),
                  systemImage: userFacing.systemImage,
                  retry: userFacing.isRetryable ? retry : nil)
    // Posted once here: `handleError(state:)` is attached to several screens that share this handler.
    AccessibilityNotification.Announcement(message).post()
  }

  /// Resets the error state.
  func reset() {
    state = State(error: nil, showError: false)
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
