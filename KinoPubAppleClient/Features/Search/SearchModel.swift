//
//  SearchModel.swift
//  KinoPubAppleClient
//

import Foundation
import Observation
import Combine
import KinoPubBackend
import KinoPubLogging
import KinoPubUI
import OSLog

/// State of the Search tab: shelves feed, filtered browse (`/v1/items`) or typed search (`/v1/items/search`).
/// Which filter criteria are sent to the server in each mode is documented on `CatalogFilter`.
@MainActor
@Observable
final class SearchModel {

  enum Mode: Equatable {
    /// Empty query, default filter: the Discover shelves.
    case feed
    /// Empty query, some filter or sort chosen: server-side filtered catalog.
    case browse
    /// Typed query.
    case search
  }

  static let minQueryLength = 2
  /// Client-side criteria can leave pages sparse: keep loading (bounded) until this many items are visible.
  private static let fillTarget = 24
  private static let maxAutoPages = 6

  #if DEBUG
  /// `-searchQuery <text>` launch argument pre-fills the search (UI tests cannot type in the simulator).
  var query = UserDefaults.standard.string(forKey: "searchQuery") ?? "" {
    didSet { if query != oldValue { scheduleUpdate() } }
  }
  #else
  var query = "" {
    didSet { if query != oldValue { scheduleUpdate() } }
  }
  #endif
  var filter: CatalogFilter {
    didSet {
      guard filter != oldValue else { return }
      scheduleUpdate()
      Task { @MainActor [weak self] in self?.filterDidChange() }
    }
  }
  /// Loaded items, before client-side filtering.
  private(set) var results: [MediaItem] = []
  /// What the screen shows: `results` filtered (and, in search mode, sorted) on the client.
  private(set) var visible: [MediaItem] = []
  private(set) var phase: LoadPhase = .loaded
  private(set) var hasMore = false
  private(set) var recents: [String]
  private(set) var genres: [GenreGroup] = []
  private(set) var countries: [Country] = []
  private(set) var collectionSuggestions: [MediaCollection] = []
  private(set) var isPicking = false
  /// A TV's search splits what it finds by kind (docs/specs/tvos-1.3.md §11): two more requests per query (movies,
  /// series) give the counts. The search tab of a TV only (Обзор has no query).
  let groupsKinds: Bool
  /// The kinds of the current query, once its three answers are in; nil while not known (or not grouping).
  private(set) var kindGroups: SearchKindGroups?
  /// «Другое» picked: the titles of the other kinds out of the answer about every kind.
  private(set) var showsOther = false

  private let content: VideoContentService
  private let store = RecentSearches()
  private var launchArguments: [String: String] = [:]
  private var pagination: Pagination?
  private var loadedKey: FetchKey?
  /// Browse fell back to type + sort only after the full query failed; the rest is filtered on the client.
  private var usesSafeQuery = false
  private var task: Task<Void, Never>?
  private var suggestTask: Task<Void, Never>?
  private var generation = 0
  private var isLoadingMore = false
  private var autoLoadedPages = 0
  private var facetsLoaded = false
  private var debounce: Task<Void, Never>?
  /// The query the kind requests were made for, their answers (nil: failed) and the answer about every kind.
  private var kindsQuery: String?
  private var kindTask: Task<Void, Never>?
  private var kindPages: (movies: ItemsPage?, series: ItemsPage?)?
  private var allKindsItems: [MediaItem]?

  /// `searchField: false` for «Обзор», which has no field: a query never reaches it (not even `-searchQuery`).
  init(content: VideoContentService, searchField: Bool = true) {
    self.content = content
    groupsKinds = searchField && PlatformChrome.platformDefault.metrics.searchGroupsKinds
    if !searchField { query = "" }
    recents = RecentSearches().values
    // Discover always opens at «Всё» (the feed): a type or filter lasts for this visit only.
    filter = CatalogFilter()
    #if DEBUG
    applyDebugLaunchArguments()
    #endif
    loadedKey = fetchKey
    if mode != .feed { restart() }   // a remembered filter or a pre-filled query is loaded right away
  }

  // MARK: Derived state

  var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  var isSearching: Bool { trimmedQuery.count >= Self.minQueryLength }

  var mode: Mode {
    if isSearching { return .search }
    return filter.isDefault ? .feed : .browse
  }

  /// Exact number of matches when the server reports it and no client-side criterion narrows it further.
  var serverTotal: Int? {
    guard let total = pagination?.totalItems else { return nil }
    let clientOnly = filter.kinopoiskActive || filter.imdbActive || filter.quality != nil
    switch mode {
    case .feed:
      return nil
    case .browse:
      return clientOnly || usesSafeQuery ? nil : total
    case .search:
      return clientOnly || filter.yearActive || !filter.genreIds.isEmpty || !filter.countryIds.isEmpty ? nil : total
    }
  }

  /// Recent queries matching what is typed.
  var recentSuggestions: [String] {
    let text = trimmedQuery
    guard !text.isEmpty else { return recents }
    return recents.filter { TextMatch.contains($0, text) && !TextMatch.equals($0, text) }
  }

  /// Genres whose title matches what is typed: "Genre: Comedy" suggestions.
  var genreSuggestions: [GenreGroup] {
    let text = trimmedQuery
    guard text.count >= Self.minQueryLength else { return [] }
    return Array(genres.filter { TextMatch.contains($0.title, text) }.prefix(3))
  }

  var countrySuggestions: [Country] {
    let text = trimmedQuery
    guard text.count >= Self.minQueryLength else { return [] }
    return Array(countries.filter { TextMatch.contains($0.title, text) }.prefix(2))
  }

  // MARK: Kinds (a TV's search)

  /// The kind shown alone; nil: «Всё», a section per kind.
  var shownKind: SearchKindGroups.Kind? {
    if showsOther { return .other }
    return filter.type.map { $0 == .serial ? .serial : .movie }
  }

  /// A kind chip: movies or series as their own paged search, «Другое» out of the answer about everything, nil: «Всё».
  func show(kind: SearchKindGroups.Kind?) {
    showsOther = kind == .other
    filter.type = kind?.type
  }

  /// What the grid shows: «Другое» picks its kinds out of the answer about every kind.
  var shownItems: [MediaItem] {
    showsOther ? visible.filter { ($0.skeleton ?? false) || SearchKindGroups.Kind($0) == .other } : visible
  }

  /// Movies and series of a new query, at once with the answer about every kind; cancelled with it.
  private func loadKindsIfNeeded() {
    guard groupsKinds, mode == .search, kindsQuery != trimmedQuery else { return }
    kindTask?.cancel()
    let text = trimmedQuery
    kindsQuery = text
    kindGroups = nil
    kindPages = nil
    allKindsItems = nil
    kindTask = Task { [weak self] in
      guard let self else { return }
      async let movies = kindAnswer(text, type: .movie)
      async let series = kindAnswer(text, type: .serial)
      let pages = await (movies: movies, series: series)
      guard !Task.isCancelled, text == kindsQuery else { return }
      kindPages = pages
      makeKindGroups()
    }
  }

  private func kindAnswer(_ text: String, type: MediaType) async -> ItemsPage? {
    #if DEBUG
    if let fixture = DesignFixtures.search(query: text, type: type) { return fixture }
    #endif
    return try? await content.searchItems(query: text, type: type, page: nil)
  }

  private func makeKindGroups() {
    guard let kindPages, let allKindsItems else { return }
    kindGroups = SearchKindGroups(all: allKindsItems, movies: kindPages.movies, series: kindPages.series)
  }

  // MARK: Filter

  func resetFilter() {
    filter.reset()
  }

  /// The selected type segment; `nil` is «Всё». Derived from the filter, so there is one source of truth.
  var selectedSegment: MediaType? { filter.type }

  /// «Всё»: back to the feed. While searching it only widens the search to every type.
  func selectAll() {
    if isSearching {
      filter.type = nil
    } else {
      resetFilter()
    }
  }

  /// A type segment: that type's catalog, the most popular first unless another order is chosen.
  /// Other criteria are kept.
  func select(type: MediaType) {
    var next = filter
    next.type = type
    if next.sort == .relevance && !isSearching { next.sort = .popular }
    filter = next
  }

  /// "Genre: X" suggestion: switch to browsing that genre.
  func apply(genre: GenreGroup) {
    if !filter.contains(genre) { filter.toggle(genre) }
    query = ""
  }

  func apply(country: Country) {
    filter.countryIds.insert(country.id)
    query = ""
  }

  /// Genres and countries for the filter bar. Retried a few times: the backend is flaky and the bar is useless
  /// without them.
  func loadFacets() async {
    guard !facetsLoaded else { return }
    facetsLoaded = true
    #if DEBUG
    let fixture = DesignFixtures.facets()
    #else
    let fixture: (genres: [GenreGroup], countries: [Country])? = nil
    #endif
    if let fixture {
      genres = fixture.genres.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
      countries = fixture.countries.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    } else {
      await loadFacetsFromServer()
    }
    #if DEBUG
    // Genre / country launch arguments given by title can be resolved only now.
    // Once: a later retry must not bring back a criterion the user has removed since.
    let byTitle = launchArguments["searchGenre"] != nil || launchArguments["searchCountry"] != nil
    if byTitle, !self.genres.isEmpty || !self.countries.isEmpty {
      filter.applyLaunchArguments(launchArguments, genres: self.genres, countries: self.countries)
      normalize()
      launchArguments = [:]
    }
    #endif
  }

  private func loadFacetsFromServer() async {
    async let genres = Self.retry { try await SharedGenres.fetch(using: self.content) }
    async let countries = Self.retry { try await self.content.fetchCountries() }
    let (loadedGenres, loadedCountries) = await (genres, countries)
    self.genres = GenreGroup.group(loadedGenres ?? []).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    self.countries = (loadedCountries ?? []).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    if loadedGenres == nil || loadedCountries == nil { facetsLoaded = false }   // try again on the next appearance
  }

  private static func retry<T>(attempts: Int = 3, _ fetch: () async throws -> T) async -> T? {
    for attempt in 1...attempts {
      do {
        return try await fetch()
      } catch {
        Logger.app.error("Search facets attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
        if Task.isCancelled || attempt == attempts { return nil }
        try? await Task.sleep(for: .milliseconds(1500))
      }
    }
    return nil
  }

  // MARK: Recents

  /// Remember the current query. Called on submit and when a result is opened, not on every keystroke.
  func commitQuery() {
    guard isSearching else { return }
    recents = store.add(trimmedQuery)
  }

  func clearRecents() {
    store.clear()
    recents = []
  }

  func removeRecent(_ value: String) {
    recents = store.remove(value)
  }

  func select(recent: String) {
    query = recent
    update()
    commitQuery()
  }

  // MARK: Random pick

  /// A random well-rated title matching the current filter: from the visible results when there are any,
  /// otherwise from a random page of the filtered catalog sorted by rating.
  /// Throws when the catalog could not be loaded; `nil` means nothing matches the filter.
  /// `type`: the kind to pick from when the filter names none (a TV's «Фильмы» / «Сериалы» feed).
  func randomPick(type: MediaType? = nil) async throws -> MediaItem? {
    isPicking = true
    defer { isPicking = false }
    var pool = mode == .feed ? [] : visible.filter { !($0.skeleton ?? false) }
    if pool.isEmpty {
      var filter = filter
      if filter.type == nil { filter.type = type }
      let query = filter.discoverQuery
      for page in Set([Int.random(in: 1...5), 1]).sorted(by: >) {
        let result = try await content.discoverItems(type: query.type, genreIds: query.genreIds,
                                                     countryIds: query.countryIds, year: query.year,
                                                     sort: .rating, descending: true, page: page)
        pool = filter.apply(to: result.items)
        if !pool.isEmpty { break }
      }
    }
    let good = pool.filter { max($0.kinopoiskRating ?? 0, $0.imdbRating ?? 0) >= 7 }
    return (good.isEmpty ? pool : good).randomElement()
  }

  // MARK: Loading

  /// What the current results were loaded for: a change of it needs a new request, anything else is re-filtered
  /// on the client.
  private struct FetchKey: Equatable {
    let mode: Mode
    let query: String
    let searchType: MediaType?
    let discover: DiscoverQuery?
  }

  private var fetchKey: FetchKey {
    switch mode {
    case .feed: return FetchKey(mode: .feed, query: "", searchType: nil, discover: nil)
    case .search: return FetchKey(mode: .search, query: trimmedQuery, searchType: filter.searchType, discover: nil)
    case .browse: return FetchKey(mode: .browse, query: "", searchType: nil, discover: filter.discoverQuery)
    }
  }

  /// Client-side criteria apply at once (on the next main-actor turn, so reads see the new value).
  private func filterDidChange() {
    if normalize() { return }   // the normalized filter triggers this again
    autoLoadedPages = 0
    if fetchKey == loadedKey {
      refreshVisible()
      fillIfNeeded()
    } else {
      // Chip taps are discrete: reload at once instead of flashing "no results" until the debounce fires.
      restart()
    }
  }

  /// Discover has no catalog of every type: outside a search a filter or sort chosen on «Всё» selects Movies.
  /// Returns `true` when the filter was changed.
  @discardableResult
  private func normalize() -> Bool {
    guard !isSearching else { return false }
    let normalized = filter.normalizedForBrowsing()
    guard normalized != filter else { return false }
    filter = normalized
    return true
  }

  /// Typing and filter changes settle for 0.4 s before the server-side request is updated.
  private func scheduleUpdate() {
    debounce?.cancel()
    debounce = Task { [weak self] in
      try? await Task.sleep(for: .seconds(0.4))
      guard !Task.isCancelled else { return }
      self?.update()
    }
  }

  /// Reloads when the server-side part of the request changed.
  func update() {
    normalize()
    refreshSuggestions()
    // Another query starts at «Всё»: the kinds are counted for it anew.
    if groupsKinds, isSearching, kindsQuery != trimmedQuery, shownKind != nil {
      showsOther = false
      filter.type = nil
    }
    guard fetchKey != loadedKey else { return }
    restart()
  }

  func restart() {
    task?.cancel()
    generation += 1
    pagination = nil
    isLoadingMore = false
    autoLoadedPages = 0
    usesSafeQuery = false
    hasMore = false
    results = []
    loadedKey = fetchKey
    if mode != .search || !isSearching {
      kindTask?.cancel()
      kindsQuery = nil
      kindGroups = nil
      showsOther = false
    }
    loadKindsIfNeeded()
    guard mode != .feed else {
      visible = []
      phase = .loaded
      return
    }
    // Three rows of eight on an iPad, as on the designer's board.
    visible = (0..<24).map { MediaItem.mock(id: -1 - $0, skeleton: true) }
    phase = .loading
    fetch(page: nil)
  }

  func loadMore(after item: MediaItem) {
    guard phase == .loaded, hasMore, !isLoadingMore, let pagination, visible.last?.id == item.id else { return }
    isLoadingMore = true
    fetch(page: pagination.current + 1)
  }

  /// "Search further" on an empty filtered page: lifts the auto-fill limit once more.
  func loadMoreManually() {
    autoLoadedPages = 0
    fillIfNeeded()
  }

  private func fillIfNeeded() {
    guard mode != .feed, phase == .loaded, hasMore, !isLoadingMore, let pagination,
          visible.count < Self.fillTarget, autoLoadedPages < Self.maxAutoPages else { return }
    autoLoadedPages += 1
    isLoadingMore = true
    fetch(page: pagination.current + 1)
  }

  private func refreshVisible() {
    guard phase != .loading else { return }
    let filtered = filter.apply(to: results)
    visible = mode == .search ? filter.sort.sorted(filtered) : filtered
  }

  /// `-simulateEmptyCatalog YES` (debug builds): a filtered catalog comes back empty, to check «nothing matches».
  static var simulatesEmptyCatalog: Bool {
    #if DEBUG
    UserDefaults.standard.bool(forKey: "simulateEmptyCatalog")
    #else
    false
    #endif
  }

  private func fetch(page: Int?) {
    let generation = generation
    guard let key = loadedKey else { return }
    let safe = usesSafeQuery
    task = Task { [weak self] in
      guard let self else { return }
      do {
        let result = try await load(key, safe: safe, page: page)
        guard generation == self.generation else { return }
        // A type + sort list can not be empty: the server answered with nothing, so treat it as a failure (Retry).
        if key.mode == .browse, !Self.simulatesEmptyCatalog,
           EmptyResultPolicy.isSuspicious(itemsEmpty: result.items.isEmpty, page: page,
                                          query: safe ? filter.safeDiscoverQuery : key.discover, searchText: nil) {
          throw URLError(.badServerResponse)
        }
        if groupsKinds, key.mode == .search, key.searchType == nil, page == nil, key.query == kindsQuery {
          allKindsItems = result.items
          makeKindGroups()
        }
        var seen = Set(results.map(\.id))
        let fresh = result.items.filter { seen.insert($0.id).inserted }
        results += fresh
        pagination = result.pagination
        hasMore = !fresh.isEmpty && result.pagination.map { $0.current < $0.total } ?? false
        phase = .loaded
        isLoadingMore = false
        refreshVisible()
        fillIfNeeded()
      } catch {
        guard generation == self.generation, !Task.isCancelled else { return }
        Logger.app.error("Search failed: \(String(reflecting: error), privacy: .public)")
        isLoadingMore = false
        if page == nil, key.mode == .browse, !safe, Self.isRejection(error),
           filter.discoverQuery != filter.safeDiscoverQuery {
          // The server may reject a parameter whose syntax is unverified (year range, genre / country lists):
          // retry with type + sort only, the client-side filter still applies every criterion.
          usesSafeQuery = true
          fetch(page: nil)
        } else if page == nil {
          visible = []
          phase = .failed
        } else {
          // A failed "next page" is not worth an error screen; just stop paginating.
          hasMore = false
        }
      }
    }
  }

  /// The server answered but did not accept the request (as opposed to a flaky connection, which deserves the
  /// error screen with a retry).
  private static func isRejection(_ error: Error) -> Bool {
    if case APIClientError.decodingError = error { return true }
    if case APIClientError.networkError(let inner) = error, !(inner is URLError) { return true }
    return false
  }

  private func load(_ key: FetchKey, safe: Bool, page: Int?) async throws -> ItemsPage {
    switch key.mode {
    case .feed:
      return ItemsPage(items: [], pagination: nil)
    case .search:
      #if DEBUG
      if let fixture = DesignFixtures.search(query: key.query, type: key.searchType) { return fixture }
      #endif
      return try await content.searchItems(query: key.query, type: key.searchType, page: page)
    case .browse:
      #if DEBUG
      // Design check of the loading skeleton: the catalog answers after half a minute.
      if UserDefaults.standard.bool(forKey: "simulateSlowCatalog") { try? await Task.sleep(for: .seconds(30)) }
      // Design check of the «nothing matches» state: filtered catalogs come back empty.
      if Self.simulatesEmptyCatalog, filter.criteriaCount > 0 {
        return ItemsPage(items: [], pagination: nil)
      }
      if let fixture = DesignFixtures.catalog(type: filter.type) { return fixture }
      #endif
      let query = safe ? filter.safeDiscoverQuery : (key.discover ?? filter.discoverQuery)
      return try await content.discoverItems(type: query.type, genreIds: query.genreIds, countryIds: query.countryIds,
                                             year: query.year, sort: query.sort, descending: query.descending,
                                             page: page)
    }
  }

  /// "Collection: X" suggestions; the collections endpoint ignores titles shorter than 3 characters.
  private func refreshSuggestions() {
    suggestTask?.cancel()
    let text = trimmedQuery
    guard text.count >= 3 else {
      collectionSuggestions = []
      return
    }
    suggestTask = Task { [weak self] in
      guard let self else { return }
      let page = try? await content.fetchCollections(title: text, sort: .watchers, descending: true, page: nil)
      guard !Task.isCancelled, text == trimmedQuery else { return }
      collectionSuggestions = Array((page?.items ?? []).prefix(3))
    }
  }

  // MARK: Debug

  #if DEBUG
  /// `-searchType serial -searchGenre Комедия -searchYear 2010-2019 -searchCountry 1 -searchSort rating
  /// -searchMinKP 7 -searchMinIMDb 7 -searchQuality uhd`: pre-selects filters (the UI driver cannot type).
  /// The filter set this way is not persisted.
  private func applyDebugLaunchArguments() {
    let domain = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    let keys = ["searchType", "searchGenre", "searchYear", "searchCountry", "searchSort", "searchMinKP",
                "searchMinIMDb", "searchQuality"]
    var args: [String: String] = [:]
    for key in keys {
      if let value = domain[key] { args[key] = "\(value)" }
    }
    guard !args.isEmpty else { return }
    launchArguments = args
    var filter = CatalogFilter()
    filter.applyLaunchArguments(args, genres: [], countries: [])
    self.filter = isSearching ? filter : filter.normalizedForBrowsing()
  }
  #endif
}
