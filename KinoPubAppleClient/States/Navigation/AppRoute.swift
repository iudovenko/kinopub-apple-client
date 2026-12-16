//
//  AppRoute.swift
//  KinoPubAppleClient
//
//  One route type for every tab's NavigationStack (replaces five near-identical enums).
//  Equality is by identity (ids), not by `hashValue`.
//

import Foundation
import KinoPubBackend

/// A playable item inside a route; two targets are equal when their items have the same id.
struct PlayerTarget: Hashable {
  let item: any PlayableItem
  static func == (lhs: PlayerTarget, rhs: PlayerTarget) -> Bool { lhs.item.id == rhs.item.id }
  func hash(into hasher: inout Hasher) { hasher.combine(item.id) }
}

enum AppRoute: Hashable {
  case details(MediaItem)
  /// Details opened by id only (e.g. from "Continue watching"): the screen loads the item itself.
  case detailsById(Int)
  /// Title page opened at its episodes, the up-next one highlighted («Choose another episode» on a Continue card).
  case episodes(Int)
  case player(PlayerTarget)
  case trailerPlayer(PlayerTarget)
  case collections
  case collection(MediaCollection)
  /// Items of a genre; the same title can carry several ids (one per content type).
  case genre(title: String, ids: [Int])
  case history
  case person(PersonQuery)
  /// The full list of a Discover shelf («Все ›»).
  case shelf(MediaShortcut)
  case genres
  /// The full «New episodes» list (from the saved shelf, no requests).
  case newEpisodes
  /// «Продолжить» › «Все»: every started title, one row each (Home only).
  case continueAll
  case recommendations

  static func player(_ item: any PlayableItem) -> AppRoute { .player(PlayerTarget(item: item)) }
  static func trailerPlayer(_ item: any PlayableItem) -> AppRoute { .trailerPlayer(PlayerTarget(item: item)) }

  static func == (lhs: AppRoute, rhs: AppRoute) -> Bool {
    switch (lhs, rhs) {
    case let (.details(a), .details(b)): a.id == b.id
    case let (.detailsById(a), .detailsById(b)): a == b
    case let (.episodes(a), .episodes(b)): a == b
    case let (.player(a), .player(b)): a == b
    case let (.trailerPlayer(a), .trailerPlayer(b)): a == b
    case (.collections, .collections), (.history, .history), (.genres, .genres), (.newEpisodes, .newEpisodes), (.continueAll, .continueAll),
         (.recommendations, .recommendations): true
    case let (.shelf(a), .shelf(b)): a == b
    case let (.person(a), .person(b)): a == b
    case let (.collection(a), .collection(b)): a == b
    case let (.genre(t1, i1), .genre(t2, i2)): t1 == t2 && i1 == i2
    default: false
    }
  }

  func hash(into hasher: inout Hasher) {
    switch self {
    case .details(let item): hasher.combine("details"); hasher.combine(item.id)
    case .detailsById(let id): hasher.combine("detailsById"); hasher.combine(id)
    case .episodes(let id): hasher.combine("episodes"); hasher.combine(id)
    case .player(let target): hasher.combine("player"); hasher.combine(target)
    case .trailerPlayer(let target): hasher.combine("trailer"); hasher.combine(target)
    case .collections: hasher.combine("collections")
    case .collection(let collection): hasher.combine("collection"); hasher.combine(collection)
    case .genre(let title, let ids): hasher.combine("genre"); hasher.combine(title); hasher.combine(ids)
    case .history: hasher.combine("history")
    case .shelf(let shortcut): hasher.combine("shelf"); hasher.combine(shortcut)
    case .genres: hasher.combine("genres")
    case .newEpisodes: hasher.combine("newEpisodes")
    case .continueAll: hasher.combine("continueAll")
    case .recommendations: hasher.combine("recommendations")
    case .person(let query): hasher.combine("person"); hasher.combine(query)
    }
  }

  var playerPresentation: PlayerPresentation? {
    switch self {
    case .player(let target): PlayerPresentation(item: target.item, watchMode: .media)
    case .trailerPlayer(let target): PlayerPresentation(item: target.item, watchMode: .trailer)
    default: nil
    }
  }
}
