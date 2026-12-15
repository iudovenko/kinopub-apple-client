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

  private static let tints: [Color] = [
    Color(red: 0.17, green: 0.48, blue: 0.42), Color(red: 0.18, green: 0.29, blue: 0.54),
    Color(red: 0.25, green: 0.49, blue: 0.23), Color(red: 0.11, green: 0.44, blue: 0.54),
    Color(red: 0.36, green: 0.23, blue: 0.54), Color(red: 0.66, green: 0.38, blue: 0.16),
    Color(red: 0.29, green: 0.35, blue: 0.16)
  ]

  /// iPad: a grid, four to a row. iPhone: one row that scrolls sideways, so the shelves start on the first screen.
  /// Each tile: a big target, a coloured disc, the name.
  var body: some View {
    Group {
      if sizeClass == .compact {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 10) {
            ForEach(Array(Self.tiles.enumerated()), id: \.element.type) { index, tile in
              tileButton(tile, index: index).frame(width: 168)
            }
          }
          .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
      } else {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
          ForEach(Array(Self.tiles.enumerated()), id: \.element.type) { index, tile in
            tileButton(tile, index: index)
          }
        }
        .padding(.horizontal, 16)
      }
    }
    .padding(.bottom, 12)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover.types")
  }

  private func tileButton(_ tile: (type: MediaType, symbol: String), index: Int) -> some View {
    Button { onSelect(tile.type) } label: {
      HStack(spacing: 10) {
        Image(systemName: tile.symbol)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.white)
          .frame(width: 32, height: 32)
          .background(Self.tints[index % Self.tints.count].gradient, in: Circle())
        Text(tile.type.title.localized)
          .font(.callout.weight(.bold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 12)
      .frame(minHeight: 60)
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
