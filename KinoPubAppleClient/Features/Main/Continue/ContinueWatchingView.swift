//
//  ContinueWatchingView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

/// A history entry plus what to offer the user: resume it or jump to the next episode.
struct ContinueItem: Identifiable, Hashable, Codable {
  let entry: HistoryEntry
  /// Season / episode for series; nil for movies.
  var episode: EpisodeKey?
  var isNext: Bool = false
  /// 0...1 for movies / the current episode, when known.
  var progress: Double?

  var id: Int { entry.item.id }

  /// "S2 · E5" / "С2 · Э5".
  var episodeLabel: String? { episode.map { EpisodeLabel.short(season: $0.season, episode: $0.episode) } }
  /// "Season 2, episode 5" for VoiceOver.
  var episodeAccessibilityLabel: String? { episode.map { EpisodeLabel.full(season: $0.season, episode: $0.episode) } }
}

extension Notification.Name {
  /// Posted when the hidden titles on Home were reset, so «Продолжить» and «Новые серии» reload.
  static let continueHiddenChanged = Notification.Name("continueHiddenChanged")
}

/// Title details of the first «Продолжить» cards, loaded in the background so a tap starts the player at once
/// instead of waiting for `/items/{id}` (slow on a flaky backend). In memory only; short-lived.
@MainActor
final class ContinueDetailsCache {
  static let shared = ContinueDetailsCache()
  private var entries: [Int: (item: MediaItem, at: Date)] = [:]
  private var inFlight: [Int: Task<MediaItem?, Never>] = [:]
  private static let lifetime: TimeInterval = 15 * 60

  func item(for id: Int) -> MediaItem? {
    guard let entry = entries[id], Date().timeIntervalSince(entry.at) < Self.lifetime else { return nil }
    return entry.item
  }

  func store(_ item: MediaItem) { entries[item.id] = (item, Date()) }

  /// The details of a title: from memory, or from the request already running for it (a tap during the prefetch
  /// waits for that one instead of sending a second), or from a new request. nil when the request failed.
  func details(for id: Int, content: VideoContentService) async -> MediaItem? {
    if let cached = item(for: id) { return cached }
    if let running = inFlight[id] { return await running.value }
    let task = Task<MediaItem?, Never> { try? await content.fetchDetails(for: "\(id)").item }
    inFlight[id] = task
    let loaded = await task.value
    inFlight[id] = nil
    if let loaded { store(loaded) }
    return loaded
  }

  /// The first few cards, one at a time (the backend answers 502/504 under bursts); already cached ones are skipped.
  func prefetch(_ items: [ContinueItem], content: VideoContentService, limit: Int = 4) async {
    for entry in items.prefix(limit) where self.item(for: entry.id) == nil {
      if Task.isCancelled { return }
      _ = await details(for: entry.id, content: content)
    }
  }
}

/// What forces the row to reload: a pull to refresh, or the full screen player closing (positions changed).
struct ContinueReloadKey: Hashable {
  var refresh = 0
  var playerDismissals = 0
}

@MainActor
@Observable
final class ContinueWatchingModel {

  private(set) var items: [ContinueItem] = []
  private var loaded = false
  /// Set after all attempts failed, so re-appearing does not restart the retry loop until a refresh / network restore.
  private var gaveUp = false
  private var loadedToken = ContinueReloadKey()
  /// The card being opened (details are loading): shows a spinner and ignores further taps.
  private(set) var openingId: Int?
  private var prefetchTask: Task<Void, Never>?
  private let hidden: ContinueHiddenStore

  /// The last shelf, shown in the first frame while the (slow) requests run again.
  private let snapshot = SnapshotCache<[ContinueItem]>(name: "continue", maxAge: 3 * 24 * 3600)
  /// When the shown items are from the snapshot (nil once fresh data arrived).
  private(set) var staleSince: Date?

  init(hidden: ContinueHiddenStore = UserDefaultsContinueHiddenStore()) {
    self.hidden = hidden
    if let saved = snapshot.load(accountKey: RecoAccountEpoch.current()) {
      let entries = saved.value.map(\.entry)
      let visible = Set(ContinueHidden.filter(entries, marks: hidden.marks()).visible.map(\.item.id))
      items = saved.value.filter { visible.contains($0.id) }
      staleSince = saved.savedAt
    }
  }

  /// Runs `open` while marking the card busy; a second tap during that time does nothing.
  func opening(_ item: ContinueItem, _ open: (ContinueItem) async -> Void) async {
    guard openingId == nil else { return }
    openingId = item.id
    defer { openingId = nil }
    await open(item)
  }

  /// Hides a card on this device only (the server history is untouched). It returns by itself once the user
  /// really watches more of the title.
  func hide(_ item: ContinueItem) {
    hidden.hide(item.id, ContinueHidden.mark(for: item.entry, now: .now))
    withAnimation(.snappy) { items.removeAll { $0.id == item.id } }
  }

  /// `token` changes on pull-to-refresh / player close; `.task(id:)` re-runs on every appearance, so only a new
  /// token forces.
  func load(content: VideoContentService, actions: UserActionsService, token: ContinueReloadKey = .init(), force: Bool = false) async {
    if loaded, token.playerDismissals != loadedToken.playerDismissals {
      // The player stores its final position without waiting: give the request a moment to land.
      try? await Task.sleep(for: .seconds(1.5))
      if Task.isCancelled { return }
    }
    let force = force || token != loadedToken
    loadedToken = token
    guard force || (!loaded && !gaveUp) else { return }
    gaveUp = false
    // The backend is flaky: retry a few times before giving up quietly (this row is optional).
    var fetched: [HistoryEntry]?
    for attempt in 1...2 {
      do {
        fetched = try await SharedHistory.fetch(content: content, fresh: force)
        break
      } catch {
        Logger.app.error("History attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
        if Task.isCancelled { return }
        try? await Task.sleep(nanoseconds: 3_000_000_000)
      }
    }
    guard let history = fetched else {
      gaveUp = true
      return
    }
    Logger.app.info("History loaded: \(history.count, privacy: .public) entries")
    loaded = true
    staleSince = nil

    // Newest entry per title only.
    var seen = Set<Int>()
    let newest = history.filter { seen.insert($0.item.id).inserted }
    let (visible, revived) = ContinueHidden.filter(newest, marks: hidden.marks())
    hidden.unhide(revived)
    let unique = visible.prefix(12)
    items = unique.map { ContinueItem(entry: $0, episode: Self.episode(for: $0), progress: Self.progress(for: $0)) }
    // Start loading the details of the first cards now, next to the slower per-show checks below, so a tap on a
    // card finds them ready.
    let firstCards = Array(items)
    prefetchTask?.cancel()
    prefetchTask = Task { await ContinueDetailsCache.shared.prefetch(firstCards, content: content) }

    // Series: if the last episode is finished, offer the next one. Only episodes that may be finished need the
    // (slow) watch mark request; the history row already says where the others stand. Three at a time.
    let checks = unique.filter { $0.isSeries && ContinueWatchMarkPolicy.needsCheck($0) }
    await RequestPriority.runInBackground { await withTaskGroup(of: (Int, WatchData?).self) { group in
      var pending = checks[...]
      func startNext() {
        guard let entry = pending.popFirst() else { return }
        group.addTask { (entry.item.id, try? await actions.fetchWatchMark(id: entry.item.id, video: nil, season: nil)) }
      }
      for _ in 0..<3 { startNext() }
      for await (id, watch) in group {
        if let watch, let entry = checks.first(where: { $0.item.id == id }),
           let resolved = Self.resolve(entry: entry, watch: watch),
           let index = items.firstIndex(where: { $0.id == id }) {
          items[index] = resolved
        }
        startNext()
      }
    } }
    if Task.isCancelled { return }
    await RequestPriority.runInBackground { await mergeMovies(history: history, shown: Set(unique.map(\.item.id)), actions: actions) }
    if !Task.isCancelled {
      snapshot.save(items, accountKey: RecoAccountEpoch.current())
      NotificationCenter.default.post(name: .watchStatusSourcesChanged, object: nil)
    }
  }

  /// Movies: hide the finished ones among the shown, then add started movies from `/watching/movies` that the
  /// history's newest titles do not cover. Optional extra: any failure leaves the strip as it is.
  private func mergeMovies(history: [HistoryEntry], shown: Set<Int>, actions: UserActionsService) async {
    for item in items where !item.entry.isSeries && ContinueWatchMarkPolicy.needsCheck(item.entry) {
      guard !Task.isCancelled, let watch = try? await actions.fetchWatchMark(id: item.id, video: nil, season: nil) else { continue }
      if ContinueMovies.progress(watch: watch, fallback: item.entry) == .drop {
        items.removeAll { $0.id == item.id }
      }
    }
    guard let started = try? await actions.fetchWatchingMovies() else { return }
    var deeper: [Int: HistoryEntry] = [:]
    for entry in history where deeper[entry.item.id] == nil { deeper[entry.item.id] = entry }
    let candidates = ContinueMovies.candidates(shown: shown, watching: started, limit: Self.extraMoviesLimit)
    for movie in candidates {
      guard !Task.isCancelled, let watch = try? await actions.fetchWatchMark(id: movie.id, video: nil, season: nil) else { continue }
      let fallback = deeper[movie.id]
      guard case .show(let fraction) = ContinueMovies.progress(watch: watch, fallback: fallback) else { continue }
      let time = watch.item.videos?.first?.time
      let entry = fallback ?? ContinueMovies.entry(for: movie, time: time)
      let (visible, revived) = ContinueHidden.filter([entry], marks: hidden.marks())
      hidden.unhide(revived)
      guard !visible.isEmpty else { continue }
      items.append(ContinueItem(entry: entry, episode: nil, progress: fraction))
    }
    if items.count > Self.maxItems { items.removeLast(items.count - Self.maxItems) }
  }

  private static let extraMoviesLimit = 6
  private static let maxItems = 18

  private static func episode(for entry: HistoryEntry) -> EpisodeKey? {
    guard let media = entry.media, let number = media.number else { return nil }
    if let season = media.snumber, season > 0 { return EpisodeKey(season: season, episode: number) }
    return nil
  }

  private static func progress(for entry: HistoryEntry) -> Double? {
    guard let time = entry.time, let duration = entry.media?.duration, duration > 0 else { return nil }
    return min(max(time / duration, 0), 1)
  }

  private static func resolve(entry: HistoryEntry, watch: WatchData) -> ContinueItem? {
    guard let season = entry.media?.snumber, let number = entry.media?.number else { return nil }
    let flat: [(season: Int, episode: WatchData.WatchDataVideoItem)] = (watch.item.seasons ?? [])
      .sorted { $0.number < $1.number }
      .flatMap { s in s.episodes.sorted { $0.number < $1.number }.map { (s.number, $0) } }
    guard let current = flat.firstIndex(where: { $0.season == season && $0.episode.number == number }) else { return nil }

    var result = ContinueItem(entry: entry, episode: EpisodeKey(season: season, episode: number), progress: progress(for: entry))
    if flat[current].episode.status == 1 {
      // Finished: point at the next one, if there is one.
      guard current + 1 < flat.count else { return nil }
      let next = flat[current + 1]
      result.episode = EpisodeKey(season: next.season, episode: next.episode.number)
      result.isNext = true
      result.progress = nil
    }
    return result
  }
}

struct ContinueWatchingView: View {

  var model: ContinueWatchingModel
  @Environment(NavigationState.self) private var navigationState: NavigationState
  @Environment(\.horizontalSizeClass) private var sizeClass
  let content: VideoContentService
  let actions: UserActionsService
  /// Changes when the parent screen is pulled to refresh.
  var reloadToken: Int = 0
  let onOpen: (ContinueItem) async -> Void

  private var reloadKey: ContinueReloadKey {
    ContinueReloadKey(refresh: reloadToken, playerDismissals: navigationState.playerDismissals)
  }

  var body: some View {
    VStack(spacing: 0) {
      // Always-present anchor: `.task` never fires on a view that renders nothing.
      Color.clear.frame(height: 0)
        .task(id: reloadKey) {
          await model.load(content: content, actions: actions, token: reloadKey)
        }
      if !model.items.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          Text("Continue_Title")
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, 16)
            .accessibilityIdentifier("continueWatching.title")
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
              ForEach(model.items) { item in
                card(item)
                  .containerRelativeFrame(.horizontal) { length, _ in
                    // About 1.6 cards on a phone, 3.5 on an iPad, never tiny or huge.
                    min(max(length / (sizeClass == .compact ? 1.6 : 3.5), 240), 380)
                  }
              }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 16)
          }
          .scrollTargetBehavior(.viewAligned)
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .continueHiddenChanged)) { _ in
      Task { await model.load(content: content, actions: actions, token: reloadKey, force: true) }
    }
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      guard model.items.isEmpty else { return }
      Task { await model.load(content: content, actions: actions, token: reloadKey, force: true) }
    }
  }

  private func card(_ item: ContinueItem) -> some View {
    Button { Task { await model.opening(item, onOpen) } } label: {
      VStack(alignment: .leading, spacing: 6) {
        Color(uiColor: .secondarySystemFill)
          .aspectRatio(16.0 / 9.0, contentMode: .fit)
          .overlay {
            CachedImage(url: URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")) { phase in
              if case .success(let image) = phase {
                image.resizable().scaledToFill()
              } else {
                Image(systemName: "play.rectangle").font(.title).foregroundStyle(.secondary)
              }
            }
          }
          .overlay {
            Group {
              if model.openingId == item.id {
                ProgressView()
              } else {
                Image(systemName: "play.fill").font(.title3)
              }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: Circle())
          }
          .overlay(alignment: .bottom) {
            if let progress = item.progress, progress > 0 {
              // Scrim keeps the bar readable over bright thumbnails.
              ZStack(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                  .frame(height: 44)
                ProgressView(value: progress)
                  .tint(Color.KinoPub.accent)
                  .padding(8)
              }
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))

        Text(title(item))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
        Text(subtitle(item))
          .font(.caption)
          .foregroundStyle(item.isNext ? Color.KinoPub.accent : Color.KinoPub.subtitle)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityIdentifier("continueWatching.card")
    .accessibilityLabel(Text(verbatim: "\(title(item)), \(subtitle(item, spoken: true))"))
    .accessibilityValue(item.progress.map { Text($0.formatted(.percent.precision(.fractionLength(0)))) } ?? Text(verbatim: ""))
    .contextMenu {
      Button(role: .destructive) { model.hide(item) } label: { Label("Continue_Hide", systemImage: "eye.slash") }
        .accessibilityIdentifier("continueWatching.hide")
    }
    .accessibilityAction(named: Text("Continue_Hide")) { model.hide(item) }
  }

  private func title(_ item: ContinueItem) -> String {
    (item.entry.item.title ?? "").components(separatedBy: " / ")[0]
  }

  private func subtitle(_ item: ContinueItem, spoken: Bool = false) -> String {
    guard let label = spoken ? item.episodeAccessibilityLabel : item.episodeLabel else { return String(localized: "Continue_Resume") }
    return item.isNext ? String(localized: "Continue_Next") + ": " + label : label
  }
}

/// Finds a playable episode inside freshly loaded details, chained like `MediaItemModel` does so that
/// autoplay of the next episode (also across seasons) keeps working when the player is opened directly.
enum ContinueTarget {
  static func episode(in item: MediaItem, key: EpisodeKey) -> Episode? {
    let all = (item.seasons ?? []).sorted { $0.number < $1.number }.flatMap { season in
      season.episodes.sorted { $0.number < $1.number }.map { episode -> Episode in
        episode.seasonNumber = season.number
        episode.mediaId = item.id
        return episode
      }
    }
    for (index, episode) in all.enumerated() {
      episode.nextEpisode = index + 1 < all.count ? all[index + 1] : nil
    }
    return all.first { $0.seasonNumber == key.season && $0.number == key.episode }
  }
}
