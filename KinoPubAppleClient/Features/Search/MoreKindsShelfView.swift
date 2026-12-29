//
//  MoreKindsShelfView.swift
//  KinoPubAppleClient
//
//  The end of a TV's «Обзор» (docs/specs/tvos-1.3.md §6): the kinds it has no segment for (documentaries, concerts,
//  TV shows, 3D) as coloured tiles; each opens its catalog.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MoreKindsShelfView: View {
  let onSelect: (MediaType) -> Void
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

  private static let kinds = MediaType.discoverOrder.filter { !DiscoverTypeBar.mainKinds.contains($0) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ShelfHeader(title: "Shelf_MoreKinds")
      ScrollView(.horizontal) {
        HStack(spacing: metrics.cardSpacing) {
          ForEach(Array(Self.kinds.enumerated()), id: \.element) { index, type in
            Button { onSelect(type) } label: {
              // Other colours than the genres' first tiles above.
              DiscoverTile(title: Text(type.filterTitle), symbol: type.symbol, index: index + 5).reportsShelfFocus()
            }
            .cardButtonStyle()
            .accessibilityIdentifier("discover.kind.\(type.rawValue)")
          }
        }
        .padding(.horizontal, screenInset)
        .padding(.top, metrics.cardFocusRoom)
      }
      .scrollIndicators(.never)
      .shelfScrollClip()
    }
    .padding(.bottom, 6)
    .shelfArea()
  }
}
