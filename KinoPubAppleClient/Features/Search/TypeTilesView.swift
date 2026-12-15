//
//  TypeTilesView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// A compact tile per kind of content (icon over the name), at the top of Discover. A tap opens the catalog of that kind, most popular first.
struct TypeTilesView: View {

  let onSelect: (MediaType) -> Void

  private static let tiles: [(type: MediaType, symbol: String)] = [
    (.movie, "film"), (.serial, "tv"), (.docuserial, "globe.europe.africa"),
    (.documovie, "camera.viewfinder"), (.concert, "music.mic"), (.tvshow, "sparkles.tv"), (.threeD, "view.3d")
  ]

  /// One row that scrolls sideways on every size, each tile as wide as its name: no half-empty grid row and no
  /// hyphenated names.
  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 10) {
        ForEach(Self.tiles, id: \.type) { tile in
          tileButton(tile)
        }
      }
      .padding(.horizontal, 16)
    }
    .scrollClipDisabled()
    .padding(.bottom, 12)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover.types")
  }

  private func tileButton(_ tile: (type: MediaType, symbol: String)) -> some View {
    Button { onSelect(tile.type) } label: {
      HStack(spacing: 10) {
        Image(systemName: tile.symbol)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
          .frame(width: 30, height: 30)
          .background(Color.primary.opacity(0.12), in: Circle())
        Text(tile.type.title.localized)
          .font(.callout.weight(.bold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
          .fixedSize()
      }
      .padding(.leading, 10)
      .padding(.trailing, 16)
      .frame(minHeight: 52)
      .background(Color.KinoPub.skeleton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1.5))
      .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(tile.type.title.localized))
    .accessibilityIdentifier("discover.type.\(tile.type.rawValue)")
  }
}
