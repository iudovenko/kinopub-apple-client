//
//  RecommendationShelvesView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


/// The personalised shelves of `RecommendationsStore`. Hidden while there is nothing to show; a skeleton row
/// stands in during the first computation.
struct RecommendationShelvesView<Route: Hashable>: View {

  private var store = RecommendationsStore.shared
  @Environment(AuthState.self) private var authState: AuthState
  let placement: RecommendationPlacement
  let content: VideoContentService
  let route: (MediaItem) -> Route

  /// The tabs exist before sign-in: start only once authorised, forget everything on sign-out.
  private var isAuthorized: Bool { authState.userState == .authorized }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Color.clear.frame(height: 0)
        .task(id: isAuthorized) {
          if isAuthorized {
            await store.load(content: content)
          } else {
            store.reset()
          }
        }
      if store.showsPlaceholder {
        PosterShelf(title: placement == .main ? "Reco_Main_Title" : "Reco_Taste_Title",
                    items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true, route: route)
          .transition(.opacity)
      }
      ForEach(shelves) { shelf in
        PosterShelf(title: title(for: shelf), subtitle: shelf.why, items: shelf.items,
                    originalTitles: placement != .main, route: route)
          .transition(.opacity)
      }
    }
    .animation(.default, value: store.shelves)
    .animation(.default, value: store.showsPlaceholder)
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      if isAuthorized { store.retryIfFailed(content: content) }
    }
  }

  private var shelves: [RecommendationShelf] {
    switch placement {
    case .search: return store.shelves
    case .main: return store.mainShelf.map { [$0] } ?? []
    }
  }

  private func title(for shelf: RecommendationShelf) -> LocalizedStringKey {
    if placement == .main { return "Reco_Main_Title" }
    switch shelf.kind {
    case .similar: return "Reco_Similar_Title"
    case .taste: return "Reco_Taste_Title"
    }
  }
}
