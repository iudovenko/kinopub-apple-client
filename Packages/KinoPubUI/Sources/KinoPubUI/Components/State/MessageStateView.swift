//
//  MessageStateView.swift
//
//  An empty (or whole-page) state as the designer drew them: an icon in a circle, a 22 pt title, one line on what
//  to do, a white action and an optional glass one.
//

import SwiftUI

public struct MessageStateView: View {

  public struct Action {
    let title: LocalizedStringKey
    let systemImage: String?
    let identifier: String?
    let isDestructive: Bool
    let perform: () -> Void

    public init(_ title: LocalizedStringKey, systemImage: String? = nil, identifier: String? = nil,
                isDestructive: Bool = false, perform: @escaping () -> Void) {
      self.title = title
      self.systemImage = systemImage
      self.identifier = identifier
      self.isDestructive = isDestructive
      self.perform = perform
    }
  }

  private let systemImage: String
  private let title: LocalizedStringKey
  private let message: LocalizedStringKey?
  private let primary: Action?
  private let secondary: Action?
  private let identifier: String

  public init(systemImage: String, title: LocalizedStringKey, message: LocalizedStringKey? = nil,
              primary: Action? = nil, secondary: Action? = nil, identifier: String) {
    self.systemImage = systemImage
    self.title = title
    self.message = message
    self.primary = primary
    self.secondary = secondary
    self.identifier = identifier
  }

  @Environment(\.chromeMetrics) private var metrics

  public var body: some View {
    VStack(spacing: metrics.stateSymbolSize == nil ? 10 : 18) {
      Image(systemName: systemImage)
        .font(.system(size: metrics.stateSymbolSize ?? 22, weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: metrics.stateCircleSize, height: metrics.stateCircleSize)
        .background(Color.white.opacity(0.08), in: Circle())
        .padding(.bottom, 6)
        .accessibilityHidden(true)
      Text(title)
        .font(.system(size: metrics.stateTitleSize, weight: .bold))
        .frame(maxWidth: metrics.stateSymbolSize == nil ? nil : metrics.stateTextWidth)
        .foregroundStyle(Color.KinoPub.text)
        .multilineTextAlignment(.center)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(identifier)
      if let message {
        Text(message)
          .font(metrics.stateTextSize.map { .system(size: $0) } ?? .subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .multilineTextAlignment(.center)
          .frame(maxWidth: metrics.stateTextWidth)
      }
      if metrics.focusPaintsChipsWhite, primary != nil || secondary != nil {
        // A TV: the app's chips, so an unfocused white button does not read as focused.
        HStack(spacing: 24) {
          if let primary { chip(primary, prominent: true) }
          if let secondary { chip(secondary, prominent: false) }
        }
        .padding(.top, 14)
      } else if primary != nil || secondary != nil {
        HStack(spacing: 10) {
          if let primary {
            Button(action: primary.perform) { label(primary).foregroundStyle(Color.black) }
              .buttonStyle(.glassProminent)
              .tint(Color.white)
              .accessibilityIdentifier(primary.identifier ?? "\(identifier).primary")
          }
          if let secondary {
            Button(action: secondary.perform) {
              label(secondary)
                .foregroundStyle(secondary.isDestructive ? Color(red: 1, green: 105 / 255, blue: 97 / 255)
                                 : Color.KinoPub.text)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier(secondary.identifier ?? "\(identifier).secondary")
          }
        }
        .controlSize(.large)
        .padding(.top, 8)
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    // A TV: the whole width is one focus area, so the remote reaches its centred buttons from a control at either side.
    .focusGroup()
  }

  private func chip(_ action: Action, prominent: Bool) -> some View {
    Button(action: action.perform) {
      label(action, font: .system(size: metrics.chipTextSize ?? 17, weight: .semibold))
        .padding(.horizontal, metrics.chipPadding ?? 18)
        .frame(height: metrics.chipHeight ?? 44)
        .chipGlass(tinted: prominent)
    }
    .chipButtonStyle()
    .accessibilityIdentifier(action.identifier ?? "\(identifier).\(prominent ? "primary" : "secondary")")
  }

  @ViewBuilder
  private func label(_ action: Action, font: Font = .headline) -> some View {
    if let systemImage = action.systemImage {
      Label(action.title, systemImage: systemImage).font(font)
    } else {
      Text(action.title).font(font)
    }
  }
}
