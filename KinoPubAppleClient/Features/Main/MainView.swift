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
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.appContext) var appContext
  
  @State private var catalogHolder: LazyModel<MediaCatalog>
  private var catalog: MediaCatalog { catalogHolder.value }
  /// Bumped on pull-to-refresh so the "Continue watching" row reloads too.
  @State private var continueReloadToken = 0
  @State private var showFilterPicker: Bool = false
  
  init(catalog: @autoclosure @escaping () -> MediaCatalog) {
    _catalogHolder = State(wrappedValue: LazyModel(catalog))
  }
  
  var toolbarItemPlacement: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#elseif os(macOS)
    .navigation
#endif
  }
  
  var body: some View {
    @Bindable var catalog = catalog
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.mainRoutes) {
      VStack {
        if catalog.loadFailed {
          failedHome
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
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .handleError(state: $errorHandler.state)
      .task {
        // Idempotent: only the first page, and only when it is not loaded yet.
        catalog.loadIfNeeded()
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
      AppRoute.details(item)
    }, header: {
      // Scrolls away with the posters, so it does not take a fixed strip of the screen.
      if !catalog.filter.isActive { shelves }
    })
    .standardPosterContextActions(contentService: appContext.contentService) { item in
      navigationState.mainRoutes.append(.details(item))
    }
  }

  /// Starts the episode (or movie) of a "Continue watching" card right away; the player resumes from the saved
  /// position. The backend is flaky, so loading the title is retried a few times (the card shows a spinner) before
  /// falling back to the title page, which would otherwise open as an empty skeleton.
  private func openContinue(_ item: ContinueItem) async {
    guard navigationState.player == nil else { return }
    var loaded: MediaItem?
    for attempt in 1...2 where loaded == nil {
      loaded = await ContinueDetailsCache.shared.details(for: item.id, content: appContext.contentService)
      if loaded == nil, attempt < 2 { try? await Task.sleep(for: .seconds(1)) }
      if Task.isCancelled { return }
    }
    guard let loaded else {
      navigationState.mainRoutes.append(.detailsById(item.id))
      return
    }
    if let key = item.episode {
      guard let episode = ContinueTarget.episode(in: loaded, key: key) else {
        navigationState.mainRoutes.append(.details(loaded))
        return
      }
      navigationState.player = PlayerPresentation(item: episode, watchMode: .media)
    } else {
      navigationState.player = PlayerPresentation(item: loaded, watchMode: .media)
    }
  }
  
  private var shelves: some View {
    MainShelvesHeader(content: appContext.contentService,
                      actions: appContext.actionsService,
                      reloadToken: continueReloadToken,
                      onContinue: { item in await openContinue(item) },
                      onChooseEpisode: { item in navigationState.mainRoutes.append(.episodes(item.id)) })
  }

  /// The catalog failed: the shelves (mostly saved on the device) stay, the error with Retry takes the catalog's place.
  var failedHome: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 12) {
        if !catalog.filter.isActive { shelves }
        failedView
          .frame(maxWidth: .infinity)
          .frame(minHeight: 280)
      }
      .padding(.vertical, 8)
    }
    .refreshable {
      continueReloadToken += 1
      catalog.reload()
    }
  }

  var failedView: some View {
    // Offline: downloaded videos still work, so offer the way there next to "Retry".
    ErrorStateView(message: network.isOnline ? (catalog.loadError.map { LocalizedStringKey($0.message) } ?? "Error_Server") : "Error_Offline",
                   secondaryTitle: network.isOnline ? nil : "Error_OpenDownloads",
                   secondaryAction: { navigationState.selectedTab = .downloads },
                   identifier: "home.error") { catalog.reload() }
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in catalog.reload() }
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
  static let navState = NavigationState()
  
  static var previews: some View {
    MainView(catalog: MediaCatalog(itemsService: VideoContentServiceMock(), authState: AuthState(authService: AuthorizationServiceMock(), accessTokenService: AccessTokenServiceMock()), errorHandler: ErrorHandler()))
      .environment(navState)
  }
}
