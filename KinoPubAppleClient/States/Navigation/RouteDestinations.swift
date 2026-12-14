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
}
