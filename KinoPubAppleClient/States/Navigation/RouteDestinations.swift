//
//  RouteDestinations.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend

/// Destinations shared by the tab navigation stacks: the title page and the player.
@MainActor
enum RouteDestinations {

  static func mediaItem(id: Int,
                        appContext: AppContextProtocol,
                        errorHandler: ErrorHandler,
                        focusEpisodes: Bool = false) -> MediaItemView {
    MediaItemView(focusEpisodes: focusEpisodes, model: MediaItemModel(mediaItemId: id,
                                        itemsService: appContext.contentService,
                                        downloadManager: appContext.downloadManager,
                                        errorHandler: errorHandler,
                                        downloadedFilesDatabase: appContext.downloadedFilesDatabase))
  }

  static func player(_ item: any PlayableItem, watchMode: WatchMode, shuffle: Bool = false,
                     appContext: AppContextProtocol) -> PlayerView {
    // Built inside the autoclosure, i.e. once, by `PlayerView`'s `@StateObject`. Built here, every redraw of the
    // screen under the player (about once a second while it plays) made a new manager whose AVPlayer loaded the
    // stream and joined AirPlay; one of them retrying a failed load took AirPlay over and paused the real player.
    PlayerView(manager: {
      let manager = PlayerManager(playItem: item,
                                  watchMode: watchMode,
                                  downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                  actionsService: appContext.actionsService)
      manager.shuffle = shuffle
      return manager
    }())
  }

  /// Destination of a pushed `.player` / `.trailerPlayer` route. On iOS players are opened with `PlayerLink`
  /// (full screen cover) and a pushed route is diverted by `NavigationState`, so nothing is built here: a second
  /// `PlayerManager` would start playing behind the cover.
  @ViewBuilder
  static func pushedPlayer(_ item: any PlayableItem, watchMode: WatchMode, appContext: AppContextProtocol) -> some View {
#if os(iOS)
    EmptyView()
#else
    player(item, watchMode: watchMode, appContext: appContext)
#endif
  }
}

extension View {
  /// Registers every `AppRoute` destination; replaces the per-tab copies of the same `switch`.
  func appRouteDestinations(appContext: AppContextProtocol, errorHandler: ErrorHandler) -> some View {
    navigationDestination(for: AppRoute.self) { route in
      switch route {
      case .details(let item):
        RouteDestinations.mediaItem(id: item.id, appContext: appContext, errorHandler: errorHandler)
      case .detailsById(let id):
        RouteDestinations.mediaItem(id: id, appContext: appContext, errorHandler: errorHandler)
      case .episodes(let id):
        RouteDestinations.mediaItem(id: id, appContext: appContext, errorHandler: errorHandler, focusEpisodes: true)
      case .player(let target):
        RouteDestinations.pushedPlayer(target.item, watchMode: .media, appContext: appContext)
      case .trailerPlayer(let target):
        RouteDestinations.pushedPlayer(target.item, watchMode: .trailer, appContext: appContext)
      case .collections:
        CollectionsView(model: CollectionsModel(content: appContext.contentService))
      case .collection(let collection):
        CollectionDetailView(collection: collection, content: appContext.contentService)
      case .genre(let title, let ids):
        GenreItemsView(title: title, genreIds: ids, content: appContext.contentService)
      case .shelf(let shortcut):
        ShelfListView(shortcut: shortcut, content: appContext.contentService)
      case .genres:
        GenresListView()
      case .recommendations:
        RecommendationsListView()
      case .newEpisodes:
        NewEpisodesListView()
      case .continueAll:
        ContinueAllView()
      case .history:
        HistoryView()
      case .person(let query):
        PersonFilmographyView(query: query, content: appContext.contentService)
      }
    }
  }
}
