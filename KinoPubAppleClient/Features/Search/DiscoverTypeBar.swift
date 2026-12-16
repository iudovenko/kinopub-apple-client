//
//  DiscoverTypeBar.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Discover's type segments: «Всё» (the feed) and one per kind of content (that kind's catalog).
/// The selected one is white with black text; one row that scrolls sideways.
struct DiscoverTypeBar: View {

  let selected: MediaType?
  let onSelectAll: () -> Void
  let onSelect: (MediaType) -> Void
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 2) {
        segment(Text("Discover_All"), isSelected: selected == nil, identifier: "discover.type.all", action: onSelectAll)
        ForEach(MediaType.discoverOrder) { type in
          segment(Text(type.filterTitle), isSelected: selected == type, identifier: "discover.type.\(type.rawValue)") {
            onSelect(type)
          }
        }
      }
      .padding(3)
      .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    }
    .shelfScrollClip()
    // Phone: the last visible segment slides under a fade instead of being cut at the edge («Документа»).
    .mask {
      if sizeClass == .compact {
        HStack(spacing: 0) {
          Color.black
          LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 32)
        }
      } else {
        Color.black
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover.types")
  }

  private func segment(_ title: Text, isSelected: Bool, identifier: String,
                       action: @escaping () -> Void) -> some View {
    Button(action: action) {
      title
        .font(.system(size: 14, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
        .padding(.horizontal, 12)
        .frame(minHeight: sizeClass == .compact ? 36 : 32)
        .background(isSelected ? Color.white : Color.clear, in: Capsule())
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }
}
