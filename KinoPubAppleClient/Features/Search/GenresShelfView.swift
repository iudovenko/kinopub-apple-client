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
  /// Every genre at once, two across a phone (the search tab): browsing by genre is what the page is for.
  var isGrid = false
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
          if isGrid, let width = metrics.tileWidth {
            wall(groups, width: width)
          } else if let width = metrics.tileWidth {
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
  private func wall(_ groups: [GenreGroup], width: CGFloat) -> some View {
    let spacing = metrics.tileSpacing ?? metrics.cardSpacing
    return LazyVGrid(columns: [GridItem(.adaptive(minimum: width - 24), spacing: spacing)], spacing: spacing) {
      ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in tile(group, index: index) }
    }
    .padding(.horizontal, screenInset)
    .padding(.top, metrics.cardFocusRoom)
  }

  /// Every genre in one row of coloured cards (not on a Mac).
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
