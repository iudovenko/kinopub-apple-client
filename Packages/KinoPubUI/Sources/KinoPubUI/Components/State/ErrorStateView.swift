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

  public init(message: LocalizedStringKey = "Error_Server",
              retryTitle: LocalizedStringKey = "Error_Retry",
              action: @escaping () -> Void) {
    self.message = message
    self.retryTitle = retryTitle
    self.action = action
  }

  public var body: some View {
    VStack(spacing: 16) {
      Image(systemName: "wifi.exclamationmark")
        .font(.system(size: 44, weight: .regular))
        .foregroundStyle(.secondary)
      Text(message)
        .font(.headline)
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.KinoPub.text)
      Button(action: action) {
        Text(retryTitle)
          .frame(minWidth: 120)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      .tint(Color.KinoPub.accent)
    }
    .padding(32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

#Preview {
  ErrorStateView {}
}
