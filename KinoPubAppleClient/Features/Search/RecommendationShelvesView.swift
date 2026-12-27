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
  /// Narrows the shelves to one kind (a TV's «Фильмы» / «Сериалы»).
  var kind: ContentKind = .all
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
        PosterShelf(title: title(for: shelf), subtitle: shelf.why, items: items(of: shelf),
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
    case .search: return store.shelves.filter { kind == .all || items(of: $0).count >= Self.fewest }
    case .main: return store.mainShelf.map { [$0] } ?? []
    }
  }

  /// A shelf narrowed to one kind with fewer titles than this is not worth a row.
  private static var fewest: Int { 4 }

  private func items(of shelf: RecommendationShelf) -> [MediaItem] {
    kind == .all ? shelf.items : MainShelfFilter.items(from: [shelf.items], kind: kind)
  }

  private func title(for shelf: RecommendationShelf) -> LocalizedStringKey {
    if placement == .main { return "Reco_Main_Title" }
    switch shelf.kind {
    case .similar: return "Reco_Similar_Title"
    case .taste: return "Reco_Taste_Title"
    }
  }
}
