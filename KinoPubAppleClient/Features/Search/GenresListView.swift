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
      if metrics.wallTitleSize != nil {
        wall
      } else {
        list
      }
    }
    .navigationTitle("Shelf_Genres")
    .inlineNavigationTitle()
    .task(id: retryCount) {
      let content = appContext.contentService
      await loader.load(label: "genresList", token: retryCount) { GenreGroup.group(try await SharedGenres.fetch(using: content)) }
    }
  }

  /// A TV: «Жанры» in big letters with the count, then the shelf's coloured cards, the whole names on them (a row of
  /// plain capsules cut them: «Фантасти…»), lifting in focus without a platter.
  private var wall: some View {
    let groups = loader.value ?? []
    return WallPage(title: Text("Shelf_Genres"),
                    subtitle: groups.isEmpty ? nil : Text("Genres_Count \(groups.count)")) {
      EmptyView()
    } content: {
      if !groups.isEmpty {
        // Tiles of a fixed size from the page's margin, a shelf's gap between them both ways (in wider cells the gap
        // across was 60 against 40 down).
        let tile = metrics.tileWidth ?? 300
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tile, maximum: tile), spacing: metrics.cardSpacing,
                                     alignment: .topLeading)],
                  alignment: .leading, spacing: metrics.cardSpacing) {
          ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
            NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
              DiscoverTile(title: Text(group.title), symbol: group.symbol, index: index)
            }
            .cardButtonStyle()
            .accessibilityIdentifier("discover.genre")
          }
        }
        .padding(.horizontal, screenInset)
        .padding(.top, metrics.cardFocusRoom)
        .accessibilityIdentifier("genresList")
      } else if loader.failed {
        ErrorStateView(identifier: "genresList.error") { retryCount += 1 }
          .frame(maxWidth: .infinity, minHeight: 400)
      } else {
        ProgressView().frame(maxWidth: .infinity, minHeight: 400)
      }
    }
  }

  private var list: some View {
    Group {
      if let groups = loader.value, !groups.isEmpty {
        ScrollView {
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
        .accessibilityIdentifier("genresList")
      } else if loader.failed {
        ErrorStateView(identifier: "genresList.error") { retryCount += 1 }
      } else {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(Color.KinoPub.background)
  }
}
