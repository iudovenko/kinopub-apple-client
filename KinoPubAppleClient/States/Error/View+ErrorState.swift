//
//  View+ErrorState.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI

/// Extension for the View protocol to handle error states.
extension View {

  /// Shows the error as a glass capsule at the top (below the navigation bar, safe area aware). It hides itself
  /// after 5 seconds or on tap; transient errors may offer "Retry".
  /// - Parameter state: A binding to the error state.
  func handleError(state: Binding<ErrorHandler.State>) -> some View {
    modifier(ErrorToastModifier(state: state))
  }

}

@MainActor
private enum ErrorAnnouncements {
  static var lastID: UUID?
}

private struct ErrorToastModifier: ViewModifier {
  @Binding var state: ErrorHandler.State
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// The modifier sits on several screens at once (every tab, pushed screens): only the one on screen shows,
  /// announces and plays the haptic.
  @State private var isVisible = false

  func body(content: Content) -> some View {
    content
      .onAppear { isVisible = true }
      .onDisappear { isVisible = false }
      .onChange(of: state.id) {
        // Two screens may be visible at once (a sheet over a tab): announce each error once.
        guard isVisible, state.showError, let message = state.error, ErrorAnnouncements.lastID != state.id else { return }
        ErrorAnnouncements.lastID = state.id
        AccessibilityNotification.Announcement(message).post()
      }
      .overlay(alignment: .top) {
        if state.showError && isVisible {
          ToastContentView(text: state.error ?? "",
                           systemImage: state.systemImage,
                           actionTitle: state.retry == nil ? nil : "Error_Retry",
                           action: state.retry.map { retry in
                             {
                               state.showError = false
                               retry()
                             }
                           })
            .accessibilityIdentifier("errorToast")
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            .onTapGesture { state.showError = false }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { state.showError = false }
            .accessibilityHint(Text("Error_Toast_DismissHint"))
        }
      }
      // Outside the overlay: the toast also expires while no screen showing it is visible.
      .task(id: state.id) {
        guard state.showError else { return }
        try? await Task.sleep(for: .seconds(5))
        if !Task.isCancelled { state.showError = false }
      }
      .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35), value: state.showError)
      .sensoryFeedback(.error, trigger: state.id) { _, _ in state.showError && isVisible }
  }
}
