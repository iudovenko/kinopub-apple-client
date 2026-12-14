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

  @StateObject private var loader = ShelfLoader<[MediaItem]>()
  let title: LocalizedStringKey
  let shortcut: MediaShortcut
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0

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
