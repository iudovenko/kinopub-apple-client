import Foundation

public struct EpisodeRef: Hashable, Sendable {
  public let season: Int
  public let episode: Int
  public init(season: Int, episode: Int) {
    self.season = season
    self.episode = episode
  }
}

public struct NewEpisodesSummary: Equatable, Sendable {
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

  /// The show was updated after the user last watched it.
  public static func isFresh(updatedAt: Int?, lastSeen: Int?) -> Bool {
    guard let updatedAt, let lastSeen else { return false }
    return updatedAt > lastSeen
  }
}
