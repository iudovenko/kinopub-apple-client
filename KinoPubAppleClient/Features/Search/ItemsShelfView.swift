//
//  ItemsShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


/// Horizontal poster shelf for `/v1/items/hot|fresh|popular`. Renders nothing while empty or unavailable.
struct ItemsShelfView: View {

  @State private var loader: ShelfLoader<[MediaItem]>
  let title: LocalizedStringKey
  let shortcut: MediaShortcut
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0
  /// Accessibility identifiers: `<prefix>.shelf.<shortcut>` (`main` on Home, `discover` on Discover).
  let identifierPrefix: String
  /// Bumped by the Retry button of a failed shelf.
  @State private var retryCount = 0
  private var token: Int { reloadToken &+ retryCount &* 1000 }

  init(title: LocalizedStringKey, shortcut: MediaShortcut, content: VideoContentService, reloadToken: Int = 0,
       identifierPrefix: String = "discover") {
    self.title = title
    self.identifierPrefix = identifierPrefix
    self.shortcut = shortcut
    self.content = content
    self.reloadToken = reloadToken
    _loader = State(wrappedValue: ShelfLoader(snapshot: .init(name: "discover.\(shortcut.rawValue)", maxAge: 7 * 24 * 3600),
                                              freshFor: 6 * 3600))
  }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) { await load() }
      if loader.failed {
        ShelfRetryRow(title: title, identifier: "\(identifierPrefix).shelf.\(shortcut.rawValue).error") { retryCount += 1 }
      } else if loader.value == nil {
        // From the first frame (before the request starts): blank posters in the real shelf's geometry.
        PosterShelf(title: title, items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true) { AppRoute.details($0) }
          .loadingPlaceholder(title: title, identifier: "\(identifierPrefix).shelf.\(shortcut.rawValue).loading")
          .transition(.opacity)
      } else if let items = loader.value, !items.isEmpty {
        PosterShelf(title: title, items: items, seeAll: .shelf(shortcut),
                    seeAllIdentifier: "\(identifierPrefix).shelf.\(shortcut.rawValue).all",
                    originalTitles: identifierPrefix == "discover") { AppRoute.details($0) }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("\(identifierPrefix).shelf.\(shortcut.rawValue)")
          .onAppear { if identifierPrefix == "main" { FirstShelvesMark.end() } }
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.25), value: loader.value == nil)
  }

  private func load() async {
    await loader.load(label: "\(shortcut.rawValue)", token: token) {
      // The API refuses these lists without a type (400): ask for movies and series, then interleave them.
      let content = content, shortcut = shortcut
      async let movies = try? await content.fetchShelf(shortcut: shortcut, type: .movie).items
      async let series = try? await content.fetchShelf(shortcut: shortcut, type: .serial).items
      let lists = [await movies, await series]
      guard lists.contains(where: { $0 != nil }) else { throw URLError(.cannotConnectToHost) }
      return ShelfMerge.interleave(lists.map { $0 ?? [] }, id: \.id, limit: 20)
    }
  }
}
