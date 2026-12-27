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
  @Environment(\.chromeMetrics) private var metrics

  public init(systemImage: String, title: LocalizedStringKey, message: LocalizedStringKey? = nil,
              primary: Action? = nil, secondary: Action? = nil, identifier: String) {
    self.systemImage = systemImage
    self.title = title
    self.message = message
    self.primary = primary
    self.secondary = secondary
    self.identifier = identifier
  }

  public var body: some View {
    let scale = metrics.stateScale
    return VStack(spacing: 10) {
      Image(systemName: systemImage)
        .font(.system(size: 22 * scale, weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: 64 * scale, height: 64 * scale)
        .background(Color.white.opacity(0.08), in: Circle())
        .padding(.bottom, 6)
        .accessibilityHidden(true)
      Text(title)
        .font(.system(size: 22 * scale, weight: .bold))
        .foregroundStyle(Color.KinoPub.text)
        .multilineTextAlignment(.center)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(identifier)
      if let message {
        Text(message)
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .multilineTextAlignment(.center)
          .frame(maxWidth: 440 * scale)
      }
      if primary != nil || secondary != nil {
        HStack(spacing: 10) {
          if let primary {
            Button(action: primary.perform) { label(primary).actionLabelColor(.black) }
              .actionPlate(round: false, height: 66) { $0.buttonStyle(.glassProminent).tint(Color.white) }
              .accessibilityIdentifier(primary.identifier ?? "\(identifier).primary")
          }
          if let secondary {
            Button(action: secondary.perform) {
              label(secondary)
                .actionLabelColor(secondary.isDestructive ? Color(red: 1, green: 105 / 255, blue: 97 / 255)
                                 : Color.KinoPub.text)
            }
            .actionPlate(round: false, height: 66) { $0.buttonStyle(.glass) }
            .accessibilityIdentifier(secondary.identifier ?? "\(identifier).secondary")
          }
        }
        .controlSize(.large)
        .padding(.top, 8)
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private func label(_ action: Action) -> some View {
    if let systemImage = action.systemImage {
      Label(action.title, systemImage: systemImage).font(.headline)
    } else {
      Text(action.title).font(.headline)
    }
  }
}
