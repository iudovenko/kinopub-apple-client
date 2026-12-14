//
//  Routes.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import KinoPubBackend

enum MainRoutes: Hashable {
  case details(MediaItem)
  /// Details opened by id only (e.g. from "Continue watching"): the screen loads the item itself.
  case detailsById(Int)
  case player(any PlayableItem)
  case trailerPlayer(any PlayableItem)
  
  func hash(into hasher: inout Hasher) {
    switch self {
    case .details(let item):
      hasher.combine("details")
      hasher.combine(item)
    case .detailsById(let id):
      hasher.combine("id")
      hasher.combine(id)
    case .player(let item):
      hasher.combine("player")
      hasher.combine(item.id)
    case .trailerPlayer(let item):
      hasher.combine("trailer")
      hasher.combine(item.id)
    }
  }
  
  static func == (lhs: MainRoutes, rhs: MainRoutes) -> Bool {
    rhs.hashValue == lhs.hashValue
  }
}

enum BookmarksRoutes: Hashable {
  case bookmark(Bookmark)
  case details(MediaItem)
  case player(any PlayableItem)
  case trailerPlayer(any PlayableItem)
  
  func hash(into hasher: inout Hasher) {
    switch self {
    case .bookmark(let bookmark):
      hasher.combine("bookmark")
      hasher.combine(bookmark)
    case .details(let item):
      hasher.combine("details")
      hasher.combine(item)
    case .player(let item):
      hasher.combine("player")
      hasher.combine(item.id)
    case .trailerPlayer(let item):
      hasher.combine("trailer")
      hasher.combine(item.id)
    }
  }
  
  static func == (lhs: BookmarksRoutes, rhs: BookmarksRoutes) -> Bool {
    rhs.hashValue == lhs.hashValue
  }
}

enum DownloadsRoutes: Hashable {
  case player(any PlayableItem)
  case trailerPlayer(any PlayableItem)
  
  func hash(into hasher: inout Hasher) {
    switch self {
    case .player(let item):
      hasher.combine("player")
      hasher.combine(item.id)
    case .trailerPlayer(let item):
      hasher.combine("trailer")
      hasher.combine(item.id)
    }
  }
  
  static func == (lhs: DownloadsRoutes, rhs: DownloadsRoutes) -> Bool {
    rhs.hashValue == lhs.hashValue
  }
}

/// Routes of the Search / Discover tab.
enum SearchRoutes: Hashable {
  case details(MediaItem)
  case player(any PlayableItem)
  case trailerPlayer(any PlayableItem)
  case collections
  case collection(MediaCollection)
  /// Items of a genre; the same title can carry several ids (one per content type).
  case genre(title: String, ids: [Int])

  func hash(into hasher: inout Hasher) {
    switch self {
    case .details(let item):
      hasher.combine(item)
    case .player(let item):
      hasher.combine("player")
      hasher.combine(item.id)
    case .trailerPlayer(let item):
      hasher.combine("trailer")
      hasher.combine(item.id)
    case .collections:
      hasher.combine("collections")
    case .collection(let collection):
      hasher.combine(collection)
    case .genre(let title, let ids):
      hasher.combine(title)
      hasher.combine(ids)
    }
  }

  static func == (lhs: SearchRoutes, rhs: SearchRoutes) -> Bool {
    rhs.hashValue == lhs.hashValue
  }
}

/// Routes of the Profile tab (history and the titles opened from it).
enum ProfileRoutes: Hashable {
  case history
  case details(MediaItem)
  case detailsById(Int)
  case player(any PlayableItem)
  case trailerPlayer(any PlayableItem)

  func hash(into hasher: inout Hasher) {
    switch self {
    case .history:
      hasher.combine("history")
    case .details(let item):
      hasher.combine(item)
    case .detailsById(let id):
      hasher.combine("id")
      hasher.combine(id)
    case .player(let item):
      hasher.combine("player")
      hasher.combine(item.id)
    case .trailerPlayer(let item):
      hasher.combine("trailer")
      hasher.combine(item.id)
    }
  }

  static func == (lhs: ProfileRoutes, rhs: ProfileRoutes) -> Bool {
    rhs.hashValue == lhs.hashValue
  }
}
