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

  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 10) {
        ForEach(Self.tiles, id: \.type) { tile in
          Button { onSelect(tile.type) } label: {
            VStack(spacing: 6) {
              Image(systemName: tile.symbol)
                .font(.title3)
                .foregroundStyle(Color.KinoPub.accent)
              Text(tile.type.title.localized)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.KinoPub.text)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
                .frame(height: 34, alignment: .top) // the icons line up whatever the name length
            }
            .padding(.horizontal, 8)
            .frame(width: sizeClass == .compact ? 96 : 124, height: 84)
            .background(Color.KinoPub.skeleton, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(tile.type.title.localized))
          .accessibilityIdentifier("discover.type.\(tile.type.rawValue)")
        }
      }
      .padding(.horizontal, 16)
    }
    .scrollClipDisabled()
    .padding(.bottom, 12)
    .accessibilityIdentifier("discover.types")
  }
}
