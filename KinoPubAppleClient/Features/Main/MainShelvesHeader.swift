//
//  MainShelvesHeader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend
import KinoPubUI

/// Home: what is personal and what is on now. Each shelf is its own view; this only lists them.
/// Continue → What people watch now → New episodes (rare, so lower) → You might like.
struct MainShelvesHeader: View {
  /// Owned by Home, which also hands it to the «Все» screen.
  var continueModel: ContinueWatchingModel
  var newEpisodesModel: NewEpisodesModel
  @AppStorage(AppFeatureFlags.showNewEpisodesKey) private var showNewEpisodes = true
  let content: VideoContentService
  let actions: UserActionsService
  let reloadToken: Int
  let onContinue: (ContinueItem) async -> Void
  var onChooseEpisode: (ContinueItem) -> Void = { _ in }

  var body: some View {
    ContinueWatchingView(model: continueModel, content: content, actions: actions, reloadToken: reloadToken, onOpen: onContinue,
                         onChooseEpisode: onChooseEpisode)
      .background(alignment: .top) { heroBackdrop }
    ItemsShelfView(title: "Shelf_Hot", shortcut: .hot, content: content, reloadToken: reloadToken,
                   identifierPrefix: "main")
    if showNewEpisodes {
      NewEpisodesShelf(model: newEpisodesModel, content: content, actions: actions, reloadToken: reloadToken,
                       hiddenIds: Set(continueModel.items.map(\.id)))
    }
    // "You might like": one shelf from the shared session cache, with the All / Movies / Series switch.
    RecommendedForYouShelf(content: content)
  }

  /// The mockup's warm haze at the top of Home: the big card's frame, blurred, fading into black.
  @ViewBuilder
  private var heroBackdrop: some View {
    let first = continueModel.items.first
    if let url = URL(string: first?.entry.media?.thumbnail ?? first?.entry.item.posters?.wide ?? first?.entry.item.posters?.medium ?? "") {
      CachedImage(url: url) { phase in
        if case .success(let image) = phase {
          image.resizable().scaledToFill()
        } else {
          Color.clear
        }
      }
      .frame(height: 520)
      .frame(maxWidth: .infinity)
      .blur(radius: 60)
      .opacity(0.5)
      .mask(LinearGradient(colors: [.black, .black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
      .padding(.top, -160)
      .padding(.horizontal, -40)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }
}
