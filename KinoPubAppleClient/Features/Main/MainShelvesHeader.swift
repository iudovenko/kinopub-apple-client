//
//  MainShelvesHeader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend
import KinoPubUI

/// Home: what is personal and what is on now. Each shelf is its own view; this only lists them.
/// Continue → What people watch now → New episodes (rare, so lower) → You might like.
/// A TV's Home holds only one's own titles: Continue → the library → New episodes; the picks are on «Обзор».
struct MainShelvesHeader: View {
  /// Owned by Home, which also hands it to the «Все» screen.
  var continueModel: ContinueWatchingModel
  var newEpisodesModel: NewEpisodesModel
  @Environment(\.chromeMetrics) private var metrics
  @AppStorage(AppFeatureFlags.showNewEpisodesKey) private var showNewEpisodes = true
  let content: VideoContentService
  let actions: UserActionsService
  let reloadToken: Int
  let onContinue: (ContinueItem) async -> Void

  var body: some View {
    ContinueWatchingView(model: continueModel, content: content, actions: actions, reloadToken: reloadToken, onOpen: onContinue)
    if metrics.homeHoldsOwnTitles {
      LibraryShelves(continueModel: continueModel, content: content, reloadToken: reloadToken)
    } else {
      ItemsShelfView(title: "Shelf_Hot", shortcut: .hot, content: content, reloadToken: reloadToken,
                     identifierPrefix: "main")
    }
    if showNewEpisodes {
      NewEpisodesShelf(model: newEpisodesModel, content: content, actions: actions, reloadToken: reloadToken,
                       hiddenIds: Set(continueModel.items.map(\.id)))
    }
    if !metrics.homeHoldsOwnTitles {
      // "You might like": one shelf from the shared session cache, with the All / Movies / Series switch.
      RecommendedForYouShelf(content: content)
    }
  }

}

/// The mockup's warm haze at the top of Home: the big card's frame, blurred, fading into black. Drawn behind the
/// scroll view (not in its content). No `backgroundExtensionEffect` under the iPad sidebar: on a large blurred layer
/// that moves with every scroll frame it is too expensive.
struct MainHaze: View {
  let first: ContinueItem?
  let scroll: MainHazeScroll

  var body: some View {
    haze
      .padding(.top, scroll.position.topInset - 144)
      .padding(.horizontal, -40)
      .offset(y: -scroll.position.offset)
  }

  @ViewBuilder
  private var haze: some View {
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
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }
}

/// Home's scroll position for the haze, in an object of its own: the scroll updates only the views that read it.
@MainActor
@Observable
final class MainHazeScroll {
  struct Position: Equatable {
    var offset: CGFloat = 0
    var topInset: CGFloat = 0
  }
  var position = Position()
}
