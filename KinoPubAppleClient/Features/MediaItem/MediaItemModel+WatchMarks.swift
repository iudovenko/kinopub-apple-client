//
//  MediaItemModel+WatchMarks.swift
//  KinoPubAppleClient
//
//  Watch marks of the movie / episodes and the primary action.
//

import Foundation
import Observation
import KinoPubBackend
import OSLog
import KinoPubLogging
import KinoPubKit
import Combine

extension MediaItemModel {
  // MARK: - Watch marks

  func state(of episode: Episode) -> WatchState {
    episodeStates[key(of: episode)] ?? .unwatched
  }

  func key(of episode: Episode) -> EpisodeKey {
    EpisodeKey(season: episode.seasonNumber ?? 0, episode: episode.number)
  }

  func seedWatchStates() {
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

  func apply(_ watch: WatchData) {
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
    recordWatchFact()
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

  func target(for episode: Episode, kind: PlaybackTarget.Kind) -> PlaybackTarget {
    let state = state(of: episode)
    let resume = kind == .resume
    let season = episode.seasonNumber ?? 0
    return PlaybackTarget(item: episode,
                          kind: kind,
                          episodeLabel: EpisodeLabel.short(season: season, episode: episode.number),
                          position: resume ? state.time : nil,
                          remaining: resume ? Self.remaining(time: state.time, duration: episode.duration) : nil,
                          progress: resume ? Self.progress(time: state.time, duration: episode.duration) : nil,
                          episodeAccessibilityLabel: EpisodeLabel.full(season: season, episode: episode.number),
                          episodeInlineLabel: EpisodeLabel.inline(season: season, episode: episode.number))
  }

  static func progress(time: TimeInterval, duration: Int) -> Double? {
    guard duration > 0 else { return nil }
    return min(max(time / Double(duration), 0), 1)
  }

  static func remaining(time: TimeInterval, duration: Int) -> TimeInterval? {
    guard duration > 0 else { return nil }
    return max(Double(duration) - time, 0)
  }
}

extension MediaItemModel {
  /// Hands what the page now knows about the whole title to the poster marks (no extra request).
  func recordWatchFact() {
    let id = mediaItem.id
    if hasSeasons {
      let all = (mediaItem.seasons ?? []).flatMap { season in season.episodes.map { EpisodeKey(season: season.number, episode: $0.number) } }
      guard !all.isEmpty else { return }
      let watched = all.filter { episodeStates[$0]?.isWatched == true }.count
      let fact = TitleWatchFact(watchedEpisodes: watched, totalEpisodes: all.count, watched: watched == all.count)
      Task { @MainActor in WatchStatusStore.shared.record(id: id, fact: fact) }
    } else {
      let fact = TitleWatchFact(watchedEpisodes: 0, totalEpisodes: 0, watched: movieState.isWatched)
      Task { @MainActor in WatchStatusStore.shared.record(id: id, fact: fact) }
    }
  }
}
