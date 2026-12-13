//
//  FilterModel.swift
//  KinoPubAppleClient
//
//  Created by Claude on 13.12.2026.
//

import Foundation
import KinoPubBackend

/// Client-side filter applied to the loaded catalog / search results.
/// Works on fields every item already has, so it does not depend on server-side filter parameters.
struct MediaFilter: Equatable {

  static let minYear = 1920
  static var maxYear: Int { Calendar.current.component(.year, from: Date()) }

  /// `nil` means "any year".
  var yearFrom: Int?
  var yearTo: Int?
  var genreIds: Set<Int> = []
  /// Kinopoisk / IMDb score ranges, 0...10 means "any".
  var kinopoiskFrom: Double = 0
  var kinopoiskTo: Double = 10
  var imdbFrom: Double = 0
  var imdbTo: Double = 10

  var kinopoiskActive: Bool { kinopoiskFrom > 0 || kinopoiskTo < 10 }
  var imdbActive: Bool { imdbFrom > 0 || imdbTo < 10 }

  var isActive: Bool {
    yearFrom != nil || yearTo != nil || !genreIds.isEmpty || kinopoiskActive || imdbActive
  }

  /// Number of independently active criteria.
  var activeCount: Int {
    [yearFrom != nil || yearTo != nil, !genreIds.isEmpty, kinopoiskActive, imdbActive].filter { $0 }.count
  }

  func matches(_ item: MediaItem) -> Bool {
    if item.skeleton ?? false { return true }
    if let yearFrom, item.year < yearFrom { return false }
    if let yearTo, item.year > yearTo { return false }
    if !genreIds.isEmpty, Set(item.genres.map(\.id)).isDisjoint(with: genreIds) { return false }
    if kinopoiskActive {
      let score = item.kinopoiskRating ?? 0
      if score < kinopoiskFrom || score > kinopoiskTo { return false }
    }
    if imdbActive {
      let score = item.imdbRating ?? 0
      if score < imdbFrom || score > imdbTo { return false }
    }
    return true
  }

  func apply(to items: [MediaItem]) -> [MediaItem] {
    isActive ? items.filter(matches) : items
  }
}
