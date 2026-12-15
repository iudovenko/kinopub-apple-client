//
//  InlineErrorCard.swift
//
//  A failed part of a screen says so in its own place, the rest of the screen stays.
//

import SwiftUI

/// A compact card in place of content that failed to load: icon, a title, one line of explanation and «Retry»
/// (accent with black text, the one retry style of the app). When narrow, the button goes under the text.
public struct InlineErrorCard: View {

  private let title: LocalizedStringKey
  private let message: LocalizedStringKey
  private let systemImage: String
  private let secondaryTitle: LocalizedStringKey?
  private let secondaryAction: (() -> Void)?
  private let identifier: String
  private let action: () -> Void

  public init(title: LocalizedStringKey = "Error_Server_Title",
              message: LocalizedStringKey = "Error_Server_Hint",
              systemImage: String = "wifi.exclamationmark",
              secondaryTitle: LocalizedStringKey? = nil,
              secondaryAction: (() -> Void)? = nil,
              identifier: String,
              action: @escaping () -> Void) {
    self.title = title
    self.message = message
    self.systemImage = systemImage
    self.secondaryTitle = secondaryTitle
    self.secondaryAction = secondaryAction
    self.identifier = identifier
    self.action = action
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 16) {
        icon
        texts
        Spacer(minLength: 8)
        buttons
      }
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .top, spacing: 14) {
          icon
          texts
        }
        buttons
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(identifier)
  }

  private var icon: some View {
    Image(systemName: systemImage)
      .font(.title2)
      .foregroundStyle(.secondary)
      .frame(width: 32)
      .accessibilityHidden(true)
  }

  private var texts: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .font(.headline)
        .foregroundStyle(Color.KinoPub.text)
      Text(message)
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private var buttons: some View {
    HStack(spacing: 10) {
      if let secondaryTitle, let secondaryAction {
        Button(action: secondaryAction) {
          Text(secondaryTitle)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(Color.KinoPub.accent)
      }
      Button(action: action) {
        // Icon and text spelled out: a form row would turn a `Label` into its icon only.
        HStack(spacing: 6) {
          Image(systemName: "arrow.clockwise").accessibilityHidden(true)
          Text("Error_Retry")
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.black)
        .padding(.horizontal, 6)
        .frame(minHeight: 36)
      }
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.capsule)
      .tint(Color.KinoPub.accent)
      .accessibilityIdentifier("\(identifier).retry")
    }
    .fixedSize()
    .frame(maxHeight: 52)
  }
}

#Preview {
  InlineErrorCard(identifier: "preview.error") {}
    .padding()
    .preferredColorScheme(.dark)
}
