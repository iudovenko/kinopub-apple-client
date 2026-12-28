//
//  ErrorStateView.swift
//
//
//  Created by Claude on 13.12.2026.
//

import SwiftUI

/// Full-area error placeholder with a retry action, used when the first load of a screen fails.
public struct ErrorStateView: View {

  private let message: LocalizedStringKey
  private let retryTitle: LocalizedStringKey
  private let action: () -> Void
  private let secondaryTitle: LocalizedStringKey?
  private let secondaryAction: (() -> Void)?
  private let identifier: String

  /// `secondaryTitle` / `secondaryAction`: an optional way out under the retry button (e.g. "Open Downloads").
  public init(message: LocalizedStringKey = "Error_Server",
              retryTitle: LocalizedStringKey = "Error_Retry",
              secondaryTitle: LocalizedStringKey? = nil,
              secondaryAction: (() -> Void)? = nil,
              identifier: String = "state.error",
              action: @escaping () -> Void) {
    self.message = message
    self.retryTitle = retryTitle
    self.secondaryTitle = secondaryTitle
    self.secondaryAction = secondaryAction
    self.identifier = identifier
    self.action = action
  }

  @Environment(\.chromeMetrics) private var metrics

  public var body: some View {
    if metrics.stateSymbolSize != nil {
      // A TV: one state for every page, at its sizes (the kind catalogs' «Не удалось загрузить» is this one too).
      MessageStateView(systemImage: "wifi.exclamationmark", title: message,
                       primary: .init(retryTitle, systemImage: "arrow.clockwise", identifier: "\(identifier).retry",
                                      perform: action),
                       secondary: secondaryTitle.flatMap { title in secondaryAction.map { .init(title, perform: $0) } },
                       identifier: identifier)
    } else {
      touchBody
    }
  }

  private var touchBody: some View {
    // The designer's whole-page failure: the icon in a circle, the reason, a white «↻ Повторить».
    VStack(spacing: 12) {
      Image(systemName: "wifi.exclamationmark")
        .font(.system(size: 22, weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: 64, height: 64)
        .background(Color.white.opacity(0.08), in: Circle())
        .padding(.bottom, 4)
        .accessibilityHidden(true)
      Text(message)
        .font(.system(size: 20, weight: .bold))
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.KinoPub.text)
        .frame(maxWidth: 440)
      HStack(spacing: 10) {
        Button(action: action) {
          Label(retryTitle, systemImage: "arrow.clockwise")
            .font(.headline)
            .foregroundStyle(Color.black)
        }
        .buttonStyle(.glassProminent)
        .tint(Color.white)
        .accessibilityIdentifier("\(identifier).retry")
        if let secondaryTitle, let secondaryAction {
          Button(action: secondaryAction) {
            Text(secondaryTitle).font(.headline).foregroundStyle(Color.KinoPub.text)
          }
          .buttonStyle(.glass)
        }
      }
      .controlSize(.large)
      .padding(.top, 6)
    }
    .padding(32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(identifier)
  }
}

#Preview {
  ErrorStateView {}
}
