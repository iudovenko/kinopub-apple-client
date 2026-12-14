import Foundation

/// The "All / Movies / Series" switch of the Main recommendations shelf.
public enum ContentKind: String, CaseIterable, Sendable {
  case all, movies, series
}

public extension MediaType {
  var kind: ContentKind {
    switch self {
    case .movie, .documovie, .threeD, .concert: return .movies
    case .serial, .docuserial, .tvshow: return .series
    }
  }
}

public enum MainShelfFilter {

  /// Every shelf's items without duplicates (shelf order kept), narrowed to `kind`. An unknown `type` only
  /// shows up under `.all`.
  public static func items(from shelves: [[MediaItem]], kind: ContentKind, limit: Int = 20) -> [MediaItem] {
    var seen = Set<Int>()
    var result: [MediaItem] = []
    for item in shelves.joined() where seen.insert(item.id).inserted {
      if kind != .all {
        guard let type = MediaType(rawValue: item.type), type.kind == kind else { continue }
      }
      result.append(item)
      if result.count >= limit { break }
    }
    return result
  }

  /// Too thin for a shelf: one more query by type is worth making.
  public static func needsTopUp(_ items: [MediaItem], kind: ContentKind) -> Bool {
    kind != .all && items.count < Recommendations.minShelfCount
  }
}

public extension MediaType {
  /// The type a "Movies" / "Series" top-up query uses.
  static func forcedType(for kind: ContentKind) -> MediaType? {
    switch kind {
    case .all: return nil
    case .movies: return .movie
    case .series: return .serial
    }
  }
}
