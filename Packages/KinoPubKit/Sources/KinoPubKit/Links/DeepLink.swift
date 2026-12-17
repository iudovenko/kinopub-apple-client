//
//  DeepLink.swift
//  KinoPubKit
//
//  `kinopub://` links: open a title, or play it (an episode with `season` and `episode`). The same code builds the
//  links (Top Shelf) and reads them (the app), on every platform.
//

import Foundation

public enum DeepLink: Hashable, Sendable {
  /// The title page; `focusEpisodes` opens its episodes.
  case item(id: Int, focusEpisodes: Bool = false)
  /// Playback, resuming where it stopped; an episode when both numbers are given.
  case play(id: Int, season: Int?, episode: Int?)

  public static let scheme = "kinopub"

  public init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    // `kinopub://item/1` (host = action) and `kinopub:///item/1` (action in the path).
    var parts = components.path.split(separator: "/").map(String.init)
    if let host = components.host, !host.isEmpty { parts.insert(host, at: 0) }
    guard parts.count == 2, let id = Int(parts[1]), id > 0 else { return nil }
    let query = Dictionary((components.queryItems ?? []).compactMap { item in item.value.map { (item.name, $0) } },
                           uniquingKeysWith: { first, _ in first })
    switch parts[0].lowercased() {
    case "item":
      self = .item(id: id, focusEpisodes: query["episodes"] == "1")
    case "play":
      let season = query["season"].flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
      let episode = query["episode"].flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
      // Half an episode address is none.
      if let season, let episode {
        self = .play(id: id, season: season, episode: episode)
      } else {
        self = .play(id: id, season: nil, episode: nil)
      }
    default:
      return nil
    }
  }

  public var url: URL {
    var components = URLComponents()
    components.scheme = Self.scheme
    switch self {
    case let .item(id, focusEpisodes):
      components.host = "item"
      components.path = "/\(id)"
      if focusEpisodes { components.queryItems = [URLQueryItem(name: "episodes", value: "1")] }
    case let .play(id, season, episode):
      components.host = "play"
      components.path = "/\(id)"
      if let season, let episode {
        components.queryItems = [URLQueryItem(name: "season", value: String(season)),
                                 URLQueryItem(name: "episode", value: String(episode))]
      }
    }
    return components.url!
  }
}
