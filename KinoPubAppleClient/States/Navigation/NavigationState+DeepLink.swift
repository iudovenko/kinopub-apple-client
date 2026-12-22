//
//  NavigationState+DeepLink.swift
//  KinoPubAppleClient
//
//  Where a title opens or starts playing from outside a screen: a «Продолжить» card, a `kinopub://` link (the
//  Apple TV Top Shelf, Spotlight later). One path on every platform.
//

import Foundation
import KinoPubBackend
import KinoPubKit

/// DEBUG `-openURL kinopub://…`: the same path a link takes, for UI tests. (`XCUIApplication.open` relaunches the app
/// without its launch arguments — the fixtures and the read-only guard would be gone.)
enum DeepLinkLaunch {
  static var url: URL? {
#if DEBUG
    UserDefaults.standard.string(forKey: "openURL").flatMap(URL.init(string:))
#else
    nil
#endif
  }
}

extension NavigationState {
  /// A «Продолжить» card, a «Все» row or the TV hero: the title's episode (or movie) where it stopped.
  func play(_ item: ContinueItem, content: VideoContentService) async {
    await play(id: item.id, episode: item.episode, content: content)
  }

  /// Plays a title (an episode of it with `episode`) where it stopped; falls back to its page when the details or
  /// the episode cannot be had.
  func play(id: Int, episode: EpisodeKey?, content: VideoContentService) async {
    guard player == nil else { return }
    var loaded: MediaItem?
    for attempt in 1...2 where loaded == nil {
      loaded = await ContinueDetailsCache.shared.details(for: id, content: content)
      if loaded == nil, attempt < 2 { try? await Task.sleep(for: .seconds(1)) }
      if Task.isCancelled { return }
    }
    guard let loaded else {
      mainRoutes.append(.detailsById(id))
      return
    }
    if let episode {
      guard let target = ContinueTarget.episode(in: loaded, key: episode) else {
        mainRoutes.append(.details(loaded))
        return
      }
      player = PlayerPresentation(item: target, watchMode: .media)
    } else {
      player = PlayerPresentation(item: loaded, watchMode: .media)
    }
  }

  /// A `kinopub://` link: on Home, over whatever was open.
  func open(_ link: DeepLink, content: VideoContentService) async {
    player = nil
    selectedTab = .main
    switch link {
    case let .item(id, focusEpisodes):
      mainRoutes = [focusEpisodes ? .episodes(id) : .detailsById(id)]
    case let .play(id, season, episode):
      mainRoutes = []
      let key = season.flatMap { season in episode.map { EpisodeKey(season: season, episode: $0) } }
      await play(id: id, episode: key, content: content)
    }
  }
}
