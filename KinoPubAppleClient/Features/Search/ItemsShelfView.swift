//
//  ItemsShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


/// Horizontal poster shelf for `/v1/items/fresh|popular`. Renders nothing while empty or unavailable.
struct ItemsShelfView: View {

  @State private var loader: ShelfLoader<[MediaItem]>
  let title: LocalizedStringKey
  let shortcut: MediaShortcut
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0

  init(title: LocalizedStringKey, shortcut: MediaShortcut, content: VideoContentService, reloadToken: Int = 0) {
    self.title = title
    self.shortcut = shortcut
    self.content = content
    self.reloadToken = reloadToken
    _loader = State(wrappedValue: ShelfLoader(snapshot: .init(name: "discover.\(shortcut.rawValue)", maxAge: 7 * 24 * 3600),
                                              freshFor: 6 * 3600))
  }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: reloadToken) { await load() }
      if let items = loader.value, !items.isEmpty {
        PosterShelf(title: title, items: items) { AppRoute.details($0) }
      }
    }
  }

  private func load() async {
    await loader.load(label: "\(shortcut.rawValue)", token: reloadToken) {
      var page = try await content.fetchShelf(shortcut: shortcut, type: nil)
      if page.items.isEmpty {
        // Not sure the API accepts a missing type: fall back to movies.
        page = try await content.fetchShelf(shortcut: shortcut, type: .movie)
      }
      return Array(page.items.prefix(20))
    }
  }
}
