//
//  SidebarNavigationDetail.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

#if os(macOS)
/// The selected sidebar section: the same screens the iPad shows, each in its own navigation stack.
struct SidebarNavigationDetail: View {
  @Environment(\.appContext) var appContext
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(AuthState.self) var authState: AuthState
  @Environment(NavigationState.self) var navigationState: NavigationState

  let selection: NavigationTabs
  let downloads: DownloadsCatalog

  var body: some View {
    switch selection {
    case .main, .profile:
      MainView()
    case .search, .find:
      SearchView(model: SearchModel(content: appContext.contentService, searchField: false))
    case .tv:
      TVChannelsView(model: TVChannelsModel(content: appContext.contentService))
    case .bookmarks:
      BookmarksView(catalog: BookmarksCatalog(itemsService: appContext.contentService,
                                              authState: authState,
                                              errorHandler: errorHandler))
    case .downloads:
      DownloadsView(catalog: downloads)
    case .history:
      history
    }
  }

  private var history: some View {
    @Bindable var navigationState = navigationState
    return NavigationStack(path: $navigationState.historyRoutes) {
      HistoryView()
        .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
    }
  }
}
#endif
