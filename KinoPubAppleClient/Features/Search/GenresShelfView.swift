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
  private var tileRadius: CGFloat { sizeClass == .compact ? 14 : 12 }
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
          if metrics.tileWidth != nil {
            row(groups)
          } else {
            grid(groups)
          }
        }
        .padding(.bottom, 6)
        .shelfArea()
      }
    }
  }

  /// A TV: every genre in one row of coloured cards that lift in focus.
  private func row(_ groups: [GenreGroup]) -> some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: metrics.cardSpacing) {
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
          NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
            DiscoverTile(title: Text(group.title), symbol: group.symbol, index: index).reportsShelfFocus()
          }
          .cardButtonStyle()
          .accessibilityIdentifier("discover.genre")
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
  }

  /// Touch screens: the quiet tiles of the mockup.
  private func grid(_ groups: [GenreGroup]) -> some View {
    // Two rows of tiles, name on the left and › on the right, as in the mockup: six across an iPad, three on a
    // phone (three cut «Фантастика»); the rest is behind «Все ›».
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: metrics.tileSpacing ?? 10),
                             count: sizeClass == .compact ? 2 : 6),
              spacing: metrics.tileSpacing ?? 10) {
      ForEach(groups.prefix(sizeClass == .compact ? 6 : 12)) { group in
        NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
          HStack(spacing: 6) {
            Text(group.title)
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
          .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: tileRadius, style: .continuous))
          .overlay { RoundedRectangle(cornerRadius: tileRadius, style: .continuous).strokeBorder(Color.white.opacity(0.08)) }
          .contentShape(RoundedRectangle(cornerRadius: tileRadius, style: .continuous))
          .reportsShelfFocus()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.genre")
      }
    }
    .padding(.horizontal, screenInset)
  }
}
