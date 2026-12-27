//
//  ContinueWatchMarkPolicy.swift
//  KinoPubBackend
//

import Foundation

/// The history row already carries the position and the length of the last episode, so asking the server for the
/// watch mark (one slow request per show) only matters when the episode may be finished and the card should point at
/// the next one.
public enum ContinueWatchMarkPolicy {
  public static let threshold = WatchedThreshold.movieFraction

  public static func needsCheck(_ entry: HistoryEntry) -> Bool {
    guard let time = entry.time, let duration = entry.media?.duration, duration > 0 else { return true }
    return time / duration >= threshold
  }
}
