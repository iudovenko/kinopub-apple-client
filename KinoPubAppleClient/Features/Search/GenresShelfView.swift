//
//  GenresShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


struct GenresShelfView: View {
  @Environment(\.screenInset) private var screenInset

  @State private var loader = ShelfLoader<[GenreGroup]>(snapshot: .init(name: "discover.genres", maxAge: 14 * 24 * 3600), freshFor: 24 * 3600)
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0
  @State private var retryCount = 0
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  private var token: Int { reloadToken &+ retryCount &* 1000 }


  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) {
          await loader.load(label: "genres", token: token) { GenreGroup.group(try await SharedGenres.fetch(using: content)) }
        }
      if loader.failed {
        ShelfRetryRow(title: "Shelf_Genres", identifier: "discover.genres.error") { retryCount += 1 }
      } else if loader.value == nil, loader.isLoading {
        ShelfPlaceholder(identifier: "discover.genres.loading", height: 80)
      } else if let groups = loader.value, !groups.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Shelf_Genres", seeAll: .genres, seeAllIdentifier: "discover.genres.all")
          if let width = metrics.tileWidth {
            row(groups, width: width)
          } else {
            grid(groups)
          }
        }
        .padding(.bottom, 6)
        .shelfArea()
      }
    }
  }
  /// A TV: every genre in one row of coloured cards.
  private func row(_ groups: [GenreGroup], width: CGFloat) -> some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: metrics.cardSpacing) {
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
          tile(group, index: index).frame(width: width)
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
  }

  /// Two rows of tiles, name on the left and › on the right, as in the mockup: six across an iPad, three on a
  /// phone (three cut «Фантастика»); the rest is behind «Все ›».
  private func grid(_ groups: [GenreGroup]) -> some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: metrics.tileSpacing ?? 10),
                             count: sizeClass == .compact ? 2 : 6),
              spacing: metrics.tileSpacing ?? 10) {
      ForEach(Array(groups.prefix(sizeClass == .compact ? 6 : 12).enumerated()), id: \.element.id) { index, group in
        tile(group, index: index)
      }
    }
    .padding(.horizontal, screenInset)
  }

  private func tile(_ group: GenreGroup, index: Int) -> some View {
    NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
      DiscoverTile(title: Text(group.title), symbol: group.symbol, index: index).reportsShelfFocus()
    }
    .cardButtonStyle()
    .accessibilityIdentifier("discover.genre")
  }
}
