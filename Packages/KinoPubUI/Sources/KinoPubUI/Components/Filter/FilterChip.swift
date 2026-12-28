//
//  FilterChip.swift
//  KinoPubUI
//

import SwiftUI

public extension View {
  /// VoiceOver reads "<title>, <value>" for a filter chip, "Any" when nothing is selected.
  func filterChipAccessibility(title: LocalizedStringKey, value: Text?, isActive: Bool) -> some View {
    accessibilityLabel(Text(title))
      .accessibilityValue(isActive ? (value ?? Text("Filter_Any")) : Text("Filter_Any"))
      .accessibilityAddTraits(isActive ? .isSelected : [])
  }
}
