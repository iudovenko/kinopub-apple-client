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
                        linkProvider: NavigationLinkProvider,
                        appContext: AppContextProtocol,
                        errorHandler: ErrorHandler) -> MediaItemView {
    MediaItemView(model: MediaItemModel(mediaItemId: id,
                                        itemsService: appContext.contentService,
                                        downloadManager: appContext.downloadManager,
                                        linkProvider: linkProvider,
                                        errorHandler: errorHandler,
                                        downloadedFilesDatabase: appContext.downloadedFilesDatabase))
  }

  static func player(_ item: any PlayableItem, watchMode: WatchMode, appContext: AppContextProtocol) -> PlayerView {
    PlayerView(manager: PlayerManager(playItem: item,
                                      watchMode: watchMode,
                                      downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                      actionsService: appContext.actionsService))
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
