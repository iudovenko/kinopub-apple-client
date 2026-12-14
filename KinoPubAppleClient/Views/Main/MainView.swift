//
//  MainView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MainView: View {
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  @Environment(\.appContext) var appContext
  
  @StateObject private var catalog: MediaCatalog
  /// Bumped on pull-to-refresh so the "Continue watching" row reloads too.
  @State private var continueReloadToken = 0
  @State private var showFilterPicker: Bool = false
  
  init(catalog: @autoclosure @escaping () -> MediaCatalog) {
    _catalog = StateObject(wrappedValue: catalog())
  }
  
  var toolbarItemPlacement: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#elseif os(macOS)
    .navigation
#endif
  }
  
  var body: some View {
    NavigationStack(path: $navigationState.mainRoutes) {
      VStack {
        if catalog.loadFailed {
          failedView
        } else if catalog.filter.isActive && catalog.filteredItems.isEmpty && !catalog.items.contains(where: { $0.skeleton ?? false }) {
          noMatchesView
        } else {
          catalogView
        }
      }
      .navigationTitle(catalog.title.localized)
      .toolbar {
        ToolbarItem(placement: toolbarItemPlacement) {
          Menu {
            Picker("Menu_ContentType", selection: $catalog.contentType) {
              ForEach(MediaType.allCases) { type in
                Text(type.title.localized).tag(type)
              }
            }
            .pickerStyle(.inline)
            Picker("Menu_Sort", selection: $catalog.shortcut) {
              ForEach(MediaShortcut.allCases) { shortcut in
                Text(shortcut.title.localized).tag(shortcut)
              }
            }
            .pickerStyle(.inline)
          } label: {
            Label("A11y_SortAndType", systemImage: "arrow.up.arrow.down")
          }
        }
        
        ToolbarItem(placement: toolbarItemPlacement) {
          Button {
            showFilterPicker = true
          } label: {
            Label("A11y_Filter", systemImage: catalog.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
          }
        }
      }
      .background(Color.KinoPub.background)
      .sheet(isPresented: $showFilterPicker, content: {
        FilterView(filter: $catalog.filter,
                   genres: catalog.availableGenres,
                   resultCount: catalog.filteredItems.count)
          .presentationDetents([.medium, .large])
      })
      .navigationDestination(for: MainRoutes.self) { route in
        switch route {
        case .details(let item):
          MediaItemView(model: MediaItemModel(mediaItemId: item.id,
                                              itemsService: appContext.contentService,
                                              downloadManager: appContext.downloadManager,
                                              linkProvider: MainRoutesLinkProvider(),
                                              errorHandler: errorHandler,
                                              downloadedFilesDatabase: appContext.downloadedFilesDatabase))
        case .detailsById(let id):
          MediaItemView(model: MediaItemModel(mediaItemId: id,
                                              itemsService: appContext.contentService,
                                              downloadManager: appContext.downloadManager,
                                              linkProvider: MainRoutesLinkProvider(),
                                              errorHandler: errorHandler,
                                              downloadedFilesDatabase: appContext.downloadedFilesDatabase))
        case .player(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .media,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .trailerPlayer(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .trailer,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .seasons(let seasons):
          SeasonsView(model: SeasonsModel(seasons: seasons, linkProvider: MainRoutesLinkProvider()))
        case .season(let season):
          SeasonView(model: SeasonModel(season: season, linkProvider: MainRoutesLinkProvider()))
        }
      }
      .handleError(state: $errorHandler.state)
      .task {
        await catalog.fetchItems()
      }
    }
  }
  
  var catalogView: some View {
    ContentItemsListView(items: Binding(get: { catalog.filteredItems }, set: { _ in }),
                         onLoadMoreContent: { item in
      catalog.loadMoreContent(after: item)
    }, onRefresh: {
      continueReloadToken += 1
      await catalog.refresh()
      // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
      let content = appContext.contentService
      Task { @MainActor in await RecommendationsStore.shared.refresh(content: content) }
    }, navigationLinkProvider: { item in
      MainRoutesLinkProvider().link(for: item)
    }, header: {
      // Scrolls away with the posters, so it does not take a fixed strip of the screen.
      if !catalog.filter.isActive {
        ContinueWatchingView(content: appContext.contentService,
                             actions: appContext.actionsService,
                             reloadToken: continueReloadToken) { item in
          // The details screen loads the title by id itself, so no pre-fetch (and no silent wait) is needed.
          navigationState.mainRoutes.append(.detailsById(item.id))
        }
        // "You might like": one shelf from the shared session cache, no extra requests.
        RecommendationShelvesView(placement: .main, content: appContext.contentService) { MainRoutes.details($0) }
      }
    })
    .standardPosterContextActions(contentService: appContext.contentService) { item in
      navigationState.mainRoutes.append(.details(item))
    }
  }
  
  var failedView: some View {
    ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { catalog.refresh() }
      .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in catalog.refresh() }
  }

  var noMatchesView: some View {
    ContentUnavailableView {
      Label("Filter_NoMatches", systemImage: "line.3.horizontal.decrease.circle")
    } actions: {
      Button("Filter_Reset") { catalog.filter = MediaFilter() }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
  }
}

struct MainView_Previews: PreviewProvider {
  @StateObject static var navState = NavigationState()
  
  static var previews: some View {
    MainView(catalog: MediaCatalog(itemsService: VideoContentServiceMock(), authState: AuthState(authService: AuthorizationServiceMock(), accessTokenService: AccessTokenServiceMock()), errorHandler: ErrorHandler()))
      .environmentObject(navState)
  }
}
