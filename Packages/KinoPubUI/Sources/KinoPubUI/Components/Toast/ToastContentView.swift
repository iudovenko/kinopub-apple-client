//
//  ToastContentView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import SwiftUI

/// A compact glass capsule with an icon, a message and an optional action ("Retry").
/// Presentation (placement, auto-hide, haptics, VoiceOver announcement) is up to the caller.
public struct ToastContentView: View {

  public var text: String
  public var systemImage: String
  public var actionTitle: LocalizedStringKey?
  public var action: (() -> Void)?
  @Environment(\.chromeMetrics) private var metrics

  public init(text: String,
              systemImage: String = "exclamationmark.triangle.fill",
              actionTitle: LocalizedStringKey? = nil,
              action: (() -> Void)? = nil) {
    self.text = text
    self.systemImage = systemImage
    self.actionTitle = actionTitle
    self.action = action
  }

  public var body: some View {
    HStack(spacing: 10) {
      Image(systemName: systemImage)
        .font(.body.weight(.semibold))
        .foregroundStyle(Color.KinoPub.accentRed)
        .accessibilityHidden(true)
      Text(text)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.primary)
        .multilineTextAlignment(.leading)
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
      if let actionTitle, let action {
        Button(action: action) {
          Text(actionTitle)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(metrics.markTint)
      }
    }
    .padding(.leading, 16)
    .padding(.trailing, action == nil ? 18 : 8)
    .padding(.vertical, 12)
    .frame(minHeight: 48)
    .frame(maxWidth: 560)
    .modifier(ToastBackground())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: text))
    .modifier(ToastAccessibilityAction(title: actionTitle, action: action))
  }
}

/// The optional action stays reachable with VoiceOver (Actions rotor) while the toast reads as one element.
private struct ToastAccessibilityAction: ViewModifier {
  let title: LocalizedStringKey?
  let action: (() -> Void)?

  func body(content: Content) -> some View {
    if let title, let action {
      content.accessibilityAction(named: Text(title), action)
    } else {
      content
    }
  }
}

/// Liquid glass capsule on iOS / macOS 26, a material capsule on older systems (the package also builds for them).
private struct ToastBackground: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 26.0, macOS 26.0, *) {
      content
        .glassEffect(.regular, in: Capsule())
    } else {
      content
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }
  }
}

#Preview {
  VStack(spacing: 20) {
    ToastContentView(text: "The server is temporarily unavailable.", systemImage: "exclamationmark.icloud")
    ToastContentView(text: "No internet connection.", systemImage: "wifi.slash",
                     actionTitle: "Retry", action: {})
  }
  .padding()
}
