//
//  DiscoverTypeBar.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Discover's type segments: «Всё» (the feed) and one per kind of content (that kind's catalog).
/// The selected one is white with black text; one row that scrolls sideways. A TV has only `mainKinds`, each with a
/// feed of its own.
struct DiscoverTypeBar: View {

  static let mainKinds: [MediaType] = [.movie, .serial]

  let selected: MediaType?
  let onSelectAll: () -> Void
  let onSelect: (MediaType) -> Void
  /// Only «Фильмы» and «Сериалы».
  var mainKindsOnly = false
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  /// Segments are hidden past the trailing edge.
  @State private var moreToTheRight = false

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 2) {
        if !mainKindsOnly {
          segment(Text("Discover_All"), isSelected: selected == nil, identifier: "discover.type.all", action: onSelectAll)
        }
        ForEach(mainKindsOnly ? Self.mainKinds : MediaType.discoverOrder) { type in
          segment(Text(type.filterTitle), isSelected: selected == type, identifier: "discover.type.\(type.rawValue)") {
            onSelect(type)
          }
        }
      }
      .padding(3)
      .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
      // Room for the focus lift inside the clipped scroll view (a TV).
      .padding(.vertical, metrics.chipFocusRoom)
      .padding(.horizontal, metrics.chipFocusRoom)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
    // Whenever segments run past the edge (a phone, an unfolded foldable, a narrow iPad window), the last visible one
    // slides under a fade instead of being cut («Документа»); scrolled to the end, the fade goes.
    .onScrollGeometryChange(for: Bool.self) { geometry in
      geometry.contentSize.width - geometry.contentOffset.x - geometry.containerSize.width > 1
    } action: { _, more in
      moreToTheRight = more
    }
    .mask {
      if moreToTheRight {
        HStack(spacing: 0) {
          Color.black
          LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(width: metrics.typeBarFadeWidth)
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
        .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
        .padding(.horizontal, metrics.chipPadding ?? 12)
        .frame(minHeight: metrics.chipHeight ?? (sizeClass == .compact ? 36 : 32))
        .background(isSelected ? Color.white : Color.clear, in: Capsule())
        .contentShape(Capsule())
    }
    .chipButtonStyle()
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }
}
