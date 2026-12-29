//
//  ContinueMovies.swift
//  KinoPubBackend
//

import Foundation

/// Merges the server's "started movies" list into the «Продолжить» strip. Pure functions, no network.
public enum ContinueMovies {

  /// Movies from the server list that the strip does not show yet: server order, no duplicates, at most `limit`.
  public static func candidates(shown: Set<Int>, watching: [WatchingMovie], limit: Int) -> [WatchingMovie] {
    var seen = shown
    var result: [WatchingMovie] = []
    for movie in watching where seen.insert(movie.id).inserted {
      result.append(movie)
      if result.count == limit { break }
    }
    return result
  }

  public enum Progress: Equatable {
    /// Finished, or never really started: do not offer it.
    case drop
    /// Offer it; `fraction` is nil when the length is unknown (the card then shows no bar).
    case show(fraction: Double?)
  }

  /// Decides what to do with a movie from its watch mark. `fallback` is a deeper history entry for the same title,
  /// used for the time and duration when the watch mark has none.
  public static func progress(watch: WatchData, fallback: HistoryEntry?) -> Progress {
    let videos = watch.item.videos ?? []
    if videos.contains(where: { $0.status == 1 }) { return .drop }
    let time = videos.first?.time ?? 0
    let resume = time > 0 ? time : (fallback?.time ?? 0)
    guard resume > 0 else { return .drop }
    let duration = videos.first?.duration ?? fallback?.media?.duration
    guard let duration, duration > 0 else { return .show(fraction: nil) }
    // Closed in the credits: watched, even though the server has no mark (a movie in several parts is not judged
    // by its first part).
    if videos.count <= 1, WatchedThreshold.isWatched(position: resume, duration: duration, isMovie: true) { return .drop }
    return .show(fraction: min(max(resume / duration, 0), 1))
  }

  /// A movie history row already past the credits threshold: left off the shelf before any watch-mark request.
  public static func isFinishedInHistory(_ entry: HistoryEntry) -> Bool {
    guard !entry.isSeries, let time = entry.time else { return false }
    return WatchedThreshold.isWatched(position: time, duration: entry.media?.duration, isMovie: true)
  }

  /// A history-shaped entry for a movie that is only known from the watching list.
  public static func entry(for movie: WatchingMovie, time: Double?) -> HistoryEntry {
    HistoryEntry(time: time, counter: nil, lastSeen: nil,
                 item: .init(id: movie.id, title: movie.title, type: movie.type ?? "movie", year: nil, posters: movie.posters),
                 media: nil)
  }
}
