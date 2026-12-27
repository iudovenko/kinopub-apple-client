//
//  MoreKindsShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// The kinds «Обзор» has no tab for (documentaries, concerts, TV shows…): tiles that open their catalogs.
struct MoreKindsShelfView: View {
  let onSelect: (MediaType) -> Void
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

  private static let kinds = MediaType.discoverOrder.filter { !DiscoverTypeBar.mainKinds.contains($0) }

  /// One row on a TV; as many as fit elsewhere, two across a phone.
  private var columns: [GridItem] {
    let spacing = metrics.tileSpacing ?? 10
    if !metrics.isFocusDriven, let width = metrics.tileWidth { return [GridItem(.adaptive(minimum: width - 24), spacing: spacing)] }
    return Array(repeating: GridItem(.flexible(), spacing: spacing), count: Self.kinds.count)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ShelfHeader(title: "Shelf_MoreKinds")
      LazyVGrid(columns: columns, spacing: metrics.tileSpacing ?? 10) {
        ForEach(Array(Self.kinds.enumerated()), id: \.element) { index, type in
          Button { onSelect(type) } label: {
            DiscoverTile(title: Text(type.filterTitle), symbol: type.symbol, index: index + 3).reportsShelfFocus()
          }
            .cardButtonStyle()
            .accessibilityIdentifier("discover.kind.\(type.rawValue)")
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
    }
    .padding(.bottom, 6)
    .focusGroup()
    .shelfArea()
  }
}
