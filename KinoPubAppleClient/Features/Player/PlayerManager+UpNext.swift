//
//  PlayerManager+UpNext.swift
//  KinoPubAppleClient
//
//  Next episode: switching, lookup and the end card.
//

import Foundation
import SwiftUI
import Combine
import KinoPubBackend
import KinoPubKit
import KinoPubUI
import AVFoundation
import KinoPubPlayer
import KinoPubLogging
import OSLog

extension PlayerManager {
  // MARK: - Next episode

  var autoplayEnabled: Bool {
    UserDefaults.standard.object(forKey: Self.autoplayDefaultsKey) as? Bool ?? true
  }

  /// End of the item: mark it watched and, if autoplay is on and the card was not cancelled, continue with the
  /// next episode. Otherwise the last frame stays and the end card is offered.
  func handlePlaybackEnded() {
    if watchMode == .media {
      // The episode is still marked watched when the "end of episode" timer stops playback: that is the
      // normal result of finishing it.
      markFinished(playItem, duration: currentDuration)
      if sleepTimer.blocksAutoplay {
        sleepTimer.clear()
      } else if autoplayEnabled, !nextOfferDismissed, let next = upNext {
        advance(to: next.item)
        return
      }
    }
    let position = player.currentTime().seconds
    endedAt = position.isFinite ? position : currentDuration
    playbackEnded = true
  }

  /// "Watch now" / "Next episode" on the countdown card. A second tap (the card is already gone after the switch)
  /// is ignored, so it can never skip an episode.
  func watchNextEpisodeNow() {
    guard nextEpisodeOffer != nil else { return }
    playNextEpisode()
  }

  /// "Next episode" on the end card (shown after the countdown was cancelled).
  func playNextEpisodeFromEndCard() {
    guard playbackEnded else { return }
    playNextEpisode()
  }

  /// «Смотреть сейчас» on the Apple TV's system «Up Next» card: as the countdown card's button, or the end card's
  /// once the episode has ended. After the switch neither holds, so a late second call never skips an episode.
  func acceptNextProposal() {
    guard nextEpisodeOffer != nil || playbackEnded else { return }
    playNextEpisode()
  }

  func playNextEpisode() {
    guard watchMode == .media, !stopped, let next = upNext else { return }
    markFinished(playItem, duration: currentDuration)
    advance(to: next.item)
  }

  /// «Следующая серия» in the player controls, at any moment. Near the end it is the card's action (the episode
  /// counts as watched); mid-episode the position is kept and nothing is marked, as when picking in «Серии».
  func skipToNextEpisode() {
    guard watchMode == .media, !stopped, let next = upNext else { return }
    if let lastSkipAt, Date().timeIntervalSince(lastSkipAt) < EpisodeSkipPolicy.repeatGuard { return }
    lastSkipAt = Date()
    let position = player.currentTime().seconds
    if EpisodeSkipPolicy.marksFinished(position: position, duration: currentDuration,
                                       countdownVisible: nextEpisodeOffer != nil, ended: playbackEnded) {
      playNextEpisode()
    } else {
      saveCurrentPosition()
      advance(to: next.item)
    }
  }

  /// The episode before the current one in the show's order (across seasons), while it is playable: downloaded, or
  /// streamable because we are online. None in shuffle or until the show's episodes are loaded.
  var previousEpisode: Episode? {
    guard watchMode == .media, !shuffle, let current = Self.showPosition(of: playItem),
          let all = catalogEpisodes,
          let index = all.firstIndex(where: { $0.seasonNumber == current.position.season && $0.number == current.position.episode }),
          index > 0 else { return nil }
    let previous = all[index - 1]
    return isOnline || downloadedCopy(of: previous, inShow: current.show) != nil ? previous : nil
  }

  /// «Предыдущая серия»: as picking it in «Серии» (the current position is kept, nothing is marked watched); a
  /// downloaded copy plays from disk, as the next episode does.
  func skipToPreviousEpisode() {
    guard let previous = previousEpisode, let show = Self.showPosition(of: playItem)?.show else { return }
    if let lastSkipAt, Date().timeIntervalSince(lastSkipAt) < EpisodeSkipPolicy.repeatGuard { return }
    lastSkipAt = Date()
    if let file = downloadedCopy(of: previous, inShow: show) {
      saveCurrentPosition()
      advance(to: file.metadata)
    } else {
      switchToEpisode(previous)
    }
  }

  private func downloadedCopy(of episode: Episode, inShow show: Int) -> DownloadedFileInfo<DownloadMeta>? {
    guard let season = episode.seasonNumber else { return nil }
    return NextDownloadedEpisode.entry(at: EpisodePosition(season: season, episode: episode.number), inShow: show,
                                       among: availableDownloads())
  }

  /// "Cancel" on the card: hides it and suppresses the automatic switch for this episode.
  func dismissNextEpisodeOffer() {
    nextOfferDismissed = true
    setNextEpisodeOffer(nil)
  }

  /// "Watch again" on the end card.
  func replay() {
    playbackEnded = false
    nextOfferDismissed = false
    resumedFrom = nil
    resumeOffer = nil
    seekWhenReady(to: 0)
    player.play()
  }

  /// The connection is back: retry a failed stream and the catalog lookup of the next episode.
  func handleNetworkRestored() {
    if playbackFailed { retryPlayback() }
    if catalogEpisodes == nil { resolveUpNext() }
    refreshNetworkDependentControls()
  }

  /// The connection went away: «Следующая / Предыдущая серия» follow at once, also while paused (no ticks).
  func handleNetworkLost() {
    refreshNetworkDependentControls()
  }

  private func refreshNetworkDependentControls() {
    hasNextEpisode = watchMode == .media && upNext != nil
    objectWillChange.send()  // `previousEpisode` is computed
  }

  /// `true` while a series episode is playing (the end card names it accordingly).
  var isPlayingEpisode: Bool {
    watchMode == .media && (playItem is Episode || (playItem as? DownloadMeta)?.isEpisode == true)
  }

  /// Continues with `next` in the same player (Picture in Picture and AirPlay keep running). Starts from 0:00 and
  /// offers the saved position (`PlaybackStart.beginning`): only «Продолжить» resumes on its own.
  func advance(to next: any PlayableItem, start: PlaybackStart = .beginning) {
    guard !stopped else { return }
    itemGeneration += 1
    playItem = next
    retryCount = 0
    playbackFailed = false
    playbackEnded = false
    resumedFrom = nil
    resumeOffer = nil
    startIntent = start
    watchMark = nil
    nextOfferDismissed = false
    setNextEpisodeOffer(nil)
    lastSavedPosition = 0
    startedOver = false
    let url = fileURL
    currentURL = url
    replaceItem(url: url, resumeAt: nil)
    refreshQualities()
    resolveUpNext()
    beginPlayback()
  }

  // MARK: - Next episode lookup

  /// What plays after the current item and what the card shows about it.
  struct UpNext {
    let item: any PlayableItem
    let title: String
    let season: Int?
    let episode: Int
    /// Played from disk, so it does not need a connection.
    let isLocal: Bool
  }

  /// The catalog successor while it is playable (downloaded, or streamable because we are online),
  /// otherwise the next downloaded episode.
  var upNext: UpNext? {
    if let catalogNext, catalogNext.isLocal || isOnline { return catalogNext }
    return downloadedNext
  }

  var isOnline: Bool {
    MainActor.assumeIsolated { NetworkMonitor.shared.isOnline }
  }

  /// Recomputes the successor of the current item. When the catalog order is unknown (a downloaded episode, or an
  /// episode opened without its siblings) the show is fetched once in the background and this runs again.
  func resolveUpNext() {
    downloadedNext = nil
    catalogNext = nil
    defer { hasNextEpisode = watchMode == .media && upNext != nil }
    guard watchMode == .media, let current = Self.showPosition(of: playItem) else { return }

    let downloads = availableDownloads()
    if !shuffle, let file = NextDownloadedEpisode.find(after: current.position, inShow: current.show, among: downloads) {
      downloadedNext = Self.upNext(for: file.metadata, fallbackTitle: nil)
    }

    // The show is fetched once in any case: its name titles the system controls (and the «Episodes» panel).
    loadCatalogIfNeeded(show: current.show)
    let chained = (playItem as? Episode)?.nextEpisode
    let next = shuffle ? randomSuccessor(of: current, downloads: downloads) : chained ?? catalogSuccessor(of: current)
    guard let successor = next else { return }
    guard let season = successor.seasonNumber else { return }
    let position = EpisodePosition(season: season, episode: successor.number)
    if let copy = NextDownloadedEpisode.entry(at: position, inShow: current.show, among: downloads) {
      catalogNext = Self.upNext(for: copy.metadata, fallbackTitle: successor.title)
    } else {
      catalogNext = UpNext(item: successor, title: successor.title, season: season, episode: successor.number, isLocal: false)
    }
  }

  /// «Случайная серия»: any other episode of the show, not one of the last picks; offline only downloaded ones.
  /// Waits for the show's episodes (`loadCatalogIfNeeded` runs this again once they are in).
  func randomSuccessor(of current: (show: Int, position: EpisodePosition),
                       downloads: [DownloadedFileInfo<DownloadMeta>]) -> Episode? {
    let key = "\(current.show)-\(current.position.season)-\(current.position.episode)"
    if let pick = shufflePick, pick.key == key { return pick.next }
    guard let all = catalogEpisodes else { return nil }
    let offline = !isOnline
    let candidates = all.filter { episode in
      guard let season = episode.seasonNumber else { return false }
      let position = EpisodePosition(season: season, episode: episode.number)
      if position == current.position { return false }
      return !offline || NextDownloadedEpisode.entry(at: position, inShow: current.show, among: downloads) != nil
    }
    guard let id = RandomEpisodePicker().pick(from: candidates.map(\.id), showId: current.show),
          let next = candidates.first(where: { $0.id == id }) else { return nil }
    shufflePick = (key, next)
    return next
  }

  /// Finished downloads whose files are still on disk.
  func availableDownloads() -> [DownloadedFileInfo<DownloadMeta>] {
    (downloadedFilesDatabase.readData() ?? []).filter { FileManager.default.fileExists(atPath: $0.localFileURL.path) }
  }

  func catalogSuccessor(of current: (show: Int, position: EpisodePosition)) -> Episode? {
    catalogEpisodes?.first { $0.seasonNumber == current.position.season && $0.number == current.position.episode }?.nextEpisode
  }

  func loadCatalogIfNeeded(show: Int) {
    guard catalogEpisodes == nil, !catalogRequested else { return }
    catalogRequested = true
    let service = contentService
    Task { @MainActor [weak self] in
      do {
        let item: MediaItem
        #if DEBUG
        if let fixture = DesignFixtures.details(id: show) { item = fixture } else {
          item = try await service.fetchDetails(for: "\(show)").item
        }
        #else
        item = try await service.fetchDetails(for: "\(show)").item
        #endif
        guard let self else { return }
        self.catalogEpisodes = Self.chainedEpisodes(of: item)
        self.catalogItem = item
        self.catalogTitle = item.localizedTitle
        self.loadInfoPoster()
        self.resolveUpNext()
      } catch {
        // Offline or a server hiccup: tried again on the next episode switch or when the connection is back.
        Logger.app.error("Failed to load the show for the next episode: \(error)")
        self?.catalogRequested = false
        self?.catalogFailed = true
      }
    }
  }

  // MARK: - Episodes panel

  /// Show id of the playing episode (streamed or downloaded); `nil` for movies and trailers.
  var showId: Int? { watchMode == .media ? Self.showPosition(of: playItem)?.show : nil }

  /// Season / episode now playing.
  var currentEpisodePosition: EpisodePosition? { Self.showPosition(of: playItem)?.position }

  /// The «Episodes» panel needs every episode of the show: an episode opened from the title page only links forward.
  func loadEpisodesForPanel() {
    guard let show = showId else { return }
    catalogFailed = false
    loadCatalogIfNeeded(show: show)
  }

  /// Picked in the «Episodes» panel: stores where the current one stopped, then plays the picked one in the same
  /// player (from 0:00, offering its own saved position).
  func switchToEpisode(_ episode: Episode) {
    guard watchMode == .media, !stopped else { return }
    if let current = currentEpisodePosition, episode.seasonNumber == current.season, episode.number == current.episode {
      player.play()
      return
    }
    saveCurrentPosition()
    advance(to: episode)
  }

  /// All episodes of `item` in playback order (across seasons), linked through `nextEpisode`.
  static func chainedEpisodes(of item: MediaItem) -> [Episode] {
    let mediaId = item.id
    let episodes = (item.seasons ?? []).sorted { $0.number < $1.number }.flatMap { season in
      season.episodes.sorted { $0.number < $1.number }.map { episode -> Episode in
        episode.seasonNumber = season.number
        episode.mediaId = mediaId
        return episode
      }
    }
    for (index, episode) in episodes.enumerated() {
      episode.nextEpisode = index + 1 < episodes.count ? episodes[index + 1] : nil
    }
    return episodes
  }

  static func upNext(for meta: DownloadMeta, fallbackTitle: String?) -> UpNext {
    UpNext(item: meta,
           title: meta.episodeTitle ?? fallbackTitle ?? "",
           season: meta.metadata.season,
           episode: meta.metadata.video ?? 0,
           isLocal: true)
  }

  /// Show id and season / episode of a series episode; `nil` for movies and trailers.
  static func showPosition(of item: any PlayableItem) -> (show: Int, position: EpisodePosition)? {
    if let meta = item as? DownloadMeta {
      guard let position = meta.episodePosition else { return nil }
      return (meta.groupID, position)
    }
    if let episode = item as? Episode, let season = episode.seasonNumber, let show = episode.mediaId {
      return (show, EpisodePosition(season: season, episode: episode.number))
    }
    return nil
  }

  /// Metadata for the watch-mark API (item id + episode number + season). Downloaded episodes store the episode id
  /// in `metadata.id`; the API and the audio / subtitle memory need the show id, like a streamed episode sends.
  static func watchMetadata(of item: any PlayableItem) -> WatchingMetadata {
    if let meta = item as? DownloadMeta, meta.isEpisode {
      return WatchingMetadata(id: meta.id, video: meta.metadata.video, season: meta.metadata.season)
    }
    return item.metadata
  }

  /// A single-video movie (not an episode, not one part of a movie in several parts): its credits are long, so it
  /// counts as watched earlier (`WatchedThreshold`).
  var playsMovie: Bool {
    if let meta = playItem as? DownloadMeta { return !meta.isEpisode }
    guard Self.watchMetadata(of: playItem).season == nil, !(playItem is Episode) else { return false }
    return ((playItem as? MediaItem)?.videos?.count ?? 1) <= 1
  }

  /// Stores the final position of a finished item and makes sure it is marked as watched.
  /// `toggleWatching` flips the state, so it is only called when the server reports the item as not watched yet.
  func markFinished(_ item: any PlayableItem, duration: TimeInterval?) {
    let meta = Self.watchMetadata(of: item)
    guard finishedItems.insert(meta).inserted else { return }
    let service = actionsService
    let end = duration ?? (item as? Episode).map { TimeInterval($0.duration) } ?? 0
    Task {
      do {
        if end > 0 {
          try await service.markWatch(id: meta.id, time: Int(end), video: meta.video, season: meta.season)
        }
        let data = try await service.fetchWatchMark(id: meta.id, video: meta.video, season: meta.season)
        if let entry = Self.entry(in: data, for: meta), entry.status != 1 {
          try await service.toggleWatching(id: meta.id, video: meta.video, season: meta.season)
        }
      } catch {
        Logger.app.error("Failed to mark item as watched: \(error)")
      }
    }
  }
}

#if DEBUG
/// UI tests: `-fixtureStartBeforeEnd 45` puts the first item of the launch 45 s before its end (with
/// `-fixtureVideoURL`), so the end-of-episode offers can be looked at without waiting through the video.
private var fixtureStartBeforeEndApplied = false

extension PlayerManager {
  func applyFixtureStartBeforeEnd() {
    let lead = UserDefaults.standard.double(forKey: "fixtureStartBeforeEnd")
    guard lead > 0, !fixtureStartBeforeEndApplied, let duration = currentDuration, duration > lead else { return }
    fixtureStartBeforeEndApplied = true
    performSeek(to: duration - lead)
  }
}
#endif
