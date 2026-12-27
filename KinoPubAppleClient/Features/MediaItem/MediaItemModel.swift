//
//  MediaItemModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 2.08.2023.
//

import Foundation
import Observation
import KinoPubBackend
import OSLog
import KinoPubLogging
import KinoPubKit
import Combine

/// Identifies an episode inside a series by its season and episode numbers.
struct EpisodeKey: Hashable, Codable {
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
  /// "season 1, episode 6" inside «Продолжить …» where the button has room, nil for movies.
  var episodeInlineLabel: String? = nil
}

@MainActor
@Observable
class MediaItemModel {

  var itemsService: VideoContentService
  var downloadManager: DownloadManager<DownloadMeta>
  var errorHandler: ErrorHandler
  var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>?
  public var mediaItemId: Int
  
  public var mediaItem: MediaItem = MediaItem.mock()
  var inWatchlist = false
  var watchlistToggleInFlight = false
  public var itemLoaded: Bool = false
  public var loadFailed: Bool = false
  /// Watch mark of a single-video item (movie); series use `episodeStates`.
  public var movieState: WatchState = .unwatched
  /// Watch marks of every episode, seeded from the details and refreshed from the server (e.g. after the player).
  public var episodeStates: [EpisodeKey: WatchState] = [:]
  /// Ids (`DownloadableMediaItem.id`) of the episodes / movie that are on the device or being downloaded.
  public var downloadedIDs: Set<String> = []
  /// Downloads of this title that are still running / paused / failed (finished ones are in `downloadedIDs`).
  var activeDownloads: [Download<DownloadMeta>] = []
  /// Season number shown in the episodes shelf.
  public var selectedSeason: Int = 1
  /// Seasons and their episodes in playback order.
  public private(set) var sortedSeasons: [Season] = []
  /// Every episode in playback order (across seasons).
  public private(set) var orderedEpisodes: [Episode] = []
  /// Episodes of a series, or the movie itself as a single item.
  public private(set) var downloadables: [DownloadableMediaItem] = []
  var downloadsObserver: AnyCancellable?
  var watchRefreshInFlight = false
  /// The running details load (`nil` once it finished).
  var loadTask: Task<Void, Never>?
  /// Every bookmark folder with the item's membership; empty until `bookmarkFoldersLoaded`.
  public var bookmarkFolders: [BookmarkFolderMembership] = []
  public var bookmarkFoldersLoaded: Bool = false
  /// «Похожее»: titles the server finds similar; empty while loading or when it has none.
  public var similar: [MediaItem] = []
  /// When the show's episodes air (see `loadSchedule`); nil while unknown.
  var schedule: EpisodeSchedule?
  /// What the screen that opened the page already knew: its art and name show at once, before the details come.
  let preview: MediaItem?
  /// Folders whose toggle request is still running: further taps on them are ignored so a rollback cannot invert state.
  var bookmarkTogglesInFlight = Set<Int>()
  private var isCreatingWatchLater = false

  /// Watched state of a single-video item (movie).
  var isWatched: Bool { movieState.isWatched }

  /// The title as far as it is known; nil before anything is.
  var knownItem: MediaItem? { itemLoaded ? mediaItem : preview }

  /// Seasons present: `MediaItem.isSeries` is also `true` when `seasons` is nil.
  var hasSeasons: Bool { mediaItem.seasons?.isEmpty == false }

  init(mediaItemId: Int,
       itemsService: VideoContentService,
       downloadManager: DownloadManager<DownloadMeta>,
       errorHandler: ErrorHandler,
       downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>? = nil,
       preview: MediaItem? = nil) {
    self.preview = preview
    self.downloadedFilesDatabase = downloadedFilesDatabase
    self.itemsService = itemsService
    self.mediaItemId = mediaItemId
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

  func load() async {
    defer { if !Task.isCancelled { loadTask = nil } }
    let wasLoaded = itemLoaded
    // `title.open` (step 0.5): the first load of the page, until its content is in place.
    let perf = wasLoaded ? nil : Perf.signposter.beginInterval("title.open", id: Perf.signposter.makeSignpostID())
    defer { if let perf { Perf.signposter.endInterval("title.open", perf) } }
    do {
      var loaded: MediaItem
      #if DEBUG
      if let fixture = DesignFixtures.details(id: mediaItemId) { loaded = fixture } else {
        loaded = try await itemsService.fetchDetails(for: "\(mediaItemId)").item
      }
      #else
      loaded = try await itemsService.fetchDetails(for: "\(mediaItemId)").item
      #endif
      guard !Task.isCancelled else { return }
      let mediaId = loaded.id
      loaded.seasons = loaded.seasons?.map({ $0.mediaId = mediaId; return $0 })
      mediaItem = loaded
      if !watchlistToggleInFlight { inWatchlist = loaded.inWatchlist ?? loaded.subscribed ?? false }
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
      recordWatchFact()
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
    async let similarLoad: Void = fetchSimilar()
    await fetchBookmarkFolders()
    await similarLoad
  }

  /// The «Похожее» shelf; a failure leaves it hidden.
  func fetchSimilar() async {
    #if DEBUG
    if let fixture = DesignFixtures.similar(id: mediaItemId) {
      similar = fixture
      return
    }
    #endif
    guard let items = try? await itemsService.fetchSimilar(to: mediaItemId) else { return }
    similar = Array(items.filter { $0.id != mediaItemId }.prefix(20))
  }

  /// Loads the bookmark folders; a failure only keeps the bookmark control disabled, the page itself stays usable.
  func fetchBookmarkFolders() async {
    #if DEBUG
    if let fixture = DesignFixtures.bookmarkFolders(id: mediaItemId) {
      bookmarkFolders = fixture
      bookmarkFoldersLoaded = true
      return
    }
    #endif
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
    #if DEBUG
    // Design fixtures: the folders are made up, nothing goes to the server.
    if DesignFixtures.bookmarkFolders(id: mediaItemId) != nil { return }
    #endif
    bookmarkTogglesInFlight.insert(folderId)
    Task {
      defer { bookmarkTogglesInFlight.remove(folderId) }
      do {
        let isMember = try await itemsService.setBookmark(item: mediaItemId, folder: folderId, isMember: !wasMember)
        setBookmark(folderId: folderId, isMember: isMember)
        NotificationCenter.default.post(name: .bookmarksChanged, object: self)
      } catch {
        setBookmark(folderId: folderId, isMember: wasMember)
        errorHandler.setError(error)
        // The folder was deleted or made anew elsewhere: the next tap must use the current ones.
        if (error as? APIClientError)?.httpStatus == 404 { await fetchBookmarkFolders() }
      }
    }
  }

  // MARK: Watch later

  /// The person's «Смотреть позже» folder, for movies and series alike; nil when there is none yet.
  var watchLaterFolder: BookmarkFolderMembership? { bookmarkFolders.first { WatchLaterFolder.isWatchLater($0.title) } }

  var isInWatchLater: Bool { watchLaterFolder?.isMember ?? isCreatingWatchLater }

  /// Puts the title into «Смотреть позже» or takes it out; the folder is made the first time.
  func toggleWatchLater() {
    guard bookmarkFoldersLoaded, !isCreatingWatchLater else { return }
    if let folder = watchLaterFolder { return toggleBookmark(folderId: folder.id) }
    isCreatingWatchLater = true
    Task {
      defer { isCreatingWatchLater = false }
      do {
        let title = String(localized: "WatchLater_Title")
        let folder = try await itemsService.createBookmarkFolder(title: title)
        bookmarkFolders.append(BookmarkFolderMembership(id: folder.id, title: folder.title ?? title, isMember: false))
        toggleBookmark(folderId: folder.id)
      } catch {
        errorHandler.setError(error)
      }
    }
  }

  // MARK: Watchlist ("Буду смотреть")

  var supportsWatchlist: Bool { ["serial", "docuserial", "tvshow"].contains(mediaItem.type) }

  /// Subscribes to / unsubscribes from the show: flips at once, restored when the request fails.
  func toggleWatchlist(using actions: UserActionsService) {
    guard !watchlistToggleInFlight else { return }
    let previous = inWatchlist
    inWatchlist = !previous
    watchlistToggleInFlight = true
    Task {
      defer { watchlistToggleInFlight = false }
      do {
        // nil: the server did not say (or writes are blocked): keep what the user sees.
        if let state = try await actions.toggleWatchlist(id: mediaItemId) { inWatchlist = state }
      } catch {
        inWatchlist = previous
        errorHandler.setError(error)
      }
    }
  }

  func setBookmark(folderId: Int, isMember: Bool) {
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

}
