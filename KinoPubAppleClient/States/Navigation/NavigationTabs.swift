//
//  NavigationTabs.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation

/// Switches for unfinished parts of the app. Launch arguments land in UserDefaults too (`-showTVTab YES`).
enum AppFeatureFlags {
  static let showTVTabKey = "showTVTab"
  /// «New episodes» on Home: on by default; off means the shelf is not even created, so it costs no requests.
  static let showNewEpisodesKey = "home.showNewEpisodes"
}

enum NavigationTabs {
  case main
  case tv
  /// «Обзор»: the shelves and the catalog.
  case search
  /// On iOS the «Библиотека» tab: bookmarks and downloads behind one switch (`LibrarySegment`).
  case bookmarks
  /// macOS only: iOS shows downloads inside «Библиотека».
  case downloads
  case profile
  /// The search tab (the system's search role): one search for the whole app.
  case find
  /// macOS only: «История» in the sidebar (iOS opens it from Profile).
  case history
}

/// What «Библиотека» shows.
enum LibrarySegment: Hashable {
  case bookmarks
  case downloads
}
