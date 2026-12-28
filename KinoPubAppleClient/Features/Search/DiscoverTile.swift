//
//  DiscoverTile.swift
//  KinoPubAppleClient
//
//  A genre or a kind of content as a coloured card on a TV's Обзор (docs/specs/tvos-1.3.md §7): the name at the
//  bottom left, a faint symbol at the top right, a muted gradient (`DiscoverTilePalette`), and the lift of every card
//  in focus. Touch screens keep their quiet tiles (`GenresShelfView.grid`).
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct DiscoverTile: View {
  let title: Text
  let symbol: String
  /// Its place in the row: neighbours differ in colour.
  let index: Int
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    DiscoverTilePalette.gradient(at: index)
      .overlay(alignment: .topTrailing) {
        Image(systemName: symbol)
          .font(.system(size: metrics.tileSymbolSize, weight: .semibold))
          .foregroundStyle(.white.opacity(0.18))
          .padding(16)
          .accessibilityHidden(true)
      }
      .overlay(alignment: .bottomLeading) {
        title
          .font(.system(size: metrics.tileTitleSize, weight: .bold))
          .foregroundStyle(.white)
          .lineLimit(2)
          .minimumScaleFactor(0.7)
          .multilineTextAlignment(.leading)
          .padding(20)
      }
      .frame(width: metrics.tileWidth, height: metrics.tileHeight)
      .clipShape(shape)
      .contentShape(shape)
      .artworkLift(cornerRadius: metrics.posterCornerRadius)
  }
}

extension GenreGroup {
  /// A symbol for the genre's tile; the genres come from the server by name only.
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
  /// A symbol for the kind's tile.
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
