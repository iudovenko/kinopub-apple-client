//
//  GenresListView.swift
//  KinoPubAppleClient
//
//  «All ›» of the genres shelf: every genre as a tile, from the session cache or the snapshot on disk (the shelf
//  loaded them a moment ago); it asks the server only when there is neither.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct GenresListView: View {
  @Environment(\.appContext) private var appContext
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @State private var loader = ShelfLoader<[GenreGroup]>(snapshot: .init(name: "discover.genres", maxAge: 14 * 24 * 3600), freshFor: 24 * 3600)
  @State private var retryCount = 0

  private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

  var body: some View {
    Group {
      if let groups = loader.value, !groups.isEmpty {
        // Coloured cards have no frame to show: the big name alone.
        WallPage(title: Text("Shelf_Genres"), hasArt: false) {
          EmptyView()
        } content: {
          if let width = metrics.tileWidth {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: metrics.isFocusDriven ? width : width - 24), spacing: metrics.cardSpacing)],
                      spacing: metrics.cardSpacing) {
              ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
                  DiscoverTile(title: Text(group.title), symbol: group.symbol, index: index)
                }
                .cardButtonStyle()
              }
            }
            .padding(.horizontal, screenInset)
            .padding(.top, metrics.cardFocusRoom)
          } else {
            tiles(groups)
          }
        }
        .accessibilityIdentifier("genresList")
      } else if loader.failed {
        ErrorStateView(identifier: "genresList.error") { retryCount += 1 }
      } else {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(Color.KinoPub.background)
    .navigationTitle("Shelf_Genres")
    .inlineNavigationTitle()
    .task(id: retryCount) {
      let content = appContext.contentService
      await loader.load(label: "genresList", token: retryCount) { GenreGroup.group(try await SharedGenres.fetch(using: content)) }
    }
  }
  private func tiles(_ groups: [GenreGroup]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(groups) { group in
        NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
          Text(group.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
      }
    }
    .padding(16)
  }
}
