//
//  CatalogFilter.swift
//  KinoPubBackend
//

import Foundation

/// Catalog filter shared by the Main tab filter sheet and the Search tab filter bar (one source of truth).
///
/// Where each criterion is applied:
/// - **Browse** (empty query, `/v1/items` via `DiscoverItemsRequest`): `type`, `genreIds`, `countryIds`, the year
///   range and `sort` go to the server (`discoverQuery`). Ratings and quality have no known server parameter and
///   are applied client-side (`apply(to:)`).
/// - **Search** (`/v1/items/search` via `SearchItemsRequest`): only `type` (and `q`) go to the server
///   (`searchType`); genres, countries, years, ratings, quality and sort are applied client-side
///   (`apply(to:)` + `sort.sorted(_:)`).
///
/// `apply(to:)` checks every criterion, also those already sent to the server: it is cheap, and it keeps results
/// correct if the server ignores a parameter whose exact syntax is unverified (e.g. the `year` range).
public struct CatalogFilter: Codable, Equatable {

  public static let minYear = 1920
  public static var maxYear: Int { Calendar.current.component(.year, from: Date()) }
  /// Minimum score the "rating" chip offers, 0 means "any".
  public static let ratingThresholds: [Double] = [6, 7, 7.5, 8, 8.5]

  /// `nil` means every content type. Server-side in both modes.
  public var type: MediaType?
  /// `nil` means "any year".
  public var yearFrom: Int?
  public var yearTo: Int?
  public var genreIds: Set<Int> = []
  public var countryIds: Set<Int> = []
  /// Kinopoisk / IMDb score ranges, 0...10 means "any". Client-side only.
  public var kinopoiskFrom: Double = 0
  public var kinopoiskTo: Double = 10
  public var imdbFrom: Double = 0
  public var imdbTo: Double = 10
  /// Client-side only, see `QualityFilter`.
  public var quality: QualityFilter?
  public var sort: CatalogSort = .relevance

  public init(type: MediaType? = nil,
              yearFrom: Int? = nil,
              yearTo: Int? = nil,
              genreIds: Set<Int> = [],
              countryIds: Set<Int> = [],
              kinopoiskFrom: Double = 0,
              kinopoiskTo: Double = 10,
              imdbFrom: Double = 0,
              imdbTo: Double = 10,
              quality: QualityFilter? = nil,
              sort: CatalogSort = .relevance) {
    self.type = type
    self.yearFrom = yearFrom
    self.yearTo = yearTo
    self.genreIds = genreIds
    self.countryIds = countryIds
    self.kinopoiskFrom = kinopoiskFrom
    self.kinopoiskTo = kinopoiskTo
    self.imdbFrom = imdbFrom
    self.imdbTo = imdbTo
    self.quality = quality
    self.sort = sort
  }

  // MARK: State

  public var yearActive: Bool { yearFrom != nil || yearTo != nil }
  public var kinopoiskActive: Bool { kinopoiskFrom > 0 || kinopoiskTo < 10 }
  public var imdbActive: Bool { imdbFrom > 0 || imdbTo < 10 }

  /// Number of independently active criteria (sort is an order, not a criterion).
  public var activeCount: Int {
    [type != nil, yearActive, !genreIds.isEmpty, !countryIds.isEmpty, kinopoiskActive, imdbActive, quality != nil]
      .filter { $0 }.count
  }

  public var isActive: Bool { activeCount > 0 }

  /// Active criteria without the type: on Discover the type is the selected segment, not a filter.
  public var criteriaCount: Int { activeCount - (type == nil ? 0 : 1) }

  /// Discover has no catalog of "every type": a filter (or a sort) chosen on «Всё» opens Movies.
  /// A default filter stays default (the feed), a chosen type is kept.
  public func normalizedForBrowsing() -> CatalogFilter {
    guard !isDefault, type == nil else { return self }
    var copy = self
    copy.type = .movie
    return copy
  }

  /// `true` when nothing differs from a fresh filter, sort included.
  public var isDefault: Bool { self == CatalogFilter() }

  public mutating func reset() { self = CatalogFilter() }

  // MARK: Year

  public var yearRange: ClosedRange<Int>? {
    guard yearActive else { return nil }
    let from = yearFrom ?? Self.minYear
    let to = max(yearTo ?? Self.maxYear, from)
    return from...to
  }

  public mutating func setYear(_ preset: YearPreset?) {
    let range = preset?.range
    yearFrom = range?.lowerBound
    yearTo = range?.upperBound
  }

  /// The preset matching the current range, if any.
  public var yearPreset: YearPreset? {
    guard let range = yearRange else { return nil }
    return YearPreset.all.first { $0.range == range }
  }

  /// `/v1/items` `year` value: `2024` or `1990-1999`. The range syntax is unverified, see the type comment.
  public var serverYear: String? {
    guard let range = yearRange else { return nil }
    return range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)-\(range.upperBound)"
  }

  // MARK: Server-side parameters

  /// Parameters of `/v1/items` (browse mode, empty query).
  public var discoverQuery: DiscoverQuery {
    DiscoverQuery(type: type,
                  genreIds: genreIds.sorted(),
                  countryIds: countryIds.sorted(),
                  year: serverYear,
                  sort: sort.itemsSort?.field,
                  descending: sort.itemsSort?.descending ?? false)
  }

  /// A reduced query for when the full one is rejected by the server: type and sort only, everything else is
  /// left to `apply(to:)`.
  public var safeDiscoverQuery: DiscoverQuery {
    DiscoverQuery(type: type, genreIds: [], countryIds: [], year: nil,
                  sort: sort.itemsSort?.field, descending: sort.itemsSort?.descending ?? false)
  }

  /// The only filter parameter `/v1/items/search` is known to accept.
  public var searchType: MediaType? { type }

  // MARK: Client-side

  public func matches(_ item: MediaItem) -> Bool {
    if item.skeleton ?? false { return true }
    if let type, !item.type.isEmpty, item.type != type.rawValue { return false }
    if let range = yearRange, !range.contains(item.year) { return false }
    if !genreIds.isEmpty, Set(item.genres.map(\.id)).isDisjoint(with: genreIds) { return false }
    if !countryIds.isEmpty, Set(item.countries.map(\.id)).isDisjoint(with: countryIds) { return false }
    if kinopoiskActive {
      let score = item.kinopoiskRating ?? 0
      if score < kinopoiskFrom || score > kinopoiskTo { return false }
    }
    if imdbActive {
      let score = item.imdbRating ?? 0
      if score < imdbFrom || score > imdbTo { return false }
    }
    if let quality, QualityFilter.isKnown(item.quality), item.quality < quality.minimumValue { return false }
    return true
  }

  public func apply(to items: [MediaItem]) -> [MediaItem] {
    isActive ? items.filter(matches) : items
  }

  // MARK: Codable (tolerant: a field added later must not wipe the saved filter)

  private enum CodingKeys: String, CodingKey {
    case type, yearFrom, yearTo, genreIds, countryIds, kinopoiskFrom, kinopoiskTo, imdbFrom, imdbTo, quality, sort
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    type = try? c.decodeIfPresent(MediaType.self, forKey: .type)
    yearFrom = try? c.decodeIfPresent(Int.self, forKey: .yearFrom)
    yearTo = try? c.decodeIfPresent(Int.self, forKey: .yearTo)
    genreIds = (try? c.decodeIfPresent(Set<Int>.self, forKey: .genreIds)) ?? []
    countryIds = (try? c.decodeIfPresent(Set<Int>.self, forKey: .countryIds)) ?? []
    kinopoiskFrom = (try? c.decodeIfPresent(Double.self, forKey: .kinopoiskFrom)) ?? 0
    kinopoiskTo = (try? c.decodeIfPresent(Double.self, forKey: .kinopoiskTo)) ?? 10
    imdbFrom = (try? c.decodeIfPresent(Double.self, forKey: .imdbFrom)) ?? 0
    imdbTo = (try? c.decodeIfPresent(Double.self, forKey: .imdbTo)) ?? 10
    quality = try? c.decodeIfPresent(QualityFilter.self, forKey: .quality)
    sort = (try? c.decodeIfPresent(CatalogSort.self, forKey: .sort)) ?? .relevance
  }
}

// MARK: - Server query

/// Everything `DiscoverItemsRequest` needs, computed from a filter. Equatable so a model can tell whether a filter
/// change needs a new request or only a client-side re-filter.
public struct DiscoverQuery: Equatable {
  public let type: MediaType?
  public let genreIds: [Int]
  public let countryIds: [Int]
  public let year: String?
  public let sort: ItemsSort?
  public let descending: Bool

  /// The request for one page; `sortValue` is the already encoded sort (see `SortParameter`).
  public func request(sortValue: String?, page: Int?) -> DiscoverItemsRequest {
    DiscoverItemsRequest(type: type, genreIds: genreIds, countryIds: countryIds, year: year, sort: sortValue, page: page)
  }
}

// MARK: - Sort

/// Result order offered by the Search tab.
public enum CatalogSort: String, Codable, CaseIterable, Identifiable, Sendable {
  /// Search: the server's relevance order. Browse: the server's default order.
  case relevance
  case new
  case rating
  case popular
  case views
  case year

  public var id: String { rawValue }

  /// `/v1/items` sort field; `nil` keeps the server default.
  public var itemsSort: (field: ItemsSort, descending: Bool)? {
    switch self {
    case .relevance: return nil
    case .new: return (.created, true)
    case .rating: return (.rating, true)
    case .popular: return (.watchers, true)
    case .views: return (.views, true)
    case .year: return (.year, true)
    }
  }

  /// Client-side order for search results (the search endpoint has no known sort parameter). Stable: equal items
  /// keep their relevance order. `popular` uses views because list items carry no watcher count.
  public func sorted(_ items: [MediaItem]) -> [MediaItem] {
    let key: (MediaItem) -> Double
    switch self {
    case .relevance: return items
    case .new: key = { Double($0.createdAt) }
    case .rating: key = { $0.kinopoiskRating ?? $0.imdbRating ?? 0 }
    case .popular, .views: key = { Double($0.views) }
    case .year: key = { Double($0.year) }
    }
    return items.enumerated()
      .sorted { lhs, rhs in
        let (l, r) = (key(lhs.element), key(rhs.element))
        return l != r ? l > r : lhs.offset < rhs.offset
      }
      .map(\.element)
  }
}

// MARK: - Quality

/// Minimum video quality. `MediaItem.quality` is assumed to be the best available vertical resolution
/// (480 / 720 / 1080 / 2160); nothing in the app confirms it (it is not read anywhere else), so the filter is
/// client-side only and values that do not look like a resolution (`< 360`, e.g. 0 or a quality id) pass.
public enum QualityFilter: String, Codable, CaseIterable, Identifiable, Sendable {
  case hd
  case fullHD
  case uhd

  public var id: String { rawValue }

  /// `false` for values that cannot be a vertical resolution: such items are not filtered out.
  public static func isKnown(_ value: Int) -> Bool { value >= 360 }

  public var minimumValue: Int {
    switch self {
    case .hd: return 720
    case .fullHD: return 1080
    case .uhd: return 2160
    }
  }
}

// MARK: - Year presets

public enum YearPreset: Hashable, Sendable {
  case thisYear
  case lastYear
  /// First year of a decade, e.g. 1990.
  case decade(Int)

  /// This year, last year, then the decades from the current one down to the 1960s.
  public static var all: [YearPreset] {
    let current = CatalogFilter.maxYear / 10 * 10
    return [.thisYear, .lastYear] + stride(from: current, through: 1960, by: -10).map { .decade($0) }
  }

  public var range: ClosedRange<Int> {
    let year = CatalogFilter.maxYear
    switch self {
    case .thisYear: return year...year
    case .lastYear: return (year - 1)...(year - 1)
    case .decade(let start): return start...min(start + 9, year)
    }
  }
}

// MARK: - Genre groups

/// The same genre exists once per content type in `/v1/genres`; a group shows it once and carries all of its ids.
public struct GenreGroup: Identifiable, Hashable, Codable {
  public let title: String
  public let ids: [Int]
  public var id: String { title }

  public init(title: String, ids: [Int]) {
    self.title = title
    self.ids = ids
  }

  public static func group(_ genres: [DiscoverGenre]) -> [GenreGroup] {
    var order: [String] = []
    var ids: [String: [Int]] = [:]
    for genre in genres {
      let key = genre.title.trimmingCharacters(in: .whitespaces)
      if ids[key] == nil { order.append(key) }
      if !(ids[key] ?? []).contains(genre.id) { ids[key, default: []].append(genre.id) }
    }
    return order.map { GenreGroup(title: $0, ids: ids[$0] ?? []) }
  }
}

public extension CatalogFilter {
  func contains(_ group: GenreGroup) -> Bool {
    !genreIds.isDisjoint(with: group.ids)
  }

  mutating func toggle(_ group: GenreGroup) {
    if contains(group) {
      genreIds.subtract(group.ids)
    } else {
      genreIds.formUnion(group.ids)
    }
  }

  mutating func toggleCountry(_ id: Int) {
    if countryIds.contains(id) { countryIds.remove(id) } else { countryIds.insert(id) }
  }
}

// MARK: - Persistence

/// Last used filter, persisted in `UserDefaults` as JSON.
public struct CatalogFilterStore {

  private let key: String
  private let defaults: UserDefaults

  public init(key: String = "searchFilter.v1", defaults: UserDefaults = .standard) {
    self.key = key
    self.defaults = defaults
  }

  public func load() -> CatalogFilter {
    guard let data = defaults.data(forKey: key),
          let filter = try? JSONDecoder().decode(CatalogFilter.self, from: data) else { return CatalogFilter() }
    return filter
  }

  public func save(_ filter: CatalogFilter) {
    if filter.isDefault {
      defaults.removeObject(forKey: key)
    } else if let data = try? JSONEncoder().encode(filter) {
      defaults.set(data, forKey: key)
    }
  }

  public func clear() {
    defaults.removeObject(forKey: key)
  }
}

// MARK: - Debug launch arguments

public extension CatalogFilter {

  /// Pre-selects criteria from launch arguments (`-searchType serial -searchYear 2010-2019 ...`), so a UI session
  /// that cannot type can still reach every filter state. Genres and countries accept ids (`12,15`) or a title
  /// (`Комедия`), titles are resolved against the given lists. Unknown values are ignored.
  mutating func applyLaunchArguments(_ args: [String: String], genres: [GenreGroup], countries: [Country]) {
    if let raw = args["searchType"], let value = MediaType(rawValue: raw) { type = value }
    if let raw = args["searchSort"], let value = CatalogSort(rawValue: raw) { sort = value }
    if let raw = args["searchQuality"], let value = QualityFilter(rawValue: raw) { quality = value }
    if let raw = args["searchMinKP"], let value = Double(raw) { kinopoiskFrom = value }
    if let raw = args["searchMinIMDb"], let value = Double(raw) { imdbFrom = value }
    if let raw = args["searchYear"] {
      let parts = raw.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
      if parts.count == 1 {
        yearFrom = parts[0]
        yearTo = parts[0]
      } else if parts.count == 2 {
        yearFrom = min(parts[0], parts[1])
        yearTo = max(parts[0], parts[1])
      }
    }
    if let raw = args["searchGenre"] {
      let ids = Self.ids(raw)
      if !ids.isEmpty {
        genreIds.formUnion(ids)
      } else if let group = genres.first(where: { $0.title.caseInsensitiveCompare(raw) == .orderedSame }) {
        genreIds.formUnion(group.ids)
      }
    }
    if let raw = args["searchCountry"] {
      let ids = Self.ids(raw)
      if !ids.isEmpty {
        countryIds.formUnion(ids)
      } else if let country = countries.first(where: { $0.title.caseInsensitiveCompare(raw) == .orderedSame }) {
        countryIds.insert(country.id)
      }
    }
  }

  private static func ids(_ raw: String) -> [Int] {
    let parts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    let ids = parts.compactMap { Int($0) }
    return ids.count == parts.count ? ids : []
  }
}
