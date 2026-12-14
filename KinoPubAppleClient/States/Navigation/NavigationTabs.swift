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
  case search
  case bookmarks
  case downloads
  case profile
}
