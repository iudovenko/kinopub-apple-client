//
//  DiscoverShelves.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

// MARK: - Fresh / popular

/// Horizontal poster shelf for `/v1/items/fresh|popular`. Renders nothing while empty or unavailable.
struct ItemsShelfView: View {

  @StateObject private var loader = ShelfLoader<[MediaItem]>()
  let title: LocalizedStringKey
  let shortcut: MediaShortcut
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: reloadToken) { await load() }
      if let items = loader.value, !items.isEmpty {
        PosterShelf(title: title, items: items) { AppRoute.details($0) }
      }
    }
  }

  private func load() async {
    await loader.load(label: "\(shortcut.rawValue)", token: reloadToken) {
      var page = try await content.fetchShelf(shortcut: shortcut, type: nil)
      if page.items.isEmpty {
        // Not sure the API accepts a missing type: fall back to movies.
        page = try await content.fetchShelf(shortcut: shortcut, type: .movie)
      }
      return Array(page.items.prefix(20))
    }
  }
}

/// Titled horizontal row of posters. `route` makes it usable in any navigation stack (Search and Main register
/// different route types). `isPlaceholder` shows skeleton posters that cannot be tapped.
struct PosterShelf<Route: Hashable>: View {
  @Environment(\.horizontalSizeClass) private var sizeClass
  let title: LocalizedStringKey?
  var subtitle: Text?
  let items: [MediaItem]
  var isPlaceholder = false
  let route: (MediaItem) -> Route

  init(title: LocalizedStringKey?, subtitle: Text? = nil, items: [MediaItem], isPlaceholder: Bool = false,
       route: @escaping (MediaItem) -> Route) {
    self.title = title
    self.subtitle = subtitle
    self.items = items
    self.isPlaceholder = isPlaceholder
    self.route = route
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let title { ShelfHeader(title: title, subtitle: subtitle) }
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 14) {
          ForEach(items) { item in
            if isPlaceholder {
              poster(item)
            } else {
              NavigationLink(value: route(item)) { poster(item) }
                .buttonStyle(.plain)
            }
          }
        }
        .padding(.horizontal, 16)
      }
      .scrollClipDisabled()
      .scrollDisabled(isPlaceholder)
      .accessibilityHidden(isPlaceholder)
    }
    .padding(.bottom, 12)
  }

  private func poster(_ item: MediaItem) -> some View {
    ContentItemView(mediaItem: item)
      .containerRelativeFrame(.horizontal) { length, _ in
        min(max(length / (sizeClass == .compact ? 2.8 : 6.5), 120), 200)
      }
  }
}

// MARK: - Recommendations

/// One personalised shelf; the "why" line is derived from `kind`.
struct RecommendationShelf: Identifiable, Equatable {
  enum Kind: Equatable {
    /// `/v1/items/similar` of a watched title ("Because you watched X").
    case similar(sourceTitle: String)
    /// On-device genre taste profile turned into a `/v1/items` query.
    case taste(genres: [String])
  }

  let id: String
  let kind: Kind
  let items: [MediaItem]

  var why: Text {
    switch kind {
    case .similar(let title):
      return Text("Reco_Because \(title)")
    case .taste(let genres):
      return Text("Reco_Taste_Why \(ListFormatter.localizedString(byJoining: genres))")
    }
  }
}

/// Where the shelves are shown: the Search browse feed shows all of them, Main a single "You might like" row.
enum RecommendationPlacement {
  case search
  case main
}

/// Personalised shelves, computed once per app session for both tabs (tab switches and leaving the Search feed
/// for results do not refetch); pull-to-refresh recomputes them. The pipeline (history -> similar titles + details
/// of the most watched titles -> taste profile -> discover query) tolerates every failure: a part that failed
/// just yields no shelf, the screen never shows an error for it. The decisions live in `Recommendations`
/// (KinoPubBackend, unit tested); this class only fetches.
@MainActor
final class RecommendationsStore: ObservableObject {

  static let shared = RecommendationsStore()

  /// Search order: first "Because you watched", the taste shelf, then the second "Because you watched".
  @Published private(set) var shelves: [RecommendationShelf] = []
  /// Extra titles per kind for the Main switch when the session shelves have too few of that kind.
  @Published private(set) var topUps: [ContentKind: [MediaItem]] = [:]
  private var tasteProfile: TasteProfile?
  private var watchedIds: Set<Int> = []
  /// First computation in progress for a user with history: show a skeleton row.
  @Published private(set) var showsPlaceholder = false

  private static let historyPageSize = 40
  private static let similarShelves = 2
  private static let seedCount = 4
  private static let profileSourceCount = 8
  private static let tasteTarget = 12

  /// After a failed run (no history, or nothing shown because requests failed) the next appearance retries, but not
  /// before this delay: a flaky backend must not be hammered on every tab switch.
  private static let retryCooldown: TimeInterval = 60
  /// Parallel `/v1/items/{id}` calls: the backend answers 502/504 under bursts.
  private static let detailsConcurrency = 3

  /// A result (possibly "nothing to recommend") is cached for the session.
  private var loaded = false
  private var retryAfter: Date?
  private var task: Task<Void, Never>?
  private var generation = 0

  /// The taste shelf for Main, or the first "Because you watched" one.
  var mainShelf: RecommendationShelf? {
    shelves.first { if case .taste = $0.kind { return true } else { return false } } ?? shelves.first
  }

  func load(content: VideoContentService) async {
    guard !loaded else { return }
    if let retryAfter, Date() < retryAfter { return }
    await run(content: content, force: false)
  }

  /// Pull-to-refresh. The current shelves stay until the new ones are ready.
  func refresh(content: VideoContentService) async {
    await run(content: content, force: true)
  }

  /// Network came back after a failed run. Several shelves (Main, Search) call this at once: it joins the running
  /// computation instead of restarting it, and respects the retry cooldown.
  func retryIfFailed(content: VideoContentService) {
    guard !loaded, retryAfter != nil else { return }
    Task { await load(content: content) }
  }

  /// Signed out: forget the previous user's shelves.
  func reset() {
    generation += 1
    task?.cancel()
    task = nil
    shelves = []
    topUps = [:]
    tasteProfile = nil
    watchedIds = []
    showsPlaceholder = false
    loaded = false
    retryAfter = nil
  }

  /// Everything the session shelves hold, narrowed to `kind` (plus the top-up when it was needed).
  func items(kind: ContentKind) -> [MediaItem] {
    let base = MainShelfFilter.items(from: shelves.map(\.items), kind: kind)
    guard MainShelfFilter.needsTopUp(base, kind: kind) else { return base }
    return MainShelfFilter.items(from: [base, topUps[kind] ?? []], kind: kind)
  }

  /// One taste query chain forced to movies / series, for a switch position the shelves cannot fill. Cached.
  func topUp(kind: ContentKind, content: VideoContentService) async {
    guard topUps[kind] == nil, let profile = tasteProfile, profile.isUsable,
          let type = MediaType.forcedType(for: kind) else { return }
    var pool: [MediaItem] = []
    var ranked: [MediaItem] = []
    var failed = false
    for query in profile.queries(currentYear: CatalogFilter.maxYear) {
      let page = await retry("top-up \(kind.rawValue)", attempts: 2, {
        try await content.discoverItems(type: type, genreIds: query.genreIds, countryIds: [], year: query.year,
                                        sort: .rating, descending: true, page: nil)
      })
      if page == nil { failed = true }
      pool += page?.items ?? []
      ranked = Recommendations.rankByTaste(pool, profile: profile, excluding: watchedIds)
      if ranked.count >= Self.tasteTarget || Task.isCancelled { break }
    }
    // A failed run is not cached, so the next appearance tries again.
    if !failed || !ranked.isEmpty { topUps[kind] = ranked }
  }

  private func run(content: VideoContentService, force: Bool) async {
    if force {
      task?.cancel()
      task = nil
    }
    if let task {
      await task.value
      return
    }
    generation += 1
    let generation = generation
    let task = Task { await self.compute(content: content, generation: generation) }
    self.task = task
    await task.value
    if generation == self.generation { self.task = nil }
  }

  private func compute(content: VideoContentService, generation: Int) async {
    let pageSize = Self.historyPageSize
    guard let firstPage = await retry("history", attempts: 3, { try await content.fetchHistory(page: 1, perPage: pageSize) }) else {
      fail(generation: generation)
      return
    }
    // History rows are per episode: one binge can fill a whole page, a second page widens the picture.
    var history = firstPage
    if firstPage.count >= pageSize, let more = try? await content.fetchHistory(page: 2, perPage: pageSize) {
      history += more
    }
    let signals = WatchSignal.collapse(history)
    guard !signals.isEmpty else {
      publish([], generation: generation)
      return
    }
    if shelves.isEmpty, generation == self.generation { showsPlaceholder = true }

    let now = Date()
    let watched = Set(signals.map(\.id))
    let seeds = Recommendations.seeds(from: signals, limit: Self.seedCount)
    let sources = Recommendations.profileSources(from: signals, now: now, limit: Self.profileSourceCount)
    async let similarLists = similar(to: seeds.map(\.id), content: content)
    async let featureMap = features(of: sources.map(\.id), content: content)
    let lists = await similarLists
    let (features, featuresFailed) = await featureMap
    let profile = TasteProfile.build(signals: signals, features: features, now: now)
    tasteProfile = profile
    watchedIds = watched
    let (tasteItems, tasteFailed) = profile.isUsable
      ? await taste(profile, excluding: watched, content: content)
      : ([], false)
    guard generation == self.generation, !Task.isCancelled else { return }

    Logger.app.info("Recommendations: \(signals.count, privacy: .public) titles, \(seeds.count, privacy: .public) seeds, profile of \(profile.sampleSize, privacy: .public) (genres \(profile.topGenres(3), privacy: .public), type \(profile.dominantType?.rawValue ?? "-", privacy: .public), from \(profile.yearFloor ?? 0, privacy: .public)), taste \(tasteItems.count, privacy: .public)")

    // Shelves claim items in order, so a title appears once on the screen and never one already watched.
    var claimed = watched
    var similarShelves: [RecommendationShelf] = []
    for (seed, list) in zip(seeds, lists) where similarShelves.count < Self.similarShelves {
      if let items = Recommendations.claim(list ?? [], claimed: &claimed) {
        similarShelves.append(RecommendationShelf(id: "similar-\(seed.id)", kind: .similar(sourceTitle: seed.shortTitle),
                                                  items: items))
      }
    }
    var result = Array(similarShelves.prefix(1))
    if let items = Recommendations.claim(tasteItems, claimed: &claimed) {
      result.append(RecommendationShelf(id: "taste", kind: .taste(genres: profile.topGenreTitles(2)), items: items))
    }
    result += similarShelves.dropFirst()

    let hadFailures = lists.contains { $0 == nil } || featuresFailed || tasteFailed
    if result.isEmpty && hadFailures {
      // "The backend was down" is not "nothing to recommend": keep what is shown and try again later.
      fail(generation: generation)
    } else {
      publish(result, generation: generation)
    }
  }

  private func publish(_ shelves: [RecommendationShelf], generation: Int) {
    guard generation == self.generation else { return }
    self.shelves = shelves
    showsPlaceholder = false
    loaded = true
    retryAfter = nil
  }

  private func fail(generation: Int) {
    guard generation == self.generation else { return }
    showsPlaceholder = false
    if shelves.isEmpty { loaded = false }
    retryAfter = Date().addingTimeInterval(Self.retryCooldown)
  }

  /// `/v1/items/similar` per source, in source order; nil marks a source whose request failed.
  private func similar(to ids: [Int], content: VideoContentService) async -> [[MediaItem]?] {
    await withTaskGroup(of: (Int, [MediaItem]?).self) { group in
      for (index, id) in ids.enumerated() {
        group.addTask { (index, await retry("similar \(id)", attempts: 2, { try await content.fetchSimilar(to: id) })) }
      }
      var lists = [[MediaItem]?](repeating: nil, count: ids.count)
      for await (index, items) in group { lists[index] = items }
      return lists
    }
  }

  /// Genres / countries of the given titles from their details (the history rows do not carry them), a few calls
  /// at a time. `failed` is set when any of them could not be loaded.
  private func features(of ids: [Int], content: VideoContentService) async -> (features: [Int: TitleFeatures], failed: Bool) {
    await withTaskGroup(of: TitleFeatures?.self) { group in
      var pending = ids[...]
      func startNext() {
        guard let id = pending.popFirst() else { return }
        group.addTask {
          await retry("details \(id)", attempts: 2, { try await content.fetchDetails(for: "\(id)").item })
            .map(TitleFeatures.init)
        }
      }
      for _ in 0..<Self.detailsConcurrency { startNext() }
      var result: [Int: TitleFeatures] = [:]
      var failed = false
      for await feature in group {
        if let feature { result[feature.id] = feature } else { failed = true }
        startNext()
      }
      return (result, failed)
    }
  }

  /// Best rated titles of the favourite genres, ranked by affinity. Queries relax until the shelf is full.
  private func taste(_ profile: TasteProfile, excluding watched: Set<Int>,
                     content: VideoContentService) async -> (items: [MediaItem], failed: Bool) {
    var pool: [MediaItem] = []
    var ranked: [MediaItem] = []
    var failed = false
    for query in profile.queries(currentYear: CatalogFilter.maxYear) {
      let page = await retry("taste", attempts: 2, {
        try await content.discoverItems(type: query.type, genreIds: query.genreIds, countryIds: [], year: query.year,
                                        sort: .rating, descending: true, page: nil)
      })
      if page == nil { failed = true }
      // The year range syntax is unverified: re-apply it in case the server ignored it.
      let floor = query.year == nil ? nil : profile.yearFloor
      pool += (page?.items ?? []).filter { item in floor.map { item.year >= $0 } ?? true }
      ranked = Recommendations.rankByTaste(pool, profile: profile, excluding: watched)
      if ranked.count >= Self.tasteTarget || Task.isCancelled { break }
    }
    return (ranked, failed)
  }
}

/// Retries a flaky call a few times, then gives up with nil (logged).
private func retry<T>(_ label: String, attempts: Int, _ fetch: () async throws -> T) async -> T? {
  for attempt in 1...attempts {
    do {
      return try await fetch()
    } catch {
      Logger.app.error("Recommendations \(label, privacy: .public) attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
      if Task.isCancelled || attempt == attempts { return nil }
      try? await Task.sleep(nanoseconds: 1_500_000_000)
    }
  }
  return nil
}

/// The personalised shelves of `RecommendationsStore`. Hidden while there is nothing to show; a skeleton row
/// stands in during the first computation.
struct RecommendationShelvesView<Route: Hashable>: View {

  @ObservedObject private var store = RecommendationsStore.shared
  @EnvironmentObject private var authState: AuthState
  let placement: RecommendationPlacement
  let content: VideoContentService
  let route: (MediaItem) -> Route

  /// The tabs exist before sign-in: start only once authorised, forget everything on sign-out.
  private var isAuthorized: Bool { authState.userState == .authorized }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Color.clear.frame(height: 0)
        .task(id: isAuthorized) {
          if isAuthorized {
            await store.load(content: content)
          } else {
            store.reset()
          }
        }
      if store.showsPlaceholder {
        PosterShelf(title: placement == .main ? "Reco_Main_Title" : "Reco_Taste_Title",
                    items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true, route: route)
          .transition(.opacity)
      }
      ForEach(shelves) { shelf in
        PosterShelf(title: title(for: shelf), subtitle: shelf.why, items: shelf.items, route: route)
          .transition(.opacity)
      }
    }
    .animation(.default, value: store.shelves)
    .animation(.default, value: store.showsPlaceholder)
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      if isAuthorized { store.retryIfFailed(content: content) }
    }
  }

  private var shelves: [RecommendationShelf] {
    switch placement {
    case .search: return store.shelves
    case .main: return store.mainShelf.map { [$0] } ?? []
    }
  }

  private func title(for shelf: RecommendationShelf) -> LocalizedStringKey {
    if placement == .main { return "Reco_Main_Title" }
    switch shelf.kind {
    case .similar: return "Reco_Similar_Title"
    case .taste: return "Reco_Taste_Title"
    }
  }
}

// MARK: - Collections

struct CollectionsShelfView: View {
  @Environment(\.horizontalSizeClass) private var sizeClass

  @StateObject private var loader = ShelfLoader<[MediaCollection]>()
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: reloadToken) {
          await loader.load(label: "collections", token: reloadToken) {
            try await content.fetchCollections(title: nil, sort: .watchers, descending: true, page: nil).items
          }
        }
      if let collections = loader.value, !collections.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          NavigationLink(value: AppRoute.collections) {
            HStack(spacing: 6) {
              Text("Shelf_Collections").font(.title3.weight(.semibold))
              Spacer()
              Text("Collections_All").font(.subheadline)
              Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, 16)
          }
          .buttonStyle(.plain)
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
              ForEach(collections) { collection in
                NavigationLink(value: AppRoute.collection(collection)) {
                  CollectionCard(collection: collection)
                    .containerRelativeFrame(.horizontal) { length, _ in
                      min(max(length / (sizeClass == .compact ? 1.6 : 3.5), 220), 340)
                    }
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.horizontal, 16)
          }
          .scrollClipDisabled()
        }
        .padding(.bottom, 12)
      }
    }
  }
}

// MARK: - Genres

struct GenresShelfView: View {

  @StateObject private var loader = ShelfLoader<[GenreGroup]>()
  let content: VideoContentService

  @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 48

  private var rows: [GridItem] { [GridItem(.fixed(rowHeight), spacing: 10), GridItem(.fixed(rowHeight), spacing: 10)] }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task {
          await loader.load(label: "genres") { GenreGroup.group(try await SharedGenres.fetch(using: content)) }
        }
      if let groups = loader.value, !groups.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Shelf_Genres")
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: rows, spacing: 10) {
              ForEach(groups) { group in
                NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
                  Text(group.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.KinoPub.text)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 110, maxHeight: .infinity)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.horizontal, 16)
          }
          .frame(height: rowHeight * 2 + 10)
        }
        .padding(.bottom, 12)
      }
    }
  }
}
