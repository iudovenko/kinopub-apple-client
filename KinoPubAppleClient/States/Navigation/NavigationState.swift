//
//  NavigationState.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI

/// A player shown over the whole app (full screen cover on iOS).
struct PlayerPresentation: Identifiable {
  let id = UUID()
  let item: any PlayableItem
  let watchMode: WatchMode
  /// «Случайная серия»: each next episode is random too.
  var shuffle = false
  /// Only «Продолжить» resumes; other starts play from 0:00 and offer the saved position.
  var start: PlaybackStart = .resume
}

/// Opens the player: sets `NavigationState.player` on every platform; the window's `playerPresentation()` shows
/// it (a full screen cover on iOS, docs/specs/mac-architecture.md §3.4). Never pushed.
struct PlayerLink<Label: View>: View {
  @Environment(NavigationState.self) private var navigationState: NavigationState
  let item: any PlayableItem
  var watchMode: WatchMode = .media
  var start: PlaybackStart = .resume
  @ViewBuilder let label: () -> Label

  var body: some View {
    Button {
      // A double tap must not replace the player that is already being presented.
      guard navigationState.player == nil else { return }
      navigationState.player = PlayerPresentation(item: item, watchMode: watchMode, start: start)
    } label: {
      label()
    }
  }
}

@MainActor
@Observable
class NavigationState {
  var columnVisibility = NavigationSplitViewVisibility.automatic
  var selectedTab: NavigationTabs = .main
  // A pushed player would sit inside the tab / sidebar layout and squeeze the video: players are opened with
  // `PlayerLink` (sets `player`). As a fallback, player routes still appended by a `NavigationLink(value:)` are turned
  // into `player` (presented full screen) instead of being pushed.
  var mainRoutes: [AppRoute] = [] { didSet { divertPlayer(\.mainRoutes) } }
  var searchRoutes: [AppRoute] = [] { didSet { divertPlayer(\.searchRoutes) } }
  var bookmarksRoutes: [AppRoute] = [] { didSet { divertPlayer(\.bookmarksRoutes) } }
  var downloadsRoutes: [AppRoute] = [] { didSet { divertPlayer(\.downloadsRoutes) } }
  var profileRoutes: [AppRoute] = [] { didSet { divertPlayer(\.profileRoutes) } }
  var findRoutes: [AppRoute] = [] { didSet { divertPlayer(\.findRoutes) } }
  var historyRoutes: [AppRoute] = [] { didSet { divertPlayer(\.historyRoutes) } }
  /// «Библиотека»: bookmarks or downloads.
  var librarySegment: LibrarySegment = .bookmarks
  /// A bookmark folder asked for from elsewhere (Home's library shelves): «Библиотека» shows it.
  private(set) var requestedBookmarkFolder: Int?
  /// The player on screen.
  var player: PlayerPresentation?
  /// Bumped every time the full screen player closes: screens under it refresh watch marks / downloads
  /// (`onAppear` does not fire when a cover goes away).
  private(set) var playerDismissals = 0

  /// Pushes `route` onto the stack of the tab on screen.
  func push(_ route: AppRoute) {
    switch selectedTab {
    case .main, .tv: mainRoutes.append(route)
    case .search: searchRoutes.append(route)
    case .bookmarks: bookmarksRoutes.append(route)
    case .downloads: downloadsRoutes.append(route)
    case .profile: profileRoutes.append(route)
    case .find: findRoutes.append(route)
    case .history: historyRoutes.append(route)
    }
  }

  /// «Библиотека» at its downloads (iOS); the downloads tab on macOS.
  func openDownloads() {
#if os(iOS) || os(tvOS)
    librarySegment = .downloads
    selectedTab = .bookmarks
#else
    selectedTab = .downloads
#endif
  }

  /// «Библиотека» at the root, with this bookmark folder picked (remembered too, so a library not yet opened starts
  /// on it).
  func openBookmarkFolder(_ id: Int) {
    UserDefaults.standard.set(id, forKey: BookmarksCatalog.lastFolderKey)
    requestedBookmarkFolder = id
    librarySegment = .bookmarks
    bookmarksRoutes = []
    selectedTab = .bookmarks
  }

  /// The library has shown the requested folder.
  func didOpenBookmarkFolder() {
    requestedBookmarkFolder = nil
  }

  func playerDidDismiss() {
    playerDismissals += 1
  }

  private func divertPlayer(_ keyPath: ReferenceWritableKeyPath<NavigationState, [AppRoute]>) {
    // Re-entrant safe: after the removal the last route is no longer a player.
    guard let presentation = self[keyPath: keyPath].last?.playerPresentation else { return }
    self[keyPath: keyPath].removeLast()
    player = presentation
  }
}
