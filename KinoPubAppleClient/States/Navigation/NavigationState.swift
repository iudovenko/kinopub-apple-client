//
//  NavigationState.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend

/// A player shown over the whole app (full screen cover on iOS).
struct PlayerPresentation: Identifiable {
  let id = UUID()
  let item: any PlayableItem
  let watchMode: WatchMode
}

/// Opens the player. On iOS it sets `NavigationState.player` directly (full screen cover, never pushed);
/// on macOS it pushes `route` into the current navigation stack.
struct PlayerLink<Label: View>: View {
  @EnvironmentObject private var navigationState: NavigationState
  let item: any PlayableItem
  var watchMode: WatchMode = .media
  /// The route pushed on macOS.
  let route: any Hashable
  @ViewBuilder let label: () -> Label

  var body: some View {
#if os(iOS)
    Button {
      // A double tap must not replace the player that is already being presented.
      guard navigationState.player == nil else { return }
      navigationState.player = PlayerPresentation(item: item, watchMode: watchMode)
    } label: {
      label()
    }
#else
    NavigationLink(value: route, label: label)
#endif
  }
}

/// Routes that may carry a player push.
protocol PlayerRoute {
  var playerPresentation: PlayerPresentation? { get }
}

class NavigationState: ObservableObject {
  @Published var columnVisibility = NavigationSplitViewVisibility.automatic
  @Published var selectedTab: NavigationTabs = .main
  // On iOS a pushed player would sit inside the tab / sidebar layout and squeeze the video: players are opened with
  // `PlayerLink` (sets `player`). As a fallback, player routes still appended by a `NavigationLink(value:)` are turned
  // into `player` (presented full screen) instead of being pushed.
  @Published var mainRoutes: [MainRoutes] = [] { didSet { divertPlayer(\.mainRoutes) } }
  @Published var searchRoutes: [SearchRoutes] = [] { didSet { divertPlayer(\.searchRoutes) } }
  @Published var bookmarksRoutes: [BookmarksRoutes] = [] { didSet { divertPlayer(\.bookmarksRoutes) } }
  @Published var downloadsRoutes: [DownloadsRoutes] = [] { didSet { divertPlayer(\.downloadsRoutes) } }
  @Published var profileRoutes: [ProfileRoutes] = [] { didSet { divertPlayer(\.profileRoutes) } }
  /// The player on screen (iOS).
  @Published var player: PlayerPresentation?
  /// Bumped every time the full screen player closes: screens under it refresh watch marks / downloads
  /// (`onAppear` does not fire when a cover goes away).
  @Published private(set) var playerDismissals = 0

  func playerDidDismiss() {
    playerDismissals += 1
  }

  private func divertPlayer<Route: PlayerRoute>(_ keyPath: ReferenceWritableKeyPath<NavigationState, [Route]>) {
#if os(iOS)
    // Re-entrant safe: after the removal the last route is no longer a player.
    guard let presentation = self[keyPath: keyPath].last?.playerPresentation else { return }
    self[keyPath: keyPath].removeLast()
    player = presentation
#endif
  }
}

extension MainRoutes: PlayerRoute {
  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let item): PlayerPresentation(item: item, watchMode: .media)
    case .trailerPlayer(let item): PlayerPresentation(item: item, watchMode: .trailer)
    case .details, .detailsById: nil
    }
  }
}

extension SearchRoutes: PlayerRoute {
  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let item): PlayerPresentation(item: item, watchMode: .media)
    case .trailerPlayer(let item): PlayerPresentation(item: item, watchMode: .trailer)
    case .details, .collections, .collection, .genre: nil
    }
  }
}

extension BookmarksRoutes: PlayerRoute {
  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let item): PlayerPresentation(item: item, watchMode: .media)
    case .trailerPlayer(let item): PlayerPresentation(item: item, watchMode: .trailer)
    case .bookmark, .details: nil
    }
  }
}

extension DownloadsRoutes: PlayerRoute {
  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let item): PlayerPresentation(item: item, watchMode: .media)
    case .trailerPlayer(let item): PlayerPresentation(item: item, watchMode: .trailer)
    }
  }
}

extension ProfileRoutes: PlayerRoute {
  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let item): PlayerPresentation(item: item, watchMode: .media)
    case .trailerPlayer(let item): PlayerPresentation(item: item, watchMode: .trailer)
    case .history, .details, .detailsById: nil
    }
  }
}
