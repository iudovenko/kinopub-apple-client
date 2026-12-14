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

class NavigationState: ObservableObject {
  @Published var columnVisibility = NavigationSplitViewVisibility.automatic
  @Published var selectedTab: NavigationTabs = .main
  // On iOS a pushed player would sit inside the tab / sidebar layout and squeeze the video: players are opened with
  // `PlayerLink` (sets `player`). As a fallback, player routes still appended by a `NavigationLink(value:)` are turned
  // into `player` (presented full screen) instead of being pushed.
  @Published var mainRoutes: [AppRoute] = [] { didSet { divertPlayer(\.mainRoutes) } }
  @Published var searchRoutes: [AppRoute] = [] { didSet { divertPlayer(\.searchRoutes) } }
  @Published var bookmarksRoutes: [AppRoute] = [] { didSet { divertPlayer(\.bookmarksRoutes) } }
  @Published var downloadsRoutes: [AppRoute] = [] { didSet { divertPlayer(\.downloadsRoutes) } }
  @Published var profileRoutes: [AppRoute] = [] { didSet { divertPlayer(\.profileRoutes) } }
  /// The player on screen (iOS).
  @Published var player: PlayerPresentation?
  /// Bumped every time the full screen player closes: screens under it refresh watch marks / downloads
  /// (`onAppear` does not fire when a cover goes away).
  @Published private(set) var playerDismissals = 0

  func playerDidDismiss() {
    playerDismissals += 1
  }

  private func divertPlayer(_ keyPath: ReferenceWritableKeyPath<NavigationState, [AppRoute]>) {
#if os(iOS)
    // Re-entrant safe: after the removal the last route is no longer a player.
    guard let presentation = self[keyPath: keyPath].last?.playerPresentation else { return }
    self[keyPath: keyPath].removeLast()
    player = presentation
#endif
  }
}
