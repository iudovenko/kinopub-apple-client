//
//  RouteDestinations.swift
//  KinoPubAppleClient
//

import KinoPubUI
import SwiftUI
import KinoPubBackend

/// Destinations shared by the tab navigation stacks: the title page and the player.
@MainActor
enum RouteDestinations {

  static func mediaItem(id: Int,
                        preview: MediaItem? = nil,
                        appContext: AppContextProtocol,
                        errorHandler: ErrorHandler,
                        focusEpisodes: Bool = false) -> MediaItemView {
    MediaItemView(focusEpisodes: focusEpisodes, model: MediaItemModel(mediaItemId: id,
                                        itemsService: appContext.contentService,
                                        downloadManager: appContext.downloadManager,
                                        errorHandler: errorHandler,
                                        downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                        preview: preview ?? ContinueDetailsCache.shared.item(for: id)))
  }

  static func player(_ item: any PlayableItem, watchMode: WatchMode, shuffle: Bool = false,
                     start: PlaybackStart = .resume, appContext: AppContextProtocol) -> PlayerView {
    // Built inside the autoclosure, i.e. once, by `PlayerView`'s `@StateObject`. Built here, every redraw of the
    // screen under the player (about once a second while it plays) made a new manager whose AVPlayer loaded the
    // stream and joined AirPlay; one of them retrying a failed load took AirPlay over and paused the real player.
    PlayerView(manager: {
      let manager = PlayerManager(playItem: item,
                                  watchMode: watchMode,
                                  downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                  actionsService: appContext.actionsService)
      manager.shuffle = shuffle
      manager.startIntent = start
      return manager
    }())
  }

  /// Destination of a pushed `.player` / `.trailerPlayer` route. Players are opened with `PlayerLink` and a pushed
  /// route is diverted by `NavigationState`, so nothing is built here: a second `PlayerManager` would start playing
  /// behind the presented one.
  static func pushedPlayer(_ item: any PlayableItem, watchMode: WatchMode, appContext: AppContextProtocol) -> some View {
    EmptyView()
  }
}

extension View {
  /// Registers every `AppRoute` destination; replaces the per-tab copies of the same `switch`.
  /// `home`: Home's models, given to the pushed «Все» screens on the destination itself. On the Mac (a stack in a
  /// split view's detail) a destination did not inherit them from above the stack: «Продолжить › Все» was empty.
  func appRouteDestinations(appContext: AppContextProtocol, errorHandler: ErrorHandler,
                            home: HomeDestinationModels? = nil) -> some View {
    modifier(AppRouteDestinations(appContext: appContext, errorHandler: errorHandler, home: home))
  }
}

private struct AppRouteDestinations: ViewModifier {
  let appContext: AppContextProtocol
  let errorHandler: ErrorHandler
  let home: HomeDestinationModels?
  @Environment(\.chromeMetrics) private var metrics
  @Namespace private var namespace
  @State private var origin = ZoomOrigin()

  private var zoom: Namespace.ID? { metrics.opensWithZoom ? namespace : nil }

  func body(content: Content) -> some View {
    content
      .measuresPage()
      .environment(\.zoomOrigin, origin)
      .environment(\.zoomNamespace, zoom)
      .navigationDestination(for: AppRoute.self) { route in
        destination(route)
          .homeModels(home)
          .measuresPage()
          .environment(\.zoomOrigin, origin)
          .environment(\.zoomNamespace, zoom)
      }
  }

  @ViewBuilder
  private func destination(_ route: AppRoute) -> some View {
    let page = appRouteDestination(route, appContext: appContext, errorHandler: errorHandler)
    switch route {
    case .details(let item): page.opened(.title(item.id), from: origin, in: zoom)
    // A TV pushes these as usual.
    case .detailsById(let id) where !metrics.isFocusDriven: page.opened(.title(id), from: origin, in: zoom)
    case .collection(let collection) where !metrics.isFocusDriven: page.opened(.collection(collection.id), from: origin, in: zoom)
    default: page
    }
  }
}

/// Home's shared state for the screens pushed from it.
struct HomeDestinationModels {
  let continueModel: ContinueWatchingModel
  let newEpisodesModel: NewEpisodesModel
}

private extension View {
  @ViewBuilder
  func homeModels(_ home: HomeDestinationModels?) -> some View {
    if let home {
      environment(home.continueModel)
        .environment(home.newEpisodesModel)
    } else {
      self
    }
  }
}

@MainActor @ViewBuilder
private func appRouteDestination(_ route: AppRoute, appContext: AppContextProtocol, errorHandler: ErrorHandler) -> some View {
      switch route {
      case .details(let item):
        RouteDestinations.mediaItem(id: item.id, preview: item, appContext: appContext, errorHandler: errorHandler)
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
