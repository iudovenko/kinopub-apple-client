//
//  TypeTilesView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// «Что искать»: a tile per kind of content. A tap opens the catalog of that kind, most popular first.
struct TypeTilesView: View {

  let onSelect: (MediaType) -> Void

  private static let tiles: [(type: MediaType, symbol: String)] = [
    (.movie, "film"), (.serial, "tv"), (.docuserial, "globe.europe.africa"),
    (.documovie, "camera.viewfinder"), (.concert, "music.mic"), (.tvshow, "sparkles.tv"), (.threeD, "view.3d")
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ShelfHeader(title: "Shelf_Types")
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(spacing: 10) {
          ForEach(Self.tiles, id: \.type) { tile in
            Button { onSelect(tile.type) } label: {
              Label { Text(tile.type.title.localized) } icon: { Image(systemName: tile.symbol) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.KinoPub.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.KinoPub.skeleton, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("discover.type.\(tile.type.rawValue)")
          }
        }
        .padding(.horizontal, 16)
      }
      .scrollClipDisabled()
    }
    .padding(.bottom, 12)
    .accessibilityIdentifier("discover.types")
  }
}
