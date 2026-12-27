//
//  WatchStatus.swift
//  KinoPubBackend
//
//  What a poster can honestly say about a title from data already on the device (no extra requests): watched,
//  how far into it, how many episodes of how many, downloaded. A missing fact never means "not watched".
//

import Foundation

public struct WatchStatus: Hashable, Codable, Sendable {
  public var watched: Bool
  /// 0...1 into a movie or the current episode; nil when unknown or not started.
  public var progress: Double?
  /// "5 of 10" for a series, only when both numbers are known.
  public var episodesWatched: Int?
  public var episodesTotal: Int?
  public var downloaded: Bool

  public init(watched: Bool = false, progress: Double? = nil, episodesWatched: Int? = nil, episodesTotal: Int? = nil,
              downloaded: Bool = false) {
    self.watched = watched
    self.progress = progress
    self.episodesWatched = episodesWatched
    self.episodesTotal = episodesTotal
    self.downloaded = downloaded
  }

  /// Nothing worth drawing.
  public var isEmpty: Bool { !watched && progress == nil && episodesWatched == nil && !downloaded }
}

/// What the title page saw the last time it was open: the authoritative marks of that title.
public struct TitleWatchFact: Hashable, Codable, Sendable {
  public var watchedEpisodes: Int
  public var totalEpisodes: Int
  /// Movies: the movie's own mark; series: every episode watched.
  public var watched: Bool
  public var updatedAt: Date

  public init(watchedEpisodes: Int, totalEpisodes: Int, watched: Bool, updatedAt: Date = .now) {
    self.watchedEpisodes = watchedEpisodes
    self.totalEpisodes = totalEpisodes
    self.watched = watched
    self.updatedAt = updatedAt
  }
}

public enum WatchStatusIndex {

  /// Below this a start is a peek, not progress; from `finishedAt` on a movie counts as watched.
  public static let startedAt = 0.02
  public static let finishedAt = WatchedThreshold.movieFraction

  /// - Parameters:
  ///   - inProgress: id → progress of the "Continue" shelf (movie or current episode); the shelf only holds titles
  ///     that are not finished.
  ///   - facts: marks the title page saw (newest per id).
  ///   - downloaded: ids with at least one file on the device.
  public static func build(inProgress: [Int: Double?], facts: [Int: TitleWatchFact], downloaded: Set<Int>) -> [Int: WatchStatus] {
    var result: [Int: WatchStatus] = [:]
    for (id, fact) in facts {
      var status = WatchStatus()
      if fact.totalEpisodes > 0 {
        status.watched = fact.watchedEpisodes >= fact.totalEpisodes
        if fact.watchedEpisodes > 0, !status.watched {
          status.episodesWatched = fact.watchedEpisodes
          status.episodesTotal = fact.totalEpisodes
        }
      } else {
        status.watched = fact.watched
      }
      result[id] = status
    }
    for (id, progress) in inProgress {
      var status = result[id] ?? WatchStatus()
      guard let progress, progress >= startedAt else { result[id] = status; continue }
      if progress >= finishedAt, status.episodesTotal == nil, facts[id]?.totalEpisodes ?? 0 == 0 {
        status.watched = true
      } else if !status.watched {
        status.progress = min(progress, 1)
      }
      result[id] = status
    }
    for id in downloaded {
      var status = result[id] ?? WatchStatus()
      status.downloaded = true
      result[id] = status
    }
    return result.filter { !$0.value.isEmpty }
  }
}
