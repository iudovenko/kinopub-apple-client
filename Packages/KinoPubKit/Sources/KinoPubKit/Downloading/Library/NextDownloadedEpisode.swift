//
//  NextDownloadedEpisode.swift
//
//  Picks the downloaded episode that follows a given one, so offline playback can continue with the series.
//

import Foundation

/// Season / episode pair, ordered by season first.
public struct EpisodePosition: Comparable, Hashable, Sendable {
  public let season: Int
  public let episode: Int

  public init(season: Int, episode: Int) {
    self.season = season
    self.episode = episode
  }

  public static func < (lhs: EpisodePosition, rhs: EpisodePosition) -> Bool {
    (lhs.season, lhs.episode) < (rhs.season, rhs.episode)
  }
}

public extension DownloadGroupingMeta {
  /// Position of an episode; `nil` for a movie or an entry without numbers.
  var episodePosition: EpisodePosition? {
    guard let seasonNumber, let episodeNumber else { return nil }
    return EpisodePosition(season: seasonNumber, episode: episodeNumber)
  }
}

public enum NextDownloadedEpisode {

  /// The closest entry of show `groupID` strictly after `position` (a later episode of the same season or
  /// any episode of a later season). The current episode itself does not have to be in `entries`.
  /// With duplicates of one episode the first one in `entries` wins (the database lists the newest first).
  /// Whether the file still exists on disk is up to the caller (filter `entries` beforehand).
  public static func find<Meta>(after position: EpisodePosition,
                                inShow groupID: Int,
                                among entries: [DownloadedFileInfo<Meta>]) -> DownloadedFileInfo<Meta>?
  where Meta: Codable & Equatable & DownloadGroupingMeta {
    var best: (entry: DownloadedFileInfo<Meta>, position: EpisodePosition)?
    for entry in entries where entry.metadata.groupID == groupID {
      guard let candidate = entry.metadata.episodePosition, candidate > position else { continue }
      if let current = best, current.position <= candidate { continue }
      best = (entry, candidate)
    }
    return best?.entry
  }

  /// The downloaded copy of exactly `position` of show `groupID`, if any.
  public static func entry<Meta>(at position: EpisodePosition,
                                 inShow groupID: Int,
                                 among entries: [DownloadedFileInfo<Meta>]) -> DownloadedFileInfo<Meta>?
  where Meta: Codable & Equatable & DownloadGroupingMeta {
    entries.first { $0.metadata.groupID == groupID && $0.metadata.episodePosition == position }
  }
}
