//
//  MediaItemModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 2.08.2023.
//

import Foundation
import KinoPubBackend
import OSLog
import KinoPubLogging
import KinoPubKit
import Combine

/// Identifies an episode inside a series by its season and episode numbers.
struct EpisodeKey: Hashable {
  let season: Int
  let episode: Int
}

/// Server watch mark of one video: `status` 1 = watched, `time` = last position in seconds.
struct WatchState: Equatable {
  var status: Int
  var time: TimeInterval

  static let unwatched = WatchState(status: -1, time: 0)

  var isWatched: Bool { status == 1 }
  /// Started but not finished.
  var inProgress: Bool { !isWatched && time > 0 }
}

/// What the primary button of the title page starts.
struct PlaybackTarget {
  enum Kind {
    /// Nothing started yet (or everything watched): play from the beginning.
    case start
    /// The item / episode was left in the middle.
    case resume
    /// The furthest watched episode is finished: the following one (or the first skipped one at the end).
    case next
  }

  let item: any PlayableItem
  let kind: Kind
  /// "S1 · E6" for episodes, nil for movies.
  let episodeLabel: String?
  /// Position to resume from (seconds), for `.resume`.
  let position: TimeInterval?
  /// Remaining seconds, for `.resume` when the duration is known.
  let remaining: TimeInterval?
  /// 0...1, for `.resume` when the duration is known.
  let progress: Double?
  /// "Season 1, episode 6" (VoiceOver), nil for movies.
  var episodeAccessibilityLabel: String? = nil
}

@MainActor
class MediaItemModel: ObservableObject {

  private var itemsService: VideoContentService
  private var downloadManager: DownloadManager<DownloadMeta>
  private var errorHandler: ErrorHandler
  private var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>?
  public var linkProvider: NavigationLinkProvider
  public var mediaItemId: Int
  
  @Published public var mediaItem: MediaItem = MediaItem.mock()
  @Published public var itemLoaded: Bool = false
  @Published public var loadFailed: Bool = false
  /// Watch mark of a single-video item (movie); series use `episodeStates`.
  @Published public var movieState: WatchState = .unwatched
  /// Watch marks of every episode, seeded from the details and refreshed from the server (e.g. after the player).
  @Published public var episodeStates: [EpisodeKey: WatchState] = [:]
  /// Ids (`DownloadableMediaItem.id`) of the episodes / movie that are on the device or being downloaded.
  @Published public var downloadedIDs: Set<String> = []
  /// Downloads of this title that are still running / paused / failed (finished ones are in `downloadedIDs`).
  @Published var activeDownloads: [Download<DownloadMeta>] = []
  /// Season number shown in the episodes shelf.
  @Published public var selectedSeason: Int = 1
  /// Seasons and their episodes in playback order.
  public private(set) var sortedSeasons: [Season] = []
  /// Every episode in playback order (across seasons).
  public private(set) var orderedEpisodes: [Episode] = []
  /// Episodes of a series, or the movie itself as a single item.
  public private(set) var downloadables: [DownloadableMediaItem] = []
  private var downloadsObserver: AnyCancellable?
  private var watchRefreshInFlight = false
  /// The running details load (`nil` once it finished).
  private var loadTask: Task<Void, Never>?
  /// Every bookmark folder with the item's membership; empty until `bookmarkFoldersLoaded`.
  @Published public var bookmarkFolders: [BookmarkFolderMembership] = []
  @Published public var bookmarkFoldersLoaded: Bool = false
  /// Folders whose toggle request is still running: further taps on them are ignored so a rollback cannot invert state.
  private var bookmarkTogglesInFlight = Set<Int>()

  /// Watched state of a single-video item (movie).
  var isWatched: Bool { movieState.isWatched }

  /// Seasons present: `MediaItem.isSeries` is also `true` when `seasons` is nil.
  var hasSeasons: Bool { mediaItem.seasons?.isEmpty == false }

  init(mediaItemId: Int,
       itemsService: VideoContentService,
       downloadManager: DownloadManager<DownloadMeta>,
       linkProvider: NavigationLinkProvider,
       errorHandler: ErrorHandler,
       downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>? = nil) {
    self.downloadedFilesDatabase = downloadedFilesDatabase
    self.itemsService = itemsService
    self.mediaItemId = mediaItemId
    self.linkProvider = linkProvider
    self.errorHandler = errorHandler
    self.downloadManager = downloadManager
    // Badges follow downloads started / finished / cancelled anywhere in the app.
    downloadsObserver = downloadManager.$activeDownloads
      .map { Set($0.keys) }
      .removeDuplicates()
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        MainActor.assumeIsolated { self?.refreshDownloaded() }
      }
  }

  /// First appearance only: an item already on screen (or being loaded) is kept.
  func loadIfNeeded() {
    guard !itemLoaded, loadTask == nil else { return }
    fetchData()
  }

  /// (Re)loads the item. One load at a time: retry / "network restored" cancel the previous one.
  func fetchData() {
    loadTask?.cancel()
    loadFailed = false
    loadTask = Task { [weak self] in
      await self?.load()
    }
  }

  private func load() async {
    defer { if !Task.isCancelled { loadTask = nil } }
    let wasLoaded = itemLoaded
    do {
      var loaded = try await itemsService.fetchDetails(for: "\(mediaItemId)").item
      guard !Task.isCancelled else { return }
      let mediaId = loaded.id
      loaded.seasons = loaded.seasons?.map({ $0.mediaId = mediaId; return $0 })
      mediaItem = loaded
      // Chain the episodes so the player can autoplay the next one (also across seasons).
      let allEpisodes = (mediaItem.seasons ?? []).sorted { $0.number < $1.number }.flatMap { season in
        season.episodes.sorted { $0.number < $1.number }.map { episode -> Episode in
          episode.seasonNumber = season.number
          episode.mediaId = mediaId
          return episode
        }
      }
      for (index, episode) in allEpisodes.enumerated() {
        episode.nextEpisode = index + 1 < allEpisodes.count ? allEpisodes[index + 1] : nil
      }
      orderedEpisodes = allEpisodes
      sortedSeasons = (mediaItem.seasons ?? []).sorted { $0.number < $1.number }
      seedWatchStates()
      downloadables = makeDownloadables()
      refreshDownloaded()
      itemLoaded = true
      // After `itemLoaded`: the up-next episode is only computed for a loaded item. A reload keeps the season the
      // user picked unless it is gone.
      if !wasLoaded || !sortedSeasons.contains(where: { $0.number == selectedSeason }) {
        selectedSeason = upNext?.seasonNumber ?? sortedSeasons.first?.number ?? 1
      }
    } catch {
      guard !Task.isCancelled else { return }
      loadFailed = true
      return
    }
    await fetchBookmarkFolders()
  }

  /// Loads the bookmark folders; a failure only keeps the bookmark control disabled, the page itself stays usable.
  func fetchBookmarkFolders() async {
    do {
      bookmarkFolders = try await itemsService.fetchBookmarkFolders(forItem: mediaItemId)
      bookmarkFoldersLoaded = true
    } catch {
      Logger.app.debug("bookmark folders fetch error: \(error)")
    }
  }

  /// Adds the item to / removes it from a folder: the checkmark flips at once and is restored when the request fails.
  func toggleBookmark(folderId: Int) {
    guard !bookmarkTogglesInFlight.contains(folderId),
          let index = bookmarkFolders.firstIndex(where: { $0.id == folderId }) else { return }
    let wasMember = bookmarkFolders[index].isMember
    bookmarkFolders[index].isMember = !wasMember
    bookmarkTogglesInFlight.insert(folderId)
    Task {
      defer { bookmarkTogglesInFlight.remove(folderId) }
      do {
        let serverState = try await itemsService.toggleBookmark(item: mediaItemId, folder: folderId)
        // Trust the server when it reports the resulting membership.
        if let serverState { setBookmark(folderId: folderId, isMember: serverState) }
      } catch {
        setBookmark(folderId: folderId, isMember: wasMember)
        errorHandler.setError(error)
      }
    }
  }

  private func setBookmark(folderId: Int, isMember: Bool) {
    guard let index = bookmarkFolders.firstIndex(where: { $0.id == folderId }),
          bookmarkFolders[index].isMember != isMember else { return }
    bookmarkFolders[index].isMember = isMember
  }
  
  /// Toggles the watched mark of a movie; reverts the UI state when the request fails.
  func toggleWatched(using actions: UserActionsService) {
    guard !hasSeasons else { return }
    let video = mediaItem.videos?.first?.number ?? 1
    let previous = movieState
    movieState = previous.isWatched ? .unwatched : WatchState(status: 1, time: 0)
    Task {
      do {
        try await actions.toggleWatching(id: mediaItem.id, video: video, season: nil)
      } catch {
        movieState = previous
        errorHandler.setError(error)
      }
    }
  }

  // MARK: - Watch marks

  func state(of episode: Episode) -> WatchState {
    episodeStates[key(of: episode)] ?? .unwatched
  }

  private func key(of episode: Episode) -> EpisodeKey {
    EpisodeKey(season: episode.seasonNumber ?? 0, episode: episode.number)
  }

  private func seedWatchStates() {
    var states: [EpisodeKey: WatchState] = [:]
    for episode in orderedEpisodes {
      states[key(of: episode)] = WatchState(status: episode.watching.status, time: TimeInterval(episode.watching.time))
    }
    episodeStates = states
    if let watching = mediaItem.videos?.first?.watching {
      movieState = WatchState(status: watching.status, time: TimeInterval(watching.time))
    } else {
      movieState = .unwatched
    }
  }

  /// Re-reads every watch mark of the item (positions change in the player); failures keep the current marks.
  func refreshWatchState(using actions: UserActionsService) async {
    guard itemLoaded, !watchRefreshInFlight else { return }
    watchRefreshInFlight = true
    defer { watchRefreshInFlight = false }
    guard let watch = try? await actions.fetchWatchMark(id: mediaItem.id, video: nil, season: nil) else { return }
    apply(watch)
  }

  private func apply(_ watch: WatchData) {
    if let seasons = watch.item.seasons {
      var states = episodeStates
      for season in seasons {
        for episode in season.episodes {
          states[EpisodeKey(season: season.number, episode: episode.number)] = WatchState(status: episode.status, time: episode.time)
        }
      }
      if states != episodeStates { episodeStates = states }
    }
    if !hasSeasons, let video = watch.item.videos?.first {
      let state = WatchState(status: video.status, time: video.time)
      if state != movieState { movieState = state }
    }
  }

  /// Marks one episode watched / unwatched right away; rolled back when the request fails, re-synced otherwise.
  func toggleWatched(episode: Episode, using actions: UserActionsService) {
    guard let season = episode.seasonNumber else { return }
    let key = key(of: episode)
    let previous = state(of: episode)
    episodeStates[key] = previous.isWatched ? .unwatched : WatchState(status: 1, time: 0)
    Task {
      do {
        try await actions.toggleWatching(id: mediaItem.id, video: episode.number, season: season)
      } catch {
        episodeStates[key] = previous
        errorHandler.setError(error)
        return
      }
      await refreshWatchState(using: actions)
    }
  }

  /// `true` when every episode of the season is watched.
  func isSeasonWatched(_ season: Season) -> Bool {
    !season.episodes.isEmpty && season.episodes.allSatisfy { episodeStates[EpisodeKey(season: season.number, episode: $0.number)]?.isWatched == true }
  }

  /// Marks the whole season watched (or unwatched when it already is).
  func toggleWatched(season: Season, using actions: UserActionsService) {
    let previous = episodeStates
    let markWatched = !isSeasonWatched(season)
    for episode in season.episodes {
      episodeStates[EpisodeKey(season: season.number, episode: episode.number)] = markWatched ? WatchState(status: 1, time: 0) : .unwatched
    }
    Task {
      do {
        try await actions.toggleWatching(id: mediaItem.id, video: nil, season: season.number)
      } catch {
        episodeStates = previous
        errorHandler.setError(error)
        return
      }
      await refreshWatchState(using: actions)
    }
  }

  /// Resets the saved position so the player starts from 0:00 without offering to continue.
  /// Best effort: offline the player may still offer the old position.
  func resetPosition(of item: any PlayableItem, using actions: UserActionsService) async {
    let meta = item.metadata
    do {
      try await actions.markWatch(id: meta.id, time: 0, video: meta.video, season: meta.season)
    } catch {
      Logger.app.debug("reset position error: \(error)")
      return
    }
    if let episode = item as? Episode {
      let key = key(of: episode)
      episodeStates[key] = WatchState(status: episodeStates[key]?.status ?? -1, time: 0)
    } else {
      movieState.time = 0
    }
  }

  // MARK: - Primary action

  /// The episode the primary button points at: the one in progress, the next after the furthest watched one,
  /// the first skipped one once the last episode is watched, or the first one (see `UpNextResolver`).
  var upNext: Episode? {
    playbackTarget?.item as? Episode
  }

  var playbackTarget: PlaybackTarget? {
    guard itemLoaded else { return nil }
    if hasSeasons {
      let marks = orderedEpisodes.map { episode -> UpNextResolver.Mark in
        let state = state(of: episode)
        return UpNextResolver.Mark(isWatched: state.isWatched, inProgress: state.inProgress)
      }
      guard let pick = UpNextResolver.resolve(marks) else { return nil }
      let kind: PlaybackTarget.Kind
      switch pick.kind {
      case .start: kind = .start
      case .resume: kind = .resume
      case .next: kind = .next
      }
      return target(for: orderedEpisodes[pick.index], kind: kind)
    }
    guard let video = mediaItem.videos?.first, !mediaItem.files.isEmpty else { return nil }
    guard movieState.inProgress else {
      return PlaybackTarget(item: mediaItem, kind: .start, episodeLabel: nil, position: nil, remaining: nil, progress: nil)
    }
    return PlaybackTarget(item: mediaItem, kind: .resume, episodeLabel: nil, position: movieState.time,
                          remaining: Self.remaining(time: movieState.time, duration: video.duration),
                          progress: Self.progress(time: movieState.time, duration: video.duration))
  }

  private func target(for episode: Episode, kind: PlaybackTarget.Kind) -> PlaybackTarget {
    let state = state(of: episode)
    let resume = kind == .resume
    let season = episode.seasonNumber ?? 0
    return PlaybackTarget(item: episode,
                          kind: kind,
                          episodeLabel: EpisodeLabel.short(season: season, episode: episode.number),
                          position: resume ? state.time : nil,
                          remaining: resume ? Self.remaining(time: state.time, duration: episode.duration) : nil,
                          progress: resume ? Self.progress(time: state.time, duration: episode.duration) : nil,
                          episodeAccessibilityLabel: EpisodeLabel.full(season: season, episode: episode.number))
  }

  static func progress(time: TimeInterval, duration: Int) -> Double? {
    guard duration > 0 else { return nil }
    return min(max(time / Double(duration), 0), 1)
  }

  private static func remaining(time: TimeInterval, duration: Int) -> TimeInterval? {
    guard duration > 0 else { return nil }
    return max(Double(duration) - time, 0)
  }

  // MARK: - Downloads

  /// The download entry of an episode (the one the download sheet lists).
  func downloadable(for episode: Episode) -> DownloadableMediaItem? {
    downloadables.first { $0.watchingMetadata.season == episode.seasonNumber && $0.watchingMetadata.video == episode.number }
  }

  func isDownloaded(episode: Episode) -> Bool {
    guard let item = downloadable(for: episode) else { return false }
    return downloadedIDs.contains(item.id)
  }

  /// Recomputes the downloaded badges (reads the downloads database once for all items).
  func refreshDownloaded() {
    let running = downloadManager.activeDownloads.values
      .filter { $0.metadata.id == mediaItemId }
      .sorted { ($0.metadata.metadata.season ?? 0, $0.metadata.metadata.video ?? 0) < ($1.metadata.metadata.season ?? 0, $1.metadata.metadata.video ?? 0) }
    if running.map(\.id) != activeDownloads.map(\.id) { activeDownloads = running }
    guard !downloadables.isEmpty else {
      if !downloadedIDs.isEmpty { downloadedIDs = [] }
      return
    }
    let stored = downloadedFilesDatabase?.readData() ?? []
    let active = downloadManager.activeDownloads.values.map(\.metadata)
    let ids = Set(downloadables.filter { item in
      stored.contains { $0.metadata.id == item.mediaItem.id && $0.metadata.metadata == item.watchingMetadata }
        || active.contains { $0.id == item.mediaItem.id && $0.metadata == item.watchingMetadata }
    }.map(\.id))
    if ids != downloadedIDs { downloadedIDs = ids }
  }

  private func makeDownloadables() -> [DownloadableMediaItem] {
    if hasSeasons { return mediaItem.downloadableItems }
    return [DownloadableMediaItem(name: mediaItem.title,
                                  files: mediaItem.files,
                                  mediaItem: mediaItem,
                                  watchingMetadata: WatchingMetadata(id: mediaItem.id, video: nil, season: nil))]
  }

  /// Lists the qualities / audio tracks / subtitles of an item's HLS stream (the same for every episode).
  func inspectDownload(_ item: DownloadableMediaItem) async throws -> HLSStreamInfo {
    guard let url = Self.masterURL(of: item) else { throw APIClientError.urlError }
    return try await downloadManager.inspect(masterURL: url)
  }

  /// Starts the HLS downloads of the chosen episodes (or the movie) with one quality / track choice for all.
  func startDownloads(_ items: [DownloadableMediaItem], selection: HLSDownloadSelection) {
    for item in items {
      guard let url = Self.masterURL(of: item) else {
        errorHandler.setError(APIClientError.urlError)
        continue
      }
      let meta = DownloadMeta.make(from: item)
      downloadManager.startDownload(id: meta.downloadID, masterURL: url, selection: selection, metadata: meta)
    }
    refreshDownloaded()
  }

  /// The HLS master playlist (`hls4`) is the same for every quality of a file.
  private static func masterURL(of item: DownloadableMediaItem) -> URL? {
    item.files.lazy.compactMap { URL(string: $0.url.hls4) }.first { $0.scheme?.hasPrefix("http") == true }
  }

}
