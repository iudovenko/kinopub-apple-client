//
//  Recommendations.swift
//  KinoPubBackend
//
//  Pure logic of the personalised shelves: what the user watched (from the history), a genre / country taste
//  profile, ranking of candidates and de-duplication between shelves. No networking here: the app fetches,
//  this decides.
//

import Foundation

// MARK: - Watch signals

/// One watched title, collapsed from the per-episode history rows.
public struct WatchSignal: Equatable {
  public let id: Int
  public let title: String
  /// `movie`, `serial`, ... as reported by the history.
  public let type: String?
  public let year: Int?
  /// Most recent `last_seen` of the title.
  public let lastSeen: Date?
  /// Distinct history rows (episodes) of the title.
  public let episodes: Int
  /// Progress of the most recent row, 0...1, when the duration is known.
  public let progress: Double?
  public let isSeries: Bool

  public init(id: Int, title: String, type: String?, year: Int?, lastSeen: Date?, episodes: Int,
              progress: Double?, isSeries: Bool) {
    self.id = id
    self.title = title
    self.type = type
    self.year = year
    self.lastSeen = lastSeen
    self.episodes = episodes
    self.progress = progress
    self.isSeries = isSeries
  }

  /// Localised part of a "Russian / Original" title.
  public var shortTitle: String {
    title.components(separatedBy: " / ")[0].trimmingCharacters(in: .whitespaces)
  }

  /// Collapses history rows (newest first, as the API returns them) into one signal per title, keeping that order.
  public static func collapse(_ history: [HistoryEntry]) -> [WatchSignal] {
    var order: [Int] = []
    var rows: [Int: [HistoryEntry]] = [:]
    for entry in history {
      if rows[entry.item.id] == nil { order.append(entry.item.id) }
      rows[entry.item.id, default: []].append(entry)
    }
    return order.compactMap { id in
      guard let entries = rows[id], let latest = entries.first else { return nil }
      let lastSeen = entries.compactMap(\.lastSeen).max().map { Date(timeIntervalSince1970: TimeInterval($0)) }
      let episodeKeys = Set(entries.map { entry -> String in
        if let media = entry.media {
          return "\(media.snumber ?? 0)-\(media.number ?? media.id ?? 0)"
        }
        return "item"
      })
      var progress: Double?
      if let time = latest.time, let duration = latest.media?.duration, duration > 0 {
        progress = min(max(time / duration, 0), 1)
      }
      return WatchSignal(id: id, title: latest.item.title ?? "", type: latest.item.type, year: latest.item.year,
                         lastSeen: lastSeen, episodes: episodeKeys.count, progress: progress,
                         isSeries: entries.contains(where: \.isSeries))
    }
  }

  /// How much the user engaged with the title, 0...1. A movie opened and dropped within the first minutes is 0:
  /// it says nothing about the taste (or says the opposite).
  public var engagement: Double {
    if isSeries {
      return min(1, 0.35 + 0.15 * Double(episodes))
    }
    guard let progress else { return 0.6 }
    if progress < Recommendations.sampledProgress { return 0 }
    return 0.4 + 0.6 * min(progress / 0.9, 1)
  }

  /// Recency × engagement. `rank` (position in the history) stands in for a missing `lastSeen`.
  public func weight(now: Date, rank: Int) -> Double {
    let recency: Double
    if let lastSeen {
      let days = max(now.timeIntervalSince(lastSeen) / 86_400, 0)
      recency = pow(0.5, days / Recommendations.recencyHalfLifeDays)
    } else {
      recency = pow(0.5, Double(rank) / 5)
    }
    return recency * engagement
  }
}

// MARK: - Taste profile

/// Genres / countries of a title, from its details (the history rows do not carry them).
public struct TitleFeatures: Equatable {
  public let id: Int
  public let genres: [TypeClass]
  public let countryIds: [Int]
  public let type: String?
  public let year: Int?

  public init(id: Int, genres: [TypeClass], countryIds: [Int], type: String?, year: Int?) {
    self.id = id
    self.genres = genres
    self.countryIds = countryIds
    self.type = type
    self.year = year
  }

  public init(_ item: MediaItem) {
    self.init(id: item.id, genres: item.genres, countryIds: item.countries.map(\.id), type: item.type, year: item.year)
  }
}

/// A candidate for the taste shelf, reduced to what the ranking needs.
public struct Candidate: Equatable {
  public let id: Int
  public let genreIds: [Int]
  public let countryIds: [Int]
  public let year: Int
  public let kinopoiskRating: Double?
  public let imdbRating: Double?
  /// Largest known vote count, `nil` when none is reported.
  public let votes: Int?

  public init(id: Int, genreIds: [Int], countryIds: [Int], year: Int, kinopoiskRating: Double?, imdbRating: Double?,
              votes: Int?) {
    self.id = id
    self.genreIds = genreIds
    self.countryIds = countryIds
    self.year = year
    self.kinopoiskRating = kinopoiskRating
    self.imdbRating = imdbRating
    self.votes = votes
  }

  public init(_ item: MediaItem) {
    let votes = [item.kinopoiskVotes, item.imdbVotes].compactMap { $0 }.max()
    self.init(id: item.id, genreIds: item.genres.map(\.id), countryIds: item.countries.map(\.id), year: item.year,
              kinopoiskRating: item.kinopoiskRating, imdbRating: item.imdbRating, votes: votes)
  }

  /// Best known external score; 0 counts as unknown (the API sends 0 for "no rating").
  public var bestRating: Double? {
    let values = [kinopoiskRating, imdbRating].compactMap { $0 }.filter { $0 > 0 }
    return values.max()
  }
}

/// `/v1/items` parameters for the taste shelf.
public struct TasteQuery: Equatable {
  public let type: MediaType?
  public let genreIds: [Int]
  /// `2012-2026`; nil means any year.
  public let year: String?
}

/// Weighted genre / country / type preferences computed on device from the history.
public struct TasteProfile: Equatable {

  public let genreScores: [Int: Double]
  public let genreTitles: [Int: String]
  public let countryScores: [Int: Double]
  public let typeScores: [String: Double]
  /// Weighted 20th percentile of the watched years: the taste shelf does not dig older than this.
  public let yearFloor: Int?
  /// Titles that contributed (had features and a non-zero weight).
  public let sampleSize: Int

  /// Builds the profile. `signals` is newest first; titles without features are skipped.
  public static func build(signals: [WatchSignal], features: [Int: TitleFeatures], now: Date) -> TasteProfile {
    var genres: [Int: Double] = [:]
    var titles: [Int: String] = [:]
    var countries: [Int: Double] = [:]
    var types: [String: Double] = [:]
    var years: [(year: Int, weight: Double)] = []
    var sample = 0
    for (rank, signal) in signals.enumerated() {
      let weight = signal.weight(now: now, rank: rank)
      guard weight > 0, let feature = features[signal.id] else { continue }
      sample += 1
      // A title with many genres must not outvote one with a single, precise genre.
      let genreShare = weight / Double(max(feature.genres.count, 1)).squareRoot()
      for genre in feature.genres {
        genres[genre.id, default: 0] += genreShare
        if let title = genre.title, !title.isEmpty { titles[genre.id] = title }
      }
      let countryShare = weight / Double(max(feature.countryIds.count, 1))
      for country in feature.countryIds { countries[country, default: 0] += countryShare }
      if let type = feature.type ?? signal.type { types[type, default: 0] += weight }
      if let year = feature.year ?? signal.year, year > 1900 { years.append((year, weight)) }
    }
    return TasteProfile(genreScores: genres, genreTitles: titles, countryScores: countries, typeScores: types,
                        yearFloor: Self.percentile(years, 0.2), sampleSize: sample)
  }

  /// Enough signal to say something about the taste.
  public var isUsable: Bool { sampleSize >= 2 && !genreScores.isEmpty }

  public func topGenres(_ count: Int) -> [Int] {
    Array(genreScores.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(count).map(\.key))
  }

  public func topGenreTitles(_ count: Int) -> [String] {
    topGenres(count).compactMap { genreTitles[$0] }
  }

  /// Most watched content type; ties go to the alphabetically first one for determinism.
  public var dominantType: MediaType? {
    typeScores.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
      .lazy.compactMap { MediaType(rawValue: $0.key) }.first
  }

  /// Queries to try in order until the shelf is full. Whether a comma-separated `genre` is AND or OR and whether
  /// the year range is accepted are unverified, so they narrow down to one genre and then drop the year.
  public func queries(currentYear: Int) -> [TasteQuery] {
    let type = dominantType
    let year = yearFloor.map { "\(min($0, currentYear))-\(currentYear)" }
    let genres = topGenres(2)
    var result: [TasteQuery] = []
    if genres.count == 2 { result.append(TasteQuery(type: type, genreIds: genres, year: year)) }
    if let first = genres.first {
      result.append(TasteQuery(type: type, genreIds: [first], year: year))
      if year != nil { result.append(TasteQuery(type: type, genreIds: [first], year: nil)) }
    }
    return result
  }

  /// 0...1-ish affinity of a candidate: genres matter most, then the external rating, then the country.
  public func score(_ candidate: Candidate) -> Double {
    let topGenreScore = genreScores.values.max() ?? 0
    var genreMatch = 0.0
    if topGenreScore > 0 {
      let matched = candidate.genreIds.compactMap { genreScores[$0] }.sorted(by: >).prefix(2)
      genreMatch = min(matched.reduce(0, +) / (topGenreScore * 1.5), 1)
    }
    let topCountryScore = countryScores.values.max() ?? 0
    var countryMatch = 0.0
    if topCountryScore > 0 {
      countryMatch = min((candidate.countryIds.compactMap { countryScores[$0] }.max() ?? 0) / topCountryScore, 1)
    }
    let rating = candidate.bestRating.map { min(max(($0 - 6) / 3, 0), 1) } ?? 0
    return 0.6 * genreMatch + 0.25 * rating + 0.15 * countryMatch
  }

  private static func percentile(_ values: [(year: Int, weight: Double)], _ fraction: Double) -> Int? {
    let sorted = values.sorted { $0.year < $1.year }
    let total = sorted.reduce(0) { $0 + $1.weight }
    guard total > 0 else { return nil }
    var running = 0.0
    for value in sorted {
      running += value.weight
      if running >= total * fraction { return value.year }
    }
    return sorted.last?.year
  }
}

// MARK: - Selection

public enum Recommendations {

  /// Below this progress a movie counts as opened and dropped, not watched.
  public static let sampledProgress = 0.05
  public static let recencyHalfLifeDays = 30.0
  /// Shelves with fewer items look broken: hide them.
  public static let minShelfCount = 4
  public static let maxShelfCount = 20
  /// External score below which the taste shelf does not recommend a title.
  public static let minRating = 6.5
  /// A title with fewer votes (when the count is known) is too obscure to recommend.
  public static let minVotes = 1_000

  /// Source titles for "Because you watched X", newest first: titles actually watched, not just opened.
  public static func seeds(from signals: [WatchSignal], limit: Int) -> [WatchSignal] {
    Array(signals.filter { $0.engagement >= 0.4 && !$0.shortTitle.isEmpty }.prefix(limit))
  }

  /// Titles whose genres are worth fetching for the profile: the heaviest ones.
  public static func profileSources(from signals: [WatchSignal], now: Date, limit: Int) -> [WatchSignal] {
    let weighted = signals.enumerated().map { ($0.element, $0.element.weight(now: now, rank: $0.offset)) }
    return Array(weighted.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0))
  }

  /// Taste shelf: drops excluded, unrated / badly rated and obscure titles, orders by affinity.
  public static func rankByTaste<T>(_ items: [T], candidate: (T) -> Candidate, profile: TasteProfile,
                                    excluding: Set<Int>) -> [T] {
    var seen = excluding
    let scored: [(item: T, score: Double, index: Int)] = items.enumerated().compactMap { index, item in
      let value = candidate(item)
      guard seen.insert(value.id).inserted else { return nil }
      guard let rating = value.bestRating, rating >= minRating else { return nil }
      if let votes = value.votes, votes > 0, votes < minVotes { return nil }
      // Must share at least one of the user's genres: the query may have been relaxed.
      guard value.genreIds.contains(where: { profile.genreScores[$0] != nil }) else { return nil }
      return (item, profile.score(value), index)
    }
    return scored.sorted { $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score }.map(\.item)
  }

  /// Takes up to `limit` items not yet `claimed` and claims them. Returns nil (claiming nothing) when fewer than
  /// `minCount` remain: a shelf that thin is hidden and must not steal items from the next one.
  public static func claim<T>(_ items: [T], id: (T) -> Int, claimed: inout Set<Int>,
                              minCount: Int = minShelfCount, limit: Int = maxShelfCount) -> [T]? {
    var local = claimed
    var result: [T] = []
    for item in items where result.count < limit {
      if local.insert(id(item)).inserted { result.append(item) }
    }
    guard result.count >= minCount else { return nil }
    claimed = local
    return result
  }
}

public extension Recommendations {
  /// `claim` for `MediaItem`s.
  static func claim(_ items: [MediaItem], claimed: inout Set<Int>, minCount: Int = minShelfCount,
                    limit: Int = maxShelfCount) -> [MediaItem]? {
    claim(items, id: \.id, claimed: &claimed, minCount: minCount, limit: limit)
  }

  static func rankByTaste(_ items: [MediaItem], profile: TasteProfile, excluding: Set<Int>) -> [MediaItem] {
    rankByTaste(items, candidate: Candidate.init, profile: profile, excluding: excluding)
  }
}
