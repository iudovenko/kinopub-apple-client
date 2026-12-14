//
//  DiscoverFeed.swift
//  KinoPubBackend
//

import Foundation

/// A time of year the Discover tab can celebrate: the matching server collection is promoted to the top card.
public enum SeasonalTheme: String, CaseIterable, Sendable {
  case newYear, valentine, halloween

  /// Which theme is on for a date (nil outside every season).
  public static func current(_ date: Date, calendar: Calendar = .current) -> SeasonalTheme? {
    let c = calendar.dateComponents([.month, .day], from: date)
    guard let month = c.month, let day = c.day else { return nil }
    switch (month, day) {
    case (12, _), (1, 1...14): return .newYear
    case (2, 7...14): return .valentine
    case (10, 20...31): return .halloween
    default: return nil
    }
  }

  /// Lower-cased stems matched against a collection title.
  public var keywords: [String] {
    switch self {
    case .newYear: ["новогод", "рождеств", "зимн", "новый год"]
    case .valentine: ["романт", "любов", "мелодрам"]
    case .halloween: ["ужас", "хэллоуин", "хеллоуин", "мистик"]
    }
  }

  /// The most viewed collection whose title matches the theme.
  public func pick(from collections: [MediaCollection]) -> MediaCollection? {
    collections
      .filter { collection in
        let title = collection.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return keywords.contains { title.contains($0) }
      }
      .max { ($0.views ?? 0) < ($1.views ?? 0) }
  }
}

public enum DiscoverFeed {
  /// Puts collections found by a seasonal title search in front of the list (no repeats), so the season's card can
  /// be picked even when its collection is not among the most viewed.
  public static func merge(seasonal: [MediaCollection], into list: [MediaCollection]) -> [MediaCollection] {
    var seen = Set<Int>()
    return (seasonal + list).filter { seen.insert($0.id).inserted }
  }

  /// The collection for the top card: a seasonal one, else the most viewed that has a poster.
  public static func hero(from collections: [MediaCollection], now: Date = .now, calendar: Calendar = .current)
    -> (collection: MediaCollection, theme: SeasonalTheme?)? {
    if let theme = SeasonalTheme.current(now, calendar: calendar), let match = theme.pick(from: collections) {
      return (match, theme)
    }
    guard let top = collections.filter({ $0.posterURL != nil }).max(by: { ($0.views ?? 0) < ($1.views ?? 0) }) else { return nil }
    return (top, nil)
  }

  /// The year for «Лучшее за год»: in the first weeks the new year has too few releases to rank.
  public static func topYear(for date: Date, calendar: Calendar = .current) -> Int {
    let c = calendar.dateComponents([.year, .month], from: date)
    let year = c.year ?? 2025
    return (c.month ?? 1) <= 2 ? year - 1 : year
  }
}
