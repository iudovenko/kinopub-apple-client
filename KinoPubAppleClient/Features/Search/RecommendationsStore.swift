//
//  RecommendationsStore.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


/// One personalised shelf; the "why" line is derived from `kind`.
struct RecommendationShelf: Identifiable, Equatable, Codable {
  enum Kind: Equatable, Codable {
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

/// Random id of the current login (not derived from the account). The saved recommendations carry it, so another
/// account, or the same one after a sign-out, never sees them.
enum RecoAccountEpoch {
  private static let key = "recoAccountEpoch"
  static func current() -> String {
    if let existing = UserDefaults.standard.string(forKey: key) { return existing }
    let new = UUID().uuidString
    UserDefaults.standard.set(new, forKey: key)
    return new
  }
  static func renew() { UserDefaults.standard.set(UUID().uuidString, forKey: key) }
  static func forget() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Writes snapshots in order, off the main actor.
private actor RecoCacheWriter {
  func write(_ data: Data, to storage: RecommendationsCacheStorage) { try? storage.write(data) }
  func clear(_ storage: RecommendationsCacheStorage) { storage.remove() }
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
@Observable
final class RecommendationsStore {

  static let shared = RecommendationsStore()

  /// Search order: first "Because you watched", the taste shelf, then the second "Because you watched".
  private(set) var shelves: [RecommendationShelf] = []
  /// Extra titles per kind for the Main switch when the session shelves have too few of that kind.
  private(set) var topUps: [ContentKind: [MediaItem]] = [:]
  private var tasteProfile: TasteProfile?
  /// The top-up needs the taste profile, which a cached start does not have until the recomputation finishes.
  var hasTasteProfile: Bool { tasteProfile != nil }
  private let cacheStorage: RecommendationsCacheStorage = FileRecommendationsCacheStorage()
  private let cacheWriter = RecoCacheWriter()
  /// Set when the disk snapshot was read for the current login; nil before and after a sign-out.
  private var accountKey: String?
  private var watchedIds: Set<Int> = []
  /// First computation in progress and nothing shown yet: show a skeleton row.
  private(set) var showsPlaceholder = false
  /// Where this launch's first shelves came from (UI tests read it in DEBUG builds): the saved snapshot, or a computation.
  private(set) var firstShelvesSource: FirstShelvesSource?
  enum FirstShelvesSource: String { case snapshot, computed }

  private static let historyPageSize = SharedHistory.pageSize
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
    hydrateFromDisk()
    guard !loaded else { return }
    if let retryAfter, Date() < retryAfter { return }
    await run(content: content, force: false)
  }

  /// First authorised call of a launch: show the last saved shelves at once. A snapshot younger than two hours also
  /// skips the recomputation; an older one is shown and recomputed in the background without a skeleton.
  private func hydrateFromDisk() {
    guard accountKey == nil else { return }
    let key = RecoAccountEpoch.current()
    accountKey = key
    guard shelves.isEmpty,
          let snapshot = RecommendationsCache<RecommendationShelf>(storage: cacheStorage).load(accountKey: key),
          !snapshot.shelves.isEmpty else { return }
    shelves = snapshot.shelves
    firstShelvesSource = .snapshot
    if !RecommendationsCachePolicy.needsRecompute(savedAt: snapshot.savedAt) {
      loaded = true
    }
    Logger.app.info("Recommendations: \(snapshot.shelves.count, privacy: .public) shelves from the saved snapshot")
  }

  /// Removes the saved snapshot and forgets the login id (sign-out).
  nonisolated static func wipePersisted() {
    FileRecommendationsCacheStorage().remove()
    RecoAccountEpoch.forget()
    SnapshotCache<[String]>.clearAll()
    Task { await SharedHistory.forget() }
  }

  #if DEBUG
  /// `-clearRecoCache YES`: drops only the file so UI tests start repeatably; the login stays.
  nonisolated static func wipeDiskCache() { FileRecommendationsCacheStorage().remove() }
  #endif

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
    accountKey = nil
    firstShelvesSource = nil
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
    // Heavy and optional: takes turns with the rest and stays quiet while the server struggles.
    let task = Task { await RequestPriority.runInBackground { await self.compute(content: content, generation: generation) } }
    self.task = task
    await task.value
    if generation == self.generation { self.task = nil }
  }

  private func compute(content: VideoContentService, generation: Int) async {
    // Nothing shown yet: the skeleton row from the start (the history request is slow too); `publish` and `fail`
    // take it away, so it never stays.
    if shelves.isEmpty, generation == self.generation { showsPlaceholder = true }
    let pageSize = Self.historyPageSize
    guard let firstPage = await retry("history", attempts: 3, { try await SharedHistory.fetch(content: content) }) else {
      fail(generation: generation)
      return
    }
    // History rows are per episode: one binge can fill a whole page, a second page widens the picture.
    var history = firstPage
    if firstPage.count >= pageSize, let more = try? await SharedHistory.fetchSecondPage(content: content, firstPage: firstPage) {
      history += more
    }
    let signals = WatchSignal.collapse(history)
    guard !signals.isEmpty else {
      publish([], generation: generation)
      return
    }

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
    if firstShelvesSource == nil, !shelves.isEmpty { firstShelvesSource = .computed }
    persist(shelves)
  }

  /// Saves the result for the next launch (an empty result removes the snapshot).
  private func persist(_ shelves: [RecommendationShelf]) {
    guard let key = accountKey else { return }
    let storage = cacheStorage
    if shelves.isEmpty {
      Task { await cacheWriter.clear(storage) }
    } else if let data = RecommendationsCache<RecommendationShelf>.encode(shelves, accountKey: key) {
      Task { await cacheWriter.write(data, to: storage) }
    }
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
func retry<T>(_ label: String, attempts: Int, _ fetch: () async throws -> T) async -> T? {
  for attempt in 1...attempts {
    do {
      return try await fetch()
    } catch {
      Logger.app.error("Recommendations \(label, privacy: .public) attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
      if Task.isCancelled || attempt == attempts { return nil }
      try? await Task.sleep(for: .milliseconds(1500))
    }
  }
  return nil
}
