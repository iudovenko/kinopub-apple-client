import Foundation

public struct EpisodeRef: Hashable, Sendable, Codable {
  public let season: Int
  public let episode: Int
  public init(season: Int, episode: Int) {
    self.season = season
    self.episode = episode
  }
}

public struct NewEpisodesSummary: Hashable, Sendable, Codable {
  public let showId: Int
  /// Episodes after the furthest watched one that are not watched.
  public let unwatched: Int
  public let next: EpisodeRef
  /// The show was updated after the user last watched it.
  public var isFresh: Bool
}

public enum NewEpisodesResolver {

  private struct Flat {
    let ref: EpisodeRef
    let watched: Bool
    let inProgress: Bool
  }

  private static func flatten(_ watch: WatchData) -> [Flat] {
    (watch.item.seasons ?? [])
      .sorted { $0.number < $1.number }
      .flatMap { season in
        season.episodes.sorted { $0.number < $1.number }.map {
          Flat(ref: EpisodeRef(season: season.number, episode: $0.number), watched: $0.status == 1,
               inProgress: $0.status != 1 && $0.time > 0)
        }
      }
  }

  /// Episodes after the furthest watched one; nil when nothing was watched (not "their" show) or nothing is left.
  public static func summary(showId: Int, watch: WatchData) -> NewEpisodesSummary? {
    let flat = flatten(watch)
    guard let furthest = flat.lastIndex(where: { $0.watched || $0.inProgress }) else { return nil }
    let start = flat[furthest].inProgress ? furthest : furthest + 1
    let rest = flat[start...].filter { !$0.watched }
    guard let first = rest.first else { return nil }
    return NewEpisodesSummary(showId: showId, unwatched: rest.count, next: first.ref, isFresh: false)
  }

  /// The episode that follows (season, episode) when that one is finished; nil at the end of the show.
  public static func episode(after season: Int, _ episode: Int, in watch: WatchData) -> EpisodeRef? {
    let flat = flatten(watch)
    guard let index = flat.firstIndex(where: { $0.ref == EpisodeRef(season: season, episode: episode) }),
          index + 1 < flat.count else { return nil }
    return flat[index + 1].ref
  }

  /// A show the user watches, not one opened once: in the recent history with an episode finished, or a few episodes
  /// finished some time ago.
  public static func isOwn(watched: Int, inHistory: Bool) -> Bool {
    watched >= (inHistory ? 1 : 3)
  }

  /// Something came out since: after the last view, or in the last 30 days when the last view is too old to be known.
  public static func hasNews(updatedAt: Int?, lastSeen: Int?, now: Date) -> Bool {
    guard let updatedAt else { return false }
    if let lastSeen { return updatedAt > lastSeen }
    return TimeInterval(updatedAt) > now.timeIntervalSince1970 - 30 * 24 * 3600
  }

  /// The show was updated after the user last watched it.
  public static func isFresh(updatedAt: Int?, lastSeen: Int?) -> Bool {
    guard let updatedAt, let lastSeen else { return false }
    return updatedAt > lastSeen
  }
}

/// Shows the user removed from «Новые серии». Permanent until a manual reset: a dropped show keeps getting new
/// episodes, so anything that brought it back on its own would return it every week. Local only; the store is the
/// same class as the «Продолжить» one but with its own key, so the two shelves stay independent.
public enum NewEpisodesHidden {
  public static let key = "newEpisodesHidden.v1"

  public static func store(_ defaults: UserDefaults = .standard) -> ContinueHiddenStore {
    UserDefaultsContinueHiddenStore(defaults: defaults, key: key)
  }

  public static func mark(now: Date) -> ContinueHiddenMark {
    ContinueHiddenMark(lastSeen: nil, time: nil, season: nil, episode: nil, hiddenAt: now)
  }

  /// Drops hidden ids (order kept) and then takes `max`, so hidden shows do not use up candidate slots.
  public static func candidates(order: [Int], hidden: Set<Int>, max: Int) -> [Int] {
    Array(order.filter { !hidden.contains($0) }.prefix(max))
  }
}
