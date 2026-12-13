//
//  SearchView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Search / Discover tab: a feed of independent shelves before typing, Kinopoisk-style results while typing.
struct SearchView: View {

  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  @Environment(\.appContext) var appContext

  @StateObject private var model: SearchModel
  @State private var showFilter = false

  init(model: @autoclosure @escaping () -> SearchModel) {
    _model = StateObject(wrappedValue: model())
  }

  var body: some View {
    NavigationStack(path: $navigationState.searchRoutes) {
      Group {
        if model.isSearching {
          resultsView
        } else {
          feed
        }
      }
      .background(Color.KinoPub.background)
      .navigationTitle("Search_Title")
      .searchable(text: $model.query, prompt: Text("Search_Prompt"))
      .searchScopes($model.scope) {
        Text("Search_Scope_All").tag(MediaType?.none)
        ForEach(MediaType.allCases) { type in
          Text(LocalizedStringKey(type.title)).tag(MediaType?.some(type))
        }
      }
      .searchSuggestions {
        ForEach(model.suggestions, id: \.self) { suggestion in
          Label(suggestion, systemImage: "clock.arrow.circlepath")
            .searchCompletion(suggestion)
        }
      }
      .onSubmit(of: .search) { model.commitQuery() }
      .toolbar {
        if model.isSearching {
          ToolbarItem(placement: .topBarTrailing) {
            Button {
              showFilter = true
            } label: {
              Label("A11y_Filter", systemImage: model.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
          }
        }
      }
      .sheet(isPresented: $showFilter) {
        FilterView(filter: $model.filter, genres: model.availableGenres, resultCount: model.filteredResults.count)
          .presentationDetents([.medium, .large])
      }
      .navigationDestination(for: SearchRoutes.self) { destination(for: $0) }
      // Remember the query once a result is actually opened (keeps the link's own tap highlight intact).
      .onChange(of: navigationState.searchRoutes) { _, routes in
        if case .details = routes.last { model.commitQuery() }
      }
      .handleError(state: $errorHandler.state)
    }
  }

  // MARK: Feed

  private var feed: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 8) {
        RecentSearchesView(model: model)
        ItemsShelfView(title: "Shelf_Fresh", shortcut: .fresh, content: appContext.contentService)
        ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, content: appContext.contentService)
        CollectionsShelfView(content: appContext.contentService)
        GenresShelfView(content: appContext.contentService)
        SimilarShelfView(content: appContext.contentService)
      }
      .padding(.vertical, 8)
    }
    .scrollDismissesKeyboard(.interactively)
  }

  // MARK: Results

  @ViewBuilder
  private var resultsView: some View {
    switch model.phase {
    case .failed:
      ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { model.restart() }
        .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.restart() }
    case .loading:
      List {
        ForEach(MediaItem.skeletonMock()) { item in
          SearchResultRow(item: item)
            .listRowBackground(Color.clear)
        }
      }
      .listStyle(.plain)
      .allowsHitTesting(false)
    case .loaded:
      if model.filteredResults.isEmpty {
        noResultsView
      } else {
        resultsList
      }
    }
  }

  private var resultsList: some View {
    List(model.filteredResults) { item in
      NavigationLink(value: SearchRoutes.details(item)) {
        SearchResultRow(item: item)
      }
      .listRowBackground(Color.clear)
      .onAppear { model.loadMore(after: item) }
    }
    .listStyle(.plain)
    .scrollDismissesKeyboard(.interactively)
  }

  private var noResultsView: some View {
    ContentUnavailableView {
      Label("Search_NoResults", systemImage: "magnifyingglass")
    } description: {
      Text(model.filter.isActive ? "Filter_NoMatches" : "Search_NoResults_Hint")
    } actions: {
      if model.filter.isActive {
        Button("Filter_Reset") { model.filter = MediaFilter() }
          .buttonStyle(.bordered)
      }
    }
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
