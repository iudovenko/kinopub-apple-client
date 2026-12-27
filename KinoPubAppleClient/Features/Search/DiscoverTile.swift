//
//  DiscoverTile.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// A genre or a kind of content: a coloured card with the name and a faint symbol (on a TV it lifts in focus). On a Mac
/// a quiet tile with the name on the left and › on the right.
struct DiscoverTile: View {
  let title: Text
  let symbol: String
  /// Its place in the row: neighbours differ in colour.
  let index: Int
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.tileWidth != nil { card } else { tile }
  }

  private var card: some View {
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    let hue = Self.hues[index % Self.hues.count]
    return LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.62),
                                   Color(hue: hue, saturation: 0.75, brightness: 0.26)],
                          startPoint: .topLeading, endPoint: .bottomTrailing)
      .overlay(alignment: .topTrailing) {
        Image(systemName: symbol)
          .font(.system(size: metrics.tileSymbolSize, weight: .semibold))
          .foregroundStyle(.white.opacity(0.22))
          .padding(metrics.isFocusDriven ? 18 : 12)
          .accessibilityHidden(true)
      }
      .overlay(alignment: .bottomLeading) {
        title
          .font(.system(size: metrics.isFocusDriven ? 28 : 18, weight: .bold))
          .foregroundStyle(.white)
          .lineLimit(2)
          .minimumScaleFactor(0.7)
          .multilineTextAlignment(.leading)
          .padding(metrics.isFocusDriven ? 20 : 12)
      }
      .frame(height: metrics.tileHeight)
      .clipShape(shape)
      .contentShape(shape)
      .artworkLift(cornerRadius: metrics.posterCornerRadius)
  }

  private var tile: some View {
    let shape = RoundedRectangle(cornerRadius: sizeClass == .compact ? 14 : 12, style: .continuous)
    return HStack(spacing: 6) {
      title
        .font(.system(size: metrics.chipTextSize ?? (sizeClass == .compact ? 16 : 14), weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
    }
    .padding(.horizontal, 14)
    .frame(height: metrics.tileHeight ?? (sizeClass == .compact ? 48 : 44))
    .background(Color.white.opacity(0.06), in: shape)
    .overlay { shape.strokeBorder(Color.white.opacity(0.08)) }
    .contentShape(shape)
  }

  private static let hues: [Double] = [0.60, 0.96, 0.08, 0.75, 0.47, 0.02, 0.55, 0.85, 0.34]
}

extension GenreGroup {
  /// The genres come from the server by name only.
  var symbol: String {
    let name = title.lowercased()
    return Self.symbols.first { name.contains($0.part) }?.symbol ?? "film.fill"
  }

  /// The first match wins: «мелодрама» stands before «драма».
  private static let symbols: [(part: String, symbol: String)] = [
    ("мелодрам", "heart.fill"), ("комед", "face.smiling.inverse"), ("боев", "flame.fill"), ("драм", "theatermasks.fill"),
    ("ужас", "moon.stars.fill"), ("фантаст", "sparkles"), ("фэнтези", "wand.and.stars"), ("триллер", "bolt.fill"),
    ("детектив", "magnifyingglass"), ("крим", "lock.fill"), ("мульт", "paintpalette.fill"), ("аниме", "paintpalette.fill"),
    ("приключ", "map.fill"), ("семей", "house.fill"), ("детск", "teddybear.fill"), ("истор", "building.columns.fill"),
    ("воен", "shield.fill"), ("спорт", "trophy.fill"), ("музык", "music.note"), ("мюзикл", "music.note"),
    ("биограф", "person.fill"), ("вестерн", "sun.max.fill"), ("природ", "leaf.fill"), ("живот", "pawprint.fill"),
    ("наук", "atom"), ("космос", "globe.europe.africa.fill"), ("путешеств", "airplane"), ("кулинар", "fork.knife"),
  ]
}

extension MediaType {
  var symbol: String {
    switch self {
    case .movie: "film.fill"
    case .serial: "play.square.stack.fill"
    case .threeD: "cube.fill"
    case .concert: "music.mic"
    case .documovie: "camera.fill"
    case .docuserial: "square.stack.fill"
    case .tvshow: "tv.fill"
    }
  }
}
