//
//  FilterChip.swift
//  KinoPubUI
//

import SwiftUI

/// Capsule chip of a filter bar: shows the criterion title while inactive and its current value while active
/// (highlighted with the accent color). Use it as the label of a `Menu` or a `Button`.
public struct FilterChipLabel: View {

  private let title: LocalizedStringKey
  private let value: Text?
  private let systemImage: String?
  private let isActive: Bool
  private let showsChevron: Bool
  @Environment(\.chromeMetrics) private var metrics

  public init(title: LocalizedStringKey, value: Text?, systemImage: String? = nil, isActive: Bool,
              showsChevron: Bool = true) {
    self.title = title
    self.value = value
    self.systemImage = systemImage
    self.isActive = isActive
    self.showsChevron = showsChevron
  }

  public var body: some View {
    HStack(spacing: 6) {
      if let systemImage {
        Image(systemName: systemImage)
          .imageScale(.small)
      }
      if isActive, let value {
        value.fontWeight(.semibold)
      } else {
        Text(title)
      }
      if showsChevron {
        Image(systemName: "chevron.down")
          .font(.caption2.weight(.bold))
          .opacity(0.7)
      }
    }
    .font(.subheadline)
    .lineLimit(1)
    // Black on the bright accent reads better than white (contrast), as on the folder chips.
    .foregroundStyle(isActive ? Color.black : Color.KinoPub.text)
    .padding(.horizontal, 14)
    .padding(.vertical, 8)
    .frame(minHeight: 40)
    // Design A: glass chips floating over the content, the active one tinted with the accent.
    .glassEffect(isActive ? .regular.tint(metrics.markTint) : .regular, in: Capsule())
    .contentShape(Capsule())
  }
}

public extension View {
  /// VoiceOver reads "<title>, <value>" for a filter chip, "Any" when nothing is selected.
  func filterChipAccessibility(title: LocalizedStringKey, value: Text?, isActive: Bool) -> some View {
    accessibilityLabel(Text(title))
      .accessibilityValue(isActive ? (value ?? Text("Filter_Any")) : Text("Filter_Any"))
      .accessibilityAddTraits(isActive ? .isSelected : [])
  }
}
