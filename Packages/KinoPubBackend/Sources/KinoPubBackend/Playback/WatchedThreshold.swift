//
//  WatchedThreshold.swift
//  KinoPubBackend
//

import Foundation

/// When a position counts as having watched the video. A movie's credits are long (often 5–10 % of it), so a movie
/// closed past 90 % is watched; an episode has the next-episode countdown and short credits, so it needs 95 %.
/// The player (`PlayerClosePolicy`, `ResumePolicy`), the Continue shelf and the watched badges all use these.
public enum WatchedThreshold {
  public static let movieFraction: Double = 0.9
  public static let episodeFraction: Double = 0.95

  public static func fraction(isMovie: Bool) -> Double {
    isMovie ? movieFraction : episodeFraction
  }

  /// `false` while the duration is unknown (nil, 0, NaN).
  public static func isWatched(position: TimeInterval, duration: TimeInterval?, isMovie: Bool) -> Bool {
    guard position.isFinite, let duration, duration.isFinite, duration > 0 else { return false }
    return position >= duration * fraction(isMovie: isMovie)
  }
}
