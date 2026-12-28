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
  /// Kinopoisk / IMDb from the title's details (the history row may not carry them); kept in the snapshot.
  var ratings: TitleRatings?

  var id: Int { entry.item.id }

  /// The scores to show: from the details, else from the history row; nothing if neither has them.
  var displayRatings: TitleRatings {
    ratings ?? TitleRatings(kinopoisk: entry.item.kinopoiskRating, imdb: entry.item.imdbRating)
  }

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

  private(set) var items: [ContinueItem] = [] { didSet { TopShelfPublisher.publish(items) } }
  private var loaded = false
  /// Set after all attempts failed, so re-appearing does not restart the retry loop until a refresh / network restore.
  private var gaveUp = false
  private var loadedToken = ContinueReloadKey()
  /// Every started title, newest first, one per title (Home shows the first ones; «Все» lists them all).
  private(set) var allEntries: [ContinueItem] = []
  /// «Все»: the checked cards first, then the older titles as the history has them.
  var allTitles: [ContinueItem] {
    let shown = Set(items.map(\.id))
    return items + allEntries.filter { !shown.contains($0.id) }
  }

  /// The card being opened (details are loading): shows a spinner and ignores further taps.
  private(set) var openingId: Int?
  private var prefetchTask: Task<Void, Never>?
  private let hidden: ContinueHiddenStore

  /// The last shelf, shown in the first frame while the (slow) requests run again.
  private let snapshot = SnapshotCache<[ContinueItem]>(name: "continue", maxAge: 3 * 24 * 3600)
  /// When the shown items are from the snapshot (nil once fresh data arrived).
  private(set) var staleSince: Date?
  /// The latest pull-to-refresh token whose load has finished (or was cancelled).
  private(set) var finishedRefresh = 0
  /// The last load could not reach the server (the shelf shows what it had).
  var lastLoadFailed: Bool { gaveUp }
  /// Nothing to show yet and the first load has not finished: the shelf shows its skeleton. In the model, not in the
  /// view, so a lazy stack that drops the view does not bring the skeleton back.
  var isFirstLoadPending: Bool { items.isEmpty && !loaded && !gaveUp }

  init(hidden: ContinueHiddenStore = UserDefaultsContinueHiddenStore()) {
    self.hidden = hidden
    if let saved = snapshot.load(accountKey: RecoAccountEpoch.current()) {
      let entries = saved.value.map(\.entry)
      let visible = Set(ContinueHidden.filter(entries, marks: hidden.marks()).visible.map(\.item.id))
      items = saved.value.filter { visible.contains($0.id) }
      staleSince = saved.savedAt
    }
  }

  /// Copies the scores of titles whose details are loaded (the first cards are prefetched) onto the cards; no
  /// extra requests.
  private func applyRatings() {
    func apply(_ list: inout [ContinueItem]) {
      for index in list.indices where list[index].ratings == nil {
        if let item = ContinueDetailsCache.shared.item(for: list[index].id) {
          let ratings = TitleRatings(item)
          if !ratings.isEmpty { list[index].ratings = ratings }
        }
      }
    }
    apply(&items)
    apply(&allEntries)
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
    withAnimation(.snappy) {
      items.removeAll { $0.id == item.id }
      allEntries.removeAll { $0.id == item.id }
    }
  }

  /// `token` changes on pull-to-refresh / player close; `.task(id:)` re-runs on every appearance, so only a new
  /// token forces.
  func load(content: VideoContentService, actions: UserActionsService, token: ContinueReloadKey = .init(), force: Bool = false) async {
    if loaded, token.playerDismissals != loadedToken.playerDismissals {
      // The player stores its final position without waiting: give the request a moment to land.
      try? await Task.sleep(for: .seconds(1.5))
      if Task.isCancelled { return }
    }
    // The Top Shelf's bookmark row rides along (a TV only, throttled; pull to refresh asks again).
    TopShelfPublisher.refreshBookmarks(content: content, force: token.refresh != loadedToken.refresh)
    let force = force || token != loadedToken
    loadedToken = token
    guard force || (!loaded && !gaveUp) else { return }
    // Pull to refresh waits for this, so its spinner stays until the shelf is fresh (or the attempt gave up).
    defer { finishedRefresh = max(finishedRefresh, token.refresh) }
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
        // No pause after the last attempt: pull to refresh is waiting to say it failed.
        if attempt < 2 { try? await Task.sleep(for: .seconds(3)) }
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
    // Movies closed in their credits are watched (`WatchedThreshold`) and stay off the shelf.
    let newest = history.filter { seen.insert($0.item.id).inserted }.filter { !ContinueMovies.isFinishedInHistory($0) }
    let (visible, revived) = ContinueHidden.filter(newest, marks: hidden.marks())
    hidden.unhide(revived)
    let unique = visible.prefix(12)
    // «Все»: every started title, one row each (the first twelve also get the next-episode check below).
    allEntries = visible.map { ContinueItem(entry: $0, episode: Self.episode(for: $0), progress: Self.progress(for: $0)) }
    items = unique.map { ContinueItem(entry: $0, episode: Self.episode(for: $0), progress: Self.progress(for: $0)) }
    // Start loading the details of the first cards now, next to the slower per-show checks below, so a tap on a
    // card finds them ready.
    let firstCards = Array(items)
    prefetchTask?.cancel()
    prefetchTask = Task { [weak self] in
      await ContinueDetailsCache.shared.prefetch(firstCards, content: content)
      self?.applyRatings()
    }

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
    if Task.isCancelled { return }
    await RequestPriority.runInBackground { await mergeSecondPage(firstPage: history, content: content, actions: actions) }
    if !Task.isCancelled {
      applyRatings()
      snapshot.save(items, accountKey: RecoAccountEpoch.current())
      NotificationCenter.default.post(name: .watchStatusSourcesChanged, object: nil)
    }
  }

  /// One binge fills the first history page: the second one adds the titles watched before it, to the shelf (up to
  /// twelve, finished ones left out) and to «Все». Optional: any failure leaves things as they are.
  private func mergeSecondPage(firstPage: [HistoryEntry], content: VideoContentService, actions: UserActionsService) async {
    guard let more = try? await SharedHistory.fetchSecondPage(content: content, firstPage: firstPage), !more.isEmpty,
          !Task.isCancelled else { return }
    var seen = Set(firstPage.map(\.item.id))
    let newest = more.filter { seen.insert($0.item.id).inserted }.filter { !ContinueMovies.isFinishedInHistory($0) }
    let (visible, _) = ContinueHidden.filter(newest, marks: hidden.marks())
    guard !visible.isEmpty else { return }
    let extra = visible.map { ContinueItem(entry: $0, episode: Self.episode(for: $0), progress: Self.progress(for: $0)) }
    allEntries += extra.filter { item in !allEntries.contains { $0.id == item.id } }
    for entry in visible where items.count < 12 {
      guard !Task.isCancelled else { return }
      guard !items.contains(where: { $0.id == entry.item.id }) else { continue }
      var item: ContinueItem? = ContinueItem(entry: entry, episode: Self.episode(for: entry), progress: Self.progress(for: entry))
      if ContinueWatchMarkPolicy.needsCheck(entry) {
        // Possibly finished: series move to the next episode or drop out, finished movies drop out.
        guard let watch = try? await actions.fetchWatchMark(id: entry.item.id, video: nil, season: nil) else { continue }
        if entry.isSeries {
          item = Self.resolve(entry: entry, watch: watch)
        } else if ContinueMovies.progress(watch: watch, fallback: entry) == .drop {
          item = nil
        }
      }
      if let item { items.append(item) }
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
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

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
      // It also measures the width: it takes what the parent offers, whatever the cards below need (measuring the
      // cards' own row kept its old width when the iPad sidebar opened, and the cards ran off the screen).
      Color.clear.frame(height: 0)
        .task(id: reloadKey) {
          await model.load(content: content, actions: actions, token: reloadKey)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { containerWidth = $0 }
      if !model.items.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          // «Все N» always, like «Новые серии»: the list has the last-seen dates and every started title.
          ShelfHeader(title: "Continue_Title", seeAll: .continueAll, seeAllIdentifier: "main.continue.all",
                      titleIdentifier: "continueWatching.title", count: model.allTitles.count,
                      cardsWidth: metrics.continueCardWidth.map { CGFloat(model.items.count) * ($0 + metrics.cardSpacing) })
          if let width = metrics.continueCardWidth {
            strip(fixedWidth: width)   // a TV: one row of cards of one size
          } else if sizeClass == .compact {
            strip(fixedWidth: nil)
          } else {
            heroAndRows
          }
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .shelfArea()
        .transition(.opacity)
      } else if model.isFirstLoadPending {
        skeleton
          .padding(.top, 8)
          .padding(.bottom, 6)
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.25), value: model.isFirstLoadPending)
    .onReceive(NotificationCenter.default.publisher(for: .continueHiddenChanged)) { _ in
      Task { await model.load(content: content, actions: actions, token: reloadKey, force: true) }
    }
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      guard model.items.isEmpty else { return }
      Task { await model.load(content: content, actions: actions, token: reloadKey, force: true) }
    }
  }

  /// iPad: the latest title as a big card, the next four as a 2×2 grid of 16:9 cards beside it, filling the width
  /// (the rest is behind «Все ›»).
  private var heroAndRows: some View {
    let others = Array(model.items.dropFirst().prefix(4))
    let spacing: CGFloat = 14
    let heroWidth = max(containerWidth - 2 * screenInset, 0)
    // The hero is as tall as two grid rows: hero = 2·cell + 16/9·spacing, and hero + 2·cell + 2·spacing = width.
    let cell = max((heroWidth - spacing * (2 + 16.0 / 9.0)) / 4, 0)
    let hero = others.isEmpty ? heroWidth : 2 * cell + spacing * 16 / 9
    return HStack(alignment: .top, spacing: spacing) {
      if let first = model.items.first {
        // Room for «Сезон 2, серия 4 · осталось 24 мин»; the small cells keep «С2 · Э4 · …».
        card(first, hero: true, fullCaption: true)
          .frame(width: hero)
      }
      if !others.isEmpty {
        // One set of scores for every small card (the tightest one decides), so no card looks as if it lost them.
        let scores = ContinueItem.scoresThatFit(others, width: cell - 24, fontSize: 12, spacing: 8)
        LazyVGrid(columns: [GridItem(.fixed(cell), spacing: spacing), GridItem(.fixed(cell), spacing: spacing)],
                  alignment: .leading, spacing: spacing) {
          ForEach(others) { item in
            card(item, compactCaption: true, maxScores: scores)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, screenInset)
  }

  /// Phone: big cards in a row that scrolls sideways. One caption form for the whole row: spelled out when every
  /// card's fits, so «Сезон 12, серия 104» never sits beside «С1 · Э3».
  /// `fixedWidth`: every card this wide (a TV's 430 pt) instead of a share of the screen.
  private func strip(fixedWidth: CGFloat?) -> some View {
          let cardWidth = fixedWidth ?? min(max(containerWidth / 1.2, 260), 420)
          let fullCaption = ContinueItem.fullCaptionsFit(model.items, width: cardWidth - 2 * metrics.continueCaptionInset,
                                                         fontSize: metrics.continueCaptionSize)
          return ScrollView(.horizontal) {
            LazyHStack(spacing: metrics.cardSpacing) {
              ForEach(model.items) { item in
                card(item, fullCaption: fullCaption)
                  .containerRelativeFrame(.horizontal) { length, _ in
                    // Big 16:9 cards (design A): about 1.2 on a phone, 2.1 on an iPad.
                    fixedWidth ?? min(max(length / (sizeClass == .compact ? 1.2 : 2.1), 260), 420)
                  }
              }
            }
            .scrollTargetLayout()
            .padding(.horizontal, screenInset)
            // Room for a TV's lifted card under the shelf's title.
            .padding(.top, metrics.cardFocusRoom)
          }
          .scrollIndicators(.never)
          .scrollTargetBehavior(.viewAligned)
          // As every shelf: a horizontal scroll view runs into the side safe area (the Duo's outer screen has the tab
          // rail and the status ring there); clipped at the bounds, with room above and below for focus and shadows.
          .shelfScrollClip()
  }

  /// The first load on a cold start: the shelf's own title and blank cards where the cards will be, laid out as
  /// the real ones (strip on a phone and a TV, big card with a 2×2 grid on an iPad), so nothing moves when they come.
  private var skeleton: some View {
    VStack(alignment: .leading, spacing: 10) {
      ShelfHeader(title: "Continue_Title")
      Group {
        if let width = metrics.continueCardWidth {
          skeletonStrip(cardWidth: width, count: 4)
        } else if sizeClass == .compact {
          skeletonStrip(cardWidth: min(max(containerWidth / 1.2, 260), 420), count: 2)
        } else {
          skeletonHeroAndRows
        }
      }
    }
    .loadingPlaceholder(title: "Continue_Title", identifier: "main.continue.loading")
  }

  private func skeletonStrip(cardWidth: CGFloat, count: Int) -> some View {
    HStack(spacing: metrics.cardSpacing) {
      ForEach(0..<count, id: \.self) { _ in skeletonCard(compact: false).frame(width: cardWidth) }
    }
    .padding(.horizontal, screenInset)
    .padding(.top, metrics.cardFocusRoom)
    .frame(maxWidth: .infinity, alignment: .leading)
    .clipped()
  }

  private var skeletonHeroAndRows: some View {
    let spacing: CGFloat = 14
    let heroWidth = max(containerWidth - 2 * screenInset, 0)
    let cell = max((heroWidth - spacing * (2 + 16.0 / 9.0)) / 4, 0)
    return HStack(alignment: .top, spacing: spacing) {
      skeletonCard(compact: false).frame(width: 2 * cell + spacing * 16 / 9)
      LazyVGrid(columns: [GridItem(.fixed(cell), spacing: spacing), GridItem(.fixed(cell), spacing: spacing)],
                alignment: .leading, spacing: spacing) {
        ForEach(0..<4, id: \.self) { _ in skeletonCard(compact: true) }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, screenInset)
  }

  /// A blank 16:9 card with bars where the title and where you are go.
  private func skeletonCard(compact: Bool) -> some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 9.0, contentMode: .fit)
      .overlay(alignment: .bottomLeading) {
        GeometryReader { proxy in
          VStack(alignment: .leading, spacing: 8) {
            SkeletonBar(width: proxy.size.width * 0.55, height: compact ? 12 : (metrics.continueTitleSize ?? 17))
            SkeletonBar(width: proxy.size.width * 0.35, height: compact ? 9 : metrics.continueCaptionSize * 0.8)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .padding(.horizontal, compact ? 12 : metrics.continueCaptionInset)
        .padding(.bottom, compact ? 16 : 24)
      }
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.white.opacity(0.08)) }
  }

  private var cornerRadius: CGFloat { 18 }
  /// The width the shelf is given, measured on the anchor above the cards.
  @State private var containerWidth: CGFloat = 0

  /// The frame fills the card; the title and where you are sit on a dark scrim at the bottom, the progress line runs
  /// along the bottom edge. Tap plays; «…» (and a long press) offers another episode or hiding the card.
  private func card(_ item: ContinueItem, hero: Bool = false, compactCaption: Bool = false, fullCaption: Bool = false,
                    maxScores: Int = 2) -> some View {
    Button { Task { await model.opening(item, onOpen) } } label: {
      Color.KinoPub.skeleton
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
        .overlay(alignment: .bottom) {
          // Keeps the caption readable over bright frames.
          // The big card's scrim starts higher: in portrait the scores sit beside the title, over the artwork.
          LinearGradient(stops: [.init(color: .clear, location: hero ? 0.4 : 0.5),
                                 .init(color: .black.opacity(0.75), location: hero ? 0.78 : 0.85),
                                 .init(color: .black.opacity(0.86), location: 1)],
                         startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
          // The title has the whole width; «Смотреть» sits on the line of where you are, not beside the title.
          Group {
            if hero {
              // The big card: where you are and the scores on one line; when they do not fit beside «Смотреть»
              // (portrait), the scores move up beside the title, where there is room.
              ViewThatFits(in: .horizontal) {
                if fullCaption { captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item, spoken: true), scores: .belowFixed) }
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .belowFixed)
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .besideTitle)
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .none)
              }
            } else {
              captionBlock(item, hero: false, compactCaption: compactCaption, caption: nil,
                           scores: .below(full: fullCaption, maxScores: maxScores))
            }
          }
          .padding(.horizontal, compactCaption ? 12 : metrics.continueCaptionInset)
          .padding(.bottom, compactCaption ? 16 : 24)
        }
        .overlay {
          if model.openingId == item.id {
            ProgressView().tint(.white).controlSize(.large)
          }
        }
        .overlay(alignment: .bottom) {
          if let progress = item.progress, progress > 0 {
            ProgressLine(progress: progress, height: compactCaption ? 3 : 4)
              .clipShape(Capsule())
              .padding(.horizontal, compactCaption ? 12 : metrics.continueCaptionInset)
              .padding(.bottom, compactCaption ? 8 : 12)
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.white.opacity(0.08)) }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        // A TV lifts the frame itself, as a poster, instead of putting it on a light platter.
        .artworkLift(cornerRadius: cornerRadius)
        .reportsShelfFocus()
        .showsArtInFocus(URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? ""))
    }
    .cardButtonStyle()
    .modifier(ContinueCardAccessibility(label: [title(item), subtitle(item, spoken: true), item.displayRatings.spokenText()]
                                          .compactMap { $0 }.joined(separator: ", "),
                                        progress: item.progress,
                                        menu: item.titleMenu(hide: { model.hide(item) })))
    // Outside the card's button, so a tap on it opens the menu instead of playing.
    .overlay(alignment: .topTrailing) {
      moreMenu(item)
        .padding(4)
    }
  }

  private func moreMenu(_ item: ContinueItem) -> some View {
    TitleActionsMenu(item.titleMenu(hide: { model.hide(item) })) {
      Image(systemName: "ellipsis")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.white)
        .frame(width: 32, height: 32)
        .glassEffect(.regular.tint(.black.opacity(0.25)), in: Circle())
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Continue_More"))
    .accessibilityIdentifier("continueWatching.more")
    .duplicatesLongPressMenu()
  }

  private func title(_ item: ContinueItem) -> String { item.displayTitle }
  private func subtitle(_ item: ContinueItem, spoken: Bool = false) -> String { item.caption(spoken: spoken) }

  private enum ScoresPlace {
    /// On the caption line, the caption whole (the big card tries this first).
    case belowFixed
    /// Beside the title (the big card in portrait).
    case besideTitle
    /// The small cards: `ContinueCaptionLine` picks what fits.
    case below(full: Bool, maxScores: Int)
    case none
  }

  /// Title over «where you are» (and «Смотреть» on the big card), with the scores where `scores` says.
  private func captionBlock(_ item: ContinueItem, hero: Bool, compactCaption: Bool, caption: String?,
                            scores: ScoresPlace) -> some View {
    let size: CGFloat = compactCaption ? 12 : metrics.continueCaptionSize
    let ratings = item.displayRatings
    let fixed: Bool = { if case .belowFixed = scores { return true }; if case .besideTitle = scores { return true }; return false }()
    return VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text(title(item))
          .font(hero ? .system(size: 22, weight: .heavy)
                : (compactCaption ? .system(size: 15, weight: .bold)
                   : metrics.continueTitleSize.map { .system(size: $0, weight: .bold) } ?? .headline))
          .foregroundStyle(.white)
          .lineLimit(1)
          .fixedSize(horizontal: fixed, vertical: false)
        if case .besideTitle = scores, !ratings.isEmpty {
          // Over the artwork: a size up and the title's shadow, so «КП» does not sink into a bright frame.
          TitleRatingsView(ratings, style: .caption, size: size + 1)
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(alignment: .center, spacing: 12) {
        Group {
          switch scores {
          case .below(let full, let maxScores):
            ContinueCaptionLine(full: full ? subtitle(item, spoken: true) : nil, short: subtitle(item),
                                ratings: ratings, size: size, spacing: compactCaption ? 8 : 10, maxScores: maxScores)
          case .belowFixed:
            HStack(spacing: 10) {
              ContinueCaptionLine.caption(caption ?? "", size: size).fixedSize(horizontal: true, vertical: false)
              if !ratings.isEmpty { TitleRatingsView(ratings, style: .caption, size: size) }
            }
          case .besideTitle:
            ContinueCaptionLine.caption(caption ?? "", size: size).fixedSize(horizontal: true, vertical: false)
          case .none:
            ContinueCaptionLine.caption(caption ?? "", size: size)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if hero {
          // Drawn only: the whole card is the button.
          HStack(spacing: 7) {
            Image(systemName: "play.fill").font(.system(size: 12))
            Text("Continue_Watch")
          }
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(.black)
          .padding(.horizontal, screenInset)
          .frame(height: 38)
          .background(Color.white, in: Capsule())
          .fixedSize()
          .accessibilityHidden(true)
        }
      }
    }
  }
}

/// «Сезон 2, серия 4 · осталось 24 мин   КП 8,0  IMDb 8,7» on a card: the first that fits of the full caption with
/// the scores, the short one with the scores, the short one with Kinopoisk only, the short one cut. Where you are
/// is never cut for a score.
private struct ContinueCaptionLine: View {
  let full: String?
  let short: String
  let ratings: TitleRatings
  let size: CGFloat
  let spacing: CGFloat
  /// 2: both scores, 1: Kinopoisk (else IMDb) only, 0: none; the same for every card of a grid.
  var maxScores: Int = 2

  var body: some View {
    let shown = maxScores >= 2 ? ratings : (maxScores == 1 ? ratings.primaryOnly ?? ratings : TitleRatings(kinopoisk: nil, imdb: nil))
    ViewThatFits(in: .horizontal) {
      if let full { line(full, shown) }
      line(short, shown)
      if shown.scores.count > 1, let primary = shown.primaryOnly { line(short, primary) }
      Self.caption(short, size: size)
    }
  }

  static func caption(_ text: String, size: CGFloat) -> some View {
    Text(verbatim: text)
      .lineLimit(1)
      .font(.system(size: size))
      .foregroundStyle(.white.opacity(0.85))
  }

  private func line(_ text: String, _ ratings: TitleRatings) -> some View {
    HStack(spacing: spacing) {
      Self.caption(text, size: size).fixedSize(horizontal: true, vertical: false)
      if !ratings.isEmpty { TitleRatingsView(ratings, style: .caption, size: size) }
    }
  }
}

/// What VoiceOver and the tests see on every «Продолжить» entry (big card, row or phone card): one element named
/// `continueWatching.card` with the title and where you are, the progress as its value, and the «…» actions.
private struct ContinueCardAccessibility: ViewModifier {
  let label: String
  let progress: Double?
  let menu: TitleMenu

  func body(content: Content) -> some View {
    content
      .accessibilityElement(children: .ignore)
      .accessibilityIdentifier("continueWatching.card")
      .accessibilityLabel(Text(verbatim: label))
      .accessibilityValue(progress.map { Text($0.formatted(.percent.precision(.fractionLength(0)))) } ?? Text(verbatim: ""))
      .titleActions(menu)
  }
}

/// A thin green progress line over a dark track, along the bottom of a frame.
struct ProgressLine: View {
  let progress: Double
  let height: CGFloat

  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Rectangle().fill(Color.white.opacity(0.3))
        Rectangle().fill(Color.KinoPub.accent).frame(width: proxy.size.width * min(max(progress, 0), 1))
      }
    }
    .frame(height: height)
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

/// "осталось 24 мин" / "1 h 5 min left": only when both the position and the length are known.
enum ContinueTimeLeft {
  static func text(time: Double?, duration: Double?) -> String? {
    guard let time, let duration, duration > 0, time > 0 else { return nil }
    let left = duration - time
    guard left >= 60 else { return nil }
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = left >= 3600 ? [.hour, .minute] : [.minute]
    formatter.unitsStyle = .short
    guard let value = formatter.string(from: left) else { return nil }
    return String(localized: "Continue_Left \(value)")
  }
}


extension ContinueItem {
  /// The menu of every «Продолжить» entry (Home cards and «Все» rows): the shared title actions plus «Убрать».
  func titleMenu(hide: @escaping () -> Void) -> TitleMenu {
    TitleMenu(subject: TitleSubject(id: id, isSeries: entry.isSeries, title: displayTitle, isStarted: true),
              idPrefix: "continueWatching",
              extras: [.custom("hide", "Continue_Hide", "eye.slash", role: .destructive, hide)])
  }

  /// The Russian title (the part before « / »).
  var displayTitle: String { (entry.item.title ?? "").components(separatedBy: " / ")[0] }

  /// Whether every item's spelled-out caption fits in `width` at this font: lists and strips pick one form for all.
  /// How many scores every small card can carry beside its (short) caption: 2, 1 (Kinopoisk) or 0. Cards without
  /// scores do not count.
  static func scoresThatFit(_ items: [ContinueItem], width: CGFloat, fontSize: CGFloat, spacing: CGFloat) -> Int {
    guard width > 0 else { return 0 }
    let font = PlatformFont.systemFont(ofSize: fontSize)
    let scoreFont = PlatformFont.systemFont(ofSize: fontSize, weight: .semibold)
    func scoresWidth(_ ratings: TitleRatings) -> CGFloat {
      let text = ratings.scores.map { "\($0.source.shortName) \(TitleRatings.format($0.value))" }.joined(separator: "  ")
      return (text as NSString).size(withAttributes: [.font: scoreFont]).width + spacing
    }
    var level = 2
    for item in items where !item.displayRatings.isEmpty {
      let caption = (item.caption(spoken: false) as NSString).size(withAttributes: [.font: font]).width
      let ratings = item.displayRatings
      if level == 2, ratings.scores.count > 1, caption + scoresWidth(ratings) > width { level = 1 }
      if level >= 1, let primary = ratings.primaryOnly, caption + scoresWidth(primary) > width { level = 0 }
    }
    return level
  }

  /// The scores at the end of the line take their room first.
  static func fullCaptionsFit(_ items: [ContinueItem], width: CGFloat, fontSize: CGFloat) -> Bool {
    guard width > 0 else { return false }
    let font = PlatformFont.systemFont(ofSize: fontSize)
    let scoreFont = PlatformFont.systemFont(ofSize: fontSize, weight: .semibold)
    return items.allSatisfy { item in
      let scores = item.displayRatings.scores
        .map { "\($0.source.shortName) \(TitleRatings.format($0.value))" }.joined(separator: "  ")
      let scoresWidth = scores.isEmpty ? 0 : (scores as NSString).size(withAttributes: [.font: scoreFont]).width + 10
      return (item.caption(spoken: true) as NSString).size(withAttributes: [.font: font]).width <= width - scoresWidth
    }
  }

  /// «С4 · Э3 · осталось 9 мин», «Далее: С4 · Э8», «Фильм · осталось 2 ч 50 мин»; `spoken`: «Сезон 4, серия 3 · …»,
  /// for VoiceOver and wherever there is room.
  func caption(spoken: Bool = false) -> String {
    let label = spoken ? episodeAccessibilityLabel : episodeLabel
    if isNext, let label { return String(localized: "Continue_Next") + ": " + label }
    var parts: [String] = [label ?? String(localized: "Continue_Movie")]
    if let left = ContinueTimeLeft.text(time: entry.time, duration: entry.media?.duration) { parts.append(left) }
    return parts.joined(separator: " · ")
  }
}

