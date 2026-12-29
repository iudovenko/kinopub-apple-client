//
//  DiscoverTypeBar.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Discover's type segments: «Всё» (the feed) and one per kind of content (that kind's catalog).
/// The selected one is white with black text; one row that scrolls sideways. A TV (`discoverSplitsKinds`) has only
/// `mainKinds`, each with a feed of its own.
struct DiscoverTypeBar: View {

  static let mainKinds: [MediaType] = [.movie, .serial]

  let selected: MediaType?
  let onSelectAll: () -> Void
  let onSelect: (MediaType) -> Void
  /// Only «Фильмы» and «Сериалы», no «Всё».
  var mainKindsOnly = false
  /// A TV's kind feeds: the kind the focus rests on is picked (`selectsOnFocus`).
  var followsFocus = false
  /// Where the focus is in the kinds row (a TV: the page sends the focus that comes into the row to the picked kind).
  var focus: FocusState<DiscoverBarTarget?>.Binding?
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
        .padding(.horizontal, metrics.chipPadding ?? 12)
        .frame(minHeight: metrics.chipHeight ?? (sizeClass == .compact ? 36 : 32))
        .chipSelection(isSelected)
        .contentShape(Capsule())
        .leavesShelves()
        .selectsOnFocus(isSelected: isSelected, isEnabled: followsFocus, perform: action)
    }
    .chipButtonStyle()
    .modifier(BarTargetFocus(binding: focus, target: isSelected ? .selectedKind : .otherKind))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }
}

/// A control of Обзор's kinds row, for the page's focus.
enum DiscoverBarTarget: Hashable {
  case selectedKind, otherKind, filters, random
}

/// Binds a control's focus to the row's, when asked to.
struct BarTargetFocus: ViewModifier {
  let binding: FocusState<DiscoverBarTarget?>.Binding?
  let target: DiscoverBarTarget

  func body(content: Content) -> some View {
    if let binding { content.focused(binding, equals: target) } else { content }
  }
}
