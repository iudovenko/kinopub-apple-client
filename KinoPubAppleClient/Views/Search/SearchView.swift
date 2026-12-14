//
//  SearchView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Display style of the Search results, persisted with `@AppStorage`.
enum SearchLayout: String {
  case list
  case grid
}

/// Search / Discover tab: a persistent filter bar under the search field; below it the Discover shelves
/// (nothing chosen), a filtered catalog (filters without a query) or search results (typed query).
struct SearchView: View {

  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  @Environment(\.appContext) var appContext
  @Environment(\.horizontalSizeClass) private var sizeClass

  @StateObject private var model: SearchModel
  /// `-searchLayout grid|list` launch argument overrides it (DEBUG sessions).
  @AppStorage("searchLayout") private var layout: SearchLayout = .list
  @State private var searchPresented = false
  @State private var pickFailed = false
  /// Bumped on pull-to-refresh of the feed so the shelves reload.
  @State private var feedReloadToken = 0

  init(model: @autoclosure @escaping () -> SearchModel) {
    _model = StateObject(wrappedValue: model())
  }

  var body: some View {
    NavigationStack(path: $navigationState.searchRoutes) {
      Group {
        if model.mode == .feed {
          feed
        } else {
          resultsView
        }
      }
      .safeAreaBar(edge: .top, spacing: 0) {
        CatalogFilterBar(filter: $model.filter, genres: model.genres, countries: model.countries,
                         hasQuery: model.mode == .search)
      }
      .background(Color.KinoPub.background)
      .navigationTitle("Search_Title")
      .searchable(text: $model.query, isPresented: $searchPresented, prompt: Text("Search_Prompt"))
      .searchSuggestions { suggestions }
      .onSubmit(of: .search) { model.commitQuery() }
      .toolbar { toolbar }
      .sensoryFeedback(.selection, trigger: model.filter)
      .task { await model.loadFacets() }
      .alert("Search_Random_Nothing", isPresented: $pickFailed) {
        Button("Filter_Done", role: .cancel) {}
      }
      .navigationDestination(for: SearchRoutes.self) { destination(for: $0) }
      // Remember the query once a result is actually opened (keeps the link's own tap highlight intact).
      .onChange(of: navigationState.searchRoutes) { _, routes in
        if case .details = routes.last { model.commitQuery() }
      }
      .standardPosterContextActions(contentService: appContext.contentService) { item in
        navigationState.searchRoutes.append(.details(item))
      }
      .handleError(state: $errorHandler.state)
    }
  }

  // MARK: Toolbar

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Button {
        Task {
          do {
            if let item = try await model.randomPick() {
              navigationState.searchRoutes.append(.details(item))
            } else {
              pickFailed = true
            }
          } catch {
            errorHandler.setError(error)
          }
        }
      } label: {
        Label("Search_Random", systemImage: "dice")
      }
      .disabled(model.isPicking)
    }
    if model.mode != .feed {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          layout = layout == .grid ? .list : .grid
        } label: {
          Label(layout == .grid ? "Search_Layout_List" : "Search_Layout_Grid",
                systemImage: layout == .grid ? "list.bullet" : "square.grid.2x2")
        }
      }
    }
  }

  // MARK: Suggestions

  @ViewBuilder
  private var suggestions: some View {
    ForEach(model.genreSuggestions) { genre in
      Button {
        model.apply(genre: genre)
        searchPresented = false
      } label: {
        Label { Text("Search_Suggest_Genre \(genre.title)") } icon: { Image(systemName: "theatermasks") }
      }
    }
    ForEach(model.countrySuggestions, id: \.id) { country in
      Button {
        model.apply(country: country)
        searchPresented = false
      } label: {
        Label { Text("Search_Suggest_Country \(country.title)") } icon: { Image(systemName: "globe") }
      }
    }
    ForEach(model.collectionSuggestions) { collection in
      Button {
        model.commitQuery()
        navigationState.searchRoutes.append(.collection(collection))
      } label: {
        Label { Text("Search_Suggest_Collection \(collection.title)") } icon: { Image(systemName: "rectangle.stack") }
      }
    }
    ForEach(model.recentSuggestions, id: \.self) { suggestion in
      Label(suggestion, systemImage: "clock.arrow.circlepath")
        .searchCompletion(suggestion)
    }
  }

  // MARK: Feed

  private var feed: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 8) {
        RecentSearchesView(model: model)
        // Personalised first; computed once per session (see `RecommendationsStore`).
        RecommendationShelvesView(placement: .search, content: appContext.contentService) { SearchRoutes.details($0) }
        ItemsShelfView(title: "Shelf_Fresh", shortcut: .fresh, content: appContext.contentService,
                       reloadToken: feedReloadToken)
        ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, content: appContext.contentService,
                       reloadToken: feedReloadToken)
        CollectionsShelfView(content: appContext.contentService, reloadToken: feedReloadToken)
        GenresShelfView(content: appContext.contentService)
      }
      .padding(.vertical, 8)
    }
    .scrollDismissesKeyboard(.interactively)
    .refreshable {
      feedReloadToken += 1
      // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
      let content = appContext.contentService
      Task { await RecommendationsStore.shared.refresh(content: content) }
    }
  }

  // MARK: Results

  @ViewBuilder
  private var resultsView: some View {
    switch model.phase {
    case .failed:
      ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { model.restart() }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.restart() }
    case .loading, .loaded:
      if model.phase == .loaded && model.visible.isEmpty {
        noResultsView
      } else if layout == .grid {
        resultsGrid
      } else {
        resultsList
      }
    }
  }

  private var isLoading: Bool { model.phase == .loading }

  private var resultsList: some View {
    List {
      Section {
        ForEach(model.visible) { item in
          NavigationLink(value: SearchRoutes.details(item)) {
            SearchResultRow(item: item)
          }
          .listRowBackground(Color.clear)
          .onAppear { model.loadMore(after: item) }
        }
        if model.hasMore && !isLoading {
          loadingFooter
            .listRowBackground(Color.clear)
        }
      } header: {
        summary
      }
    }
    .listStyle(.plain)
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  private var gridColumns: [GridItem] {
    [GridItem(.adaptive(minimum: sizeClass == .compact ? 110 : 150), spacing: 16, alignment: .top)]
  }

  private var resultsGrid: some View {
    ScrollView {
      summary
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
      LazyVGrid(columns: gridColumns, spacing: 22) {
        ForEach(model.visible) { item in
          NavigationLink(value: SearchRoutes.details(item)) {
            ContentItemView(mediaItem: item)
          }
          .buttonStyle(.plain)
          .onAppear { model.loadMore(after: item) }
        }
      }
      .padding(16)
      if model.hasMore && !isLoading {
        loadingFooter
      }
    }
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  private var loadingFooter: some View {
    ProgressView()
      .frame(maxWidth: .infinity)
      .padding(.vertical, 16)
  }

  /// "Found: 120 · By rating · Filters: 3"
  @ViewBuilder
  private var summary: some View {
    if !isLoading {
      HStack(spacing: 6) {
        countText
        separator
        Text(model.filter.sort.title(hasQuery: model.mode == .search))
        if model.filter.activeCount > 0 {
          separator
          Text("Search_ActiveFilters \(model.filter.activeCount)")
        }
      }
      .font(.footnote)
      .foregroundStyle(Color.KinoPub.subtitle)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .textCase(nil)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
    }
  }

  private var separator: some View {
    Text(verbatim: "·").accessibilityHidden(true)
  }

  private var countText: Text {
    if let total = model.serverTotal {
      return Text("Filter_Results \(total)")
    } else if model.hasMore {
      return Text("Search_FoundMore \(model.visible.count)")
    } else {
      return Text("Filter_Results \(model.visible.count)")
    }
  }

  private var noResultsView: some View {
    ContentUnavailableView {
      Label("Search_NoResults", systemImage: "magnifyingglass")
    } description: {
      Text(model.filter.isActive ? "Filter_NoMatches" : "Search_NoResults_Hint")
    } actions: {
      if model.hasMore {
        Button("Search_LoadMore") { model.loadMoreManually() }
          .buttonStyle(.borderedProminent)
          .tint(Color.KinoPub.accent)
      }
      if !model.filter.isDefault {
        Button("Filter_Reset") { model.resetFilter() }
          .buttonStyle(.bordered)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: Navigation

  @ViewBuilder
  private func destination(for route: SearchRoutes) -> some View {
    switch route {
    case .details(let item):
      MediaItemView(model: MediaItemModel(mediaItemId: item.id,
                                          itemsService: appContext.contentService,
                                          downloadManager: appContext.downloadManager,
                                          linkProvider: SearchRoutesLinkProvider(),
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
      SeasonsView(model: SeasonsModel(seasons: seasons, linkProvider: SearchRoutesLinkProvider()))
    case .season(let season):
      SeasonView(model: SeasonModel(season: season, linkProvider: SearchRoutesLinkProvider()))
    case .collections:
      CollectionsView(model: CollectionsModel(content: appContext.contentService))
    case .collection(let collection):
      CollectionDetailView(collection: collection, content: appContext.contentService)
    case .genre(let title, let ids):
      GenreItemsView(title: title, genreIds: ids, content: appContext.contentService)
    }
  }
}

/// Recent queries as chips, with a "clear" action.
private struct RecentSearchesView: View {
  @ObservedObject var model: SearchModel

  var body: some View {
    if !model.recents.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          ShelfHeader(title: "Search_Recent")
          Spacer()
          Button("Search_Clear") { model.clearRecents() }
            .font(.subheadline)
            .padding(.horizontal, 16)
        }
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(model.recents, id: \.self) { recent in
              Button { model.select(recent: recent) } label: {
                Text(recent)
                  .font(.subheadline)
                  .foregroundStyle(Color.KinoPub.text)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 8)
                  .background(.regularMaterial, in: Capsule())
              }
              .buttonStyle(.plain)
              .contextMenu {
                Button("Search_Remove", role: .destructive) { model.removeRecent(recent) }
              }
            }
          }
          .padding(.horizontal, 16)
        }
      }
      .padding(.bottom, 12)
    }
  }
}
