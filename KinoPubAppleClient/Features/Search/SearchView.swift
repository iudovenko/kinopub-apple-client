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
/// «Обзор» (shelves and the catalog, no search field) or the search tab (the field, recent queries and genres
/// before typing, then results). One search for the whole app lives in its own tab.
enum SearchRole {
  case discover
  case search
}

struct SearchView: View {
  @Environment(\.screenInset) private var screenInset

  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(AuthState.self) private var authState
  @Environment(\.appContext) var appContext
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

  @State private var modelHolder: LazyModel<SearchModel>
  private var model: SearchModel { modelHolder.value }
  /// `-searchLayout grid|list` launch argument overrides it (DEBUG sessions).
  @AppStorage("searchLayout") private var layout: SearchLayout = .grid
  @State private var searchPresented = false
  @State private var pickFailed = false
  @State private var showFilters = false
  /// A TV's tab, «Фильмы» or «Сериалы»; the same choice as in the full lists behind «Все ›».
  @AppStorage("shelfList.type") private var kindRaw: String = MediaType.movie.rawValue
  /// The focused title's art behind the page (a TV).
  @State private var focusedArt = FocusedArt()
  @State private var pageFocus = PageFocus()
  /// Bumped on pull-to-refresh of the feed so the shelves reload.
  @State private var feedReloadToken = 0

  private let role: SearchRole

  init(model: @autoclosure @escaping () -> SearchModel, role: SearchRole = .discover) {
    _modelHolder = State(wrappedValue: LazyModel(model))
    self.role = role
  }

  /// A TV's search tab: movies and series apart. It has the field itself and leaves the system's backdrop, which
  /// also lies under the keyboard.
  private var isHub: Bool { role == .search && metrics.searchSplitsKinds }

  @ViewBuilder
  private var backdrop: some View {
    if splitsKinds || metrics.showsArtHeaders {
      FocusedArtBackdrop(art: focusedArt)
    } else if !isHub {
      Color.KinoPub.background.ignoresSafeArea()
    }
  }

  /// A TV's «Обзор»: a feed per kind under full-screen banners, instead of one feed and a catalog per kind.
  private var splitsKinds: Bool { role == .discover && metrics.discoverSplitsKinds }
  /// An iPhone and an iPad: the banners and the catalogs start at the top of the screen, the kinds and the filters are
  /// in the bar over them.
  private var hasArtPages: Bool { splitsKinds && metrics.showsArtHeaders }
  private var kind: MediaType { MediaType(rawValue: kindRaw) == .serial ? .serial : .movie }

  /// A criterion picked over a kind's feed opens that kind's catalog.
  private var sheetFilter: Binding<CatalogFilter> {
    Binding {
      model.filter
    } set: { new in
      var next = new
      if splitsKinds, next.type == nil, !next.isDefault { next.type = kind }
      model.filter = next
    }
  }

  private var routes: Binding<[AppRoute]> {
    @Bindable var navigationState = navigationState
    return role == .search ? $navigationState.findRoutes : $navigationState.searchRoutes
  }

  private func open(_ route: AppRoute) {
    routes.wrappedValue.append(route)
  }

  var body: some View {
    @Bindable var model = model
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: routes) {
      Group {
        if isHub {
          SearchHubView(content: appContext.contentService, openedScreens: routes.wrappedValue.count)
        } else if role == .search, !model.isSearching {
          searchStart
        } else if model.mode == .feed {
          feed
        } else {
          resultsView
        }
      }
      .environment(\.focusedArt, splitsKinds || metrics.showsArtHeaders ? focusedArt : nil)
      .environment(\.pageFocus, splitsKinds ? pageFocus : nil)
      // From a catalog Back leads to the kind's feed, not out of the tab.
      .onBack(splitsKinds && model.mode != .feed ? { model.resetFilter() } : nil)
      // Attached above the feed / catalog switch: a criterion picked on «Всё» turns the feed into the movie catalog
      // under the sheet, and a sheet attached lower would close with it.
      .sheet(isPresented: $showFilters) {
        CatalogFilterSheet(filter: sheetFilter, genres: model.genres, countries: model.countries,
                           hasQuery: model.mode == .search)
      }
      .safeAreaBar(edge: .top, spacing: 0) {
        // The search tab shows the kinds and filters once there are results to narrow.
        // A TV's kinds scroll away with the page (see `feed` and `catalogTop`): pinned, they would need a backing.
        if !splitsKinds, !isHub, role == .discover || model.isSearching { discoverBar }
      }
      // The search tab's results share the screen with the system keyboard: its margins stay.
      .fullBleedContent(role == .discover)
      .background { backdrop }
      .navigationTitle(role == .search ? "Tab_Search" : "Tab_Discover")
      // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
      .modifier(RootTitle(isOnArt: hasArtPages))
      // Over a TV's field the big title only takes the room of the results; the tab says the same.
      .hidesNavigationBar(isHub || (role == .discover && !metrics.tabRootShowsTitle))
      .modifier(SearchFieldModifier(isEnabled: role == .search && !isHub, query: $model.query, isPresented: $searchPresented) {
        suggestions
      })
      .onSubmit(of: .search) { model.commitQuery() }
      .toolbar { if role == .discover, !metrics.randomInFilterBar { toolbar } }
      .toolbar { if hasArtPages { artToolbar } }
      // The search takes the colours of what it has found first.
      .onChange(of: model.visible.first?.id) {
        guard metrics.showsArtHeaders, let first = model.visible.first, first.skeleton != true else { return }
        focusedArt.show(URL(string: first.posters.medium))
      }
      .sensoryFeedback(.selection, trigger: model.filter)
      .task { await model.loadFacets() }
      .alert("Search_Random_Nothing", isPresented: $pickFailed) {
        Button("Filter_Done", role: .cancel) {}
      }
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      // Remember the query once a result is actually opened (keeps the link's own tap highlight intact).
      .onChange(of: routes.wrappedValue) { _, routes in
        switch routes.last {
        case .details, .detailsById: model.commitQuery()
        default: break
        }
      }
      // The field is not focused on its own when the tab opens: the keyboard would cover the screen and take the tab
      // bar away (on an iPad all tabs), with no obvious way out. Search starts with a tap on the field.
      .handleError(state: $errorHandler.state)
    }
  }

  // MARK: Toolbar

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .primaryTrailing) {
      Button(action: pickRandom) {
        // Not the dice: that is Home's «what to watch tonight»; this is a random title from the catalog.
        Label("Search_Random", systemImage: "dice")
      }
      .disabled(model.isPicking)
      .accessibilityIdentifier("discover.random")
    }
  }

  /// The kinds in the middle of a phone's bar, at the leading edge of an iPad's (its tabs are in the middle); the
  /// filters at the end; the way back from a catalog.
  @ToolbarContentBuilder
  private var artToolbar: some ToolbarContent {
    if model.mode != .feed {
      ToolbarItem(placement: .secondaryLeading) {
        Button { model.resetFilter() } label: { Label("Tab_Discover", systemImage: "chevron.backward") }
          .labelStyle(.iconOnly)
          .accessibilityIdentifier("discover.back")
      }
    }
    ToolbarItem(placement: sizeClass == .compact ? .principal : .secondaryLeading) { kindSwitch }
      .plainBarItem()
    ToolbarItem(placement: .primaryTrailing) {
      let count = model.filter.criteriaCount
      Button { showFilters = true } label: {
        Label { count > 0 ? Text("Discover_FiltersCount \(count)") : Text("Discover_Filters") } icon: {
          Image(systemName: count > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
        }
      }
      .labelStyle(.iconOnly)
      .accessibilityIdentifier("discover.filters")
    }
  }

  /// «Фильмы | Сериалы» on glass; a catalog of another kind has neither lit.
  private var kindSwitch: some View {
    HStack(spacing: 2) {
      ForEach(DiscoverTypeBar.mainKinds) { type in
        let isSelected = (model.mode == .feed ? kind : model.selectedSegment) == type
        Button { withAnimation(.snappy) { select(type: type) } } label: {
          Text(type.filterTitle)
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background { if isSelected { Capsule().fill(Color.white) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("discover.type.\(type.rawValue)")
      }
    }
    .padding(4)
    .glassEffect(.regular, in: Capsule())
    .sensoryFeedback(.selection, trigger: kind)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover.types")
  }

  /// A random title from the catalog (with the picked kind and criteria), opened at once.
  private func pickRandom() {
    Task {
      do {
        if let item = try await model.randomPick(type: splitsKinds ? kind : nil) {
          open(.details(item))
        } else {
          pickFailed = true
        }
      } catch {
        errorHandler.setError(error)
      }
    }
  }

  /// «Случайный» as a chip of the kinds bar (a TV: a toolbar is not where the remote goes).
  private var randomChip: some View {
    Button(action: pickRandom) {
      Label("Search_Random", systemImage: "dice")
        .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, metrics.chipPadding ?? 14)
        .frame(height: metrics.chipHeight ?? 36)
        .glassEffect(.regular.interactive(), in: Capsule())
        .contentShape(Capsule())
    }
    .chipButtonStyle()
    .fixedSize()
    .disabled(model.isPicking)
    .accessibilityIdentifier("discover.random")
  }

  // MARK: Type segments and filters

  /// «Всё» and the kinds of content, with «Фильтры» pinned at the end.
  private var discoverBar: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        DiscoverTypeBar(selected: splitsKinds && model.mode == .feed ? kind : model.selectedSegment,
                        onSelectAll: { model.selectAll() },
                        onSelect: { select(type: $0) }, mainKindsOnly: splitsKinds)
          .mask(LinearGradient(stops: [.init(color: .black, location: metrics.fadesTypeBarEdge ? 0.92 : 1),
                                       .init(color: metrics.fadesTypeBarEdge ? .clear : .black, location: 1)],
                               startPoint: .leading, endPoint: .trailing))
        filtersButton
        if role == .discover, metrics.randomInFilterBar { randomChip }
      }
      if model.mode != .feed, model.filter.criteriaCount > 0 {
        activeFilterChips
      }
    }
    .padding(.horizontal, screenInset)
    .padding(.vertical, 6)
    .focusGroup()
  }

  /// A TV: the kind's feed, whatever was filtered before; elsewhere the kind's catalog.
  private func select(type: MediaType) {
    if splitsKinds {
      kindRaw = type.rawValue
      model.resetFilter()
    } else {
      model.select(type: type)
    }
  }

  /// The picked criteria under the segments, each with ✕, then «Сбросить».
  private var activeFilterChips: some View {
    let filter = model.filter
    var chips: [(id: String, text: Text, clear: (inout CatalogFilter) -> Void)] = []
    if let genres = filter.genreValue(model.genres) { chips.append(("genre", genres, { $0.genreIds = [] })) }
    if let year = filter.yearValue { chips.append(("year", year, { $0.yearFrom = nil; $0.yearTo = nil })) }
    if let rating = filter.ratingValue {
      chips.append(("rating", rating, {
        $0.kinopoiskFrom = 0; $0.kinopoiskTo = 10; $0.imdbFrom = 0; $0.imdbTo = 10
      }))
    }
    if let countries = filter.countryValue(model.countries) { chips.append(("country", countries, { $0.countryIds = [] })) }
    if let quality = filter.quality { chips.append(("quality", Text(quality.title), { $0.quality = nil })) }
    return ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(chips, id: \.id) { chip in
          Button {
            chip.clear(&model.filter)
          } label: {
            HStack(spacing: 6) {
              chip.text
              Image(systemName: "xmark").font(.system(size: metrics.chipTextSize.map { $0 * 0.72 } ?? 10, weight: .bold))
                .foregroundStyle(Color.KinoPub.subtitle)
            }
            .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, metrics.chipPadding ?? 12)
            .frame(height: metrics.chipHeight ?? 32)
            .background(Color.white.opacity(0.08), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.12)) }
          }
          .chipButtonStyle()
          .accessibilityHint(Text("Filter_RemoveHint"))
          .accessibilityIdentifier("discover.activeFilter")
        }
        Button("Filter_ResetShort") { resetCriteria() }
          .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
          .foregroundStyle(Color.KinoPub.subtitle)
          .accessibilityIdentifier("discover.resetFilters")
      }
      .padding(metrics.chipFocusRoom)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
  }

  /// Clears every criterion but keeps the type and the order, so the catalog stays where it is.
  private func resetCriteria() {
    var fresh = CatalogFilter()
    fresh.type = model.filter.type
    fresh.sort = model.filter.sort
    model.filter = fresh
  }

  /// Opens every criterion but the type. On «Всё» a criterion picked there opens Movies (see `SearchModel`).
  private var filtersButton: some View {
    let count = model.filter.criteriaCount
    return Button { showFilters = true } label: {
      HStack(spacing: 6) {
        Image(systemName: "line.3.horizontal.decrease")
        if sizeClass != .compact {
          if count > 0 { Text("Discover_FiltersCount \(count)") } else { Text("Discover_Filters") }
        }
      }
      .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
      // Picked criteria turn it white, as in the mockup.
      .foregroundStyle(count > 0 ? Color.black : Color.KinoPub.text)
      .padding(.horizontal, metrics.chipPadding ?? 14)
      .frame(height: metrics.chipHeight ?? 36)
      .glassEffect(count > 0 ? .regular.tint(.white).interactive() : .regular.interactive(), in: Capsule())
      .contentShape(Capsule())
    }
    .chipButtonStyle()
    .fixedSize()
    .accessibilityLabel(count > 0 ? Text("Discover_FiltersCount \(count)") : Text("Discover_Filters"))
    .accessibilityIdentifier("discover.filters")
  }

  /// What stands over a catalog: its header, and on a TV the kinds and the catalog's name.
  private var catalogTop: some View {
    VStack(alignment: .leading, spacing: 14) {
      if splitsKinds {
        if !hasArtPages { discoverBar }
        if !hasArtPages, let type = model.filter.type {
          Text(type.filterTitle)
            .font(.system(size: metrics.libraryTitleSize ?? 34, weight: .heavy))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, screenInset)
            .accessibilityAddTraits(.isHeader)
        }
      }
      catalogHeader
        .padding(.horizontal, screenInset)
        .padding(.top, 4)
    }
  }

  /// Above the results: the order as a menu («Популярные ▾») while browsing, the count, and grid / list.
  private var catalogHeader: some View {
    HStack(spacing: 10) {
      if model.mode == .browse {
        Menu {
          Picker(selection: Binding(get: { model.filter.sort }, set: { model.filter.sort = $0 })) {
            ForEach(CatalogSort.allCases.filter { $0 != .relevance }) { sort in
              Text(sort.title(hasQuery: false)).tag(sort)
            }
          } label: { Text("Sort_Title") }
          .pickerStyle(.inline)
        } label: {
          HStack(spacing: 6) {
            Text(model.filter.sort.title(hasQuery: false))
              .font(.system(size: metrics.chipTextSize ?? 20, weight: .bold))
            Image(systemName: "chevron.down")
              .font(.footnote.weight(.bold))
          }
          .foregroundStyle(Color.KinoPub.text)
        }
        .accessibilityIdentifier("discover.sort")
      }
      summary
      Spacer(minLength: 0)
      if metrics.offersListLayout {
      Button {
        layout = layout == .grid ? .list : .grid
      } label: {
        Image(systemName: layout == .grid ? "list.bullet" : "square.grid.2x2")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .frame(width: 34, height: 34)
          .glassEffect(.regular.interactive(), in: Circle())
          .frame(width: 44, height: 44)
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(layout == .grid ? "Search_Layout_List" : "Search_Layout_Grid"))
      .accessibilityIdentifier("discover.layout")
      }
    }
    .textCase(nil)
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
        open(.collection(collection))
      } label: {
        Label { Text("Search_Suggest_Collection \(collection.title)") } icon: { Image(systemName: "rectangle.stack") }
      }
    }
    // With the field empty the screen itself lists the recent queries: not twice.
    ForEach(model.query.isEmpty ? [] : model.recentSuggestions, id: \.self) { suggestion in
      Label(suggestion, systemImage: "clock.arrow.circlepath")
        .searchCompletion(suggestion)
    }
  }

  // MARK: Search start

  /// The search tab before typing: recent queries, then genres (as in the mockup).
  private var searchStart: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        RecentSearchesView(recents: model.recents, onSelect: { model.select(recent: $0) },
                           onRemove: { model.removeRecent($0) }, onClear: { model.clearRecents() })
        if metrics.showsArtHeaders {
          ItemsShelfView(title: "Search_PopularMovies", shortcut: .popular, type: .movie, content: appContext.contentService,
                         reloadToken: feedReloadToken, identifierPrefix: "search")
          ItemsShelfView(title: "Search_PopularSeries", shortcut: .popular, type: .serial, content: appContext.contentService,
                         reloadToken: feedReloadToken, identifierPrefix: "search")
        }
        GenresShelfView(content: appContext.contentService, reloadToken: feedReloadToken, isGrid: metrics.showsArtHeaders)
      }
      .padding(.vertical, 8)
    }
    .scrollDismissesKeyboard(.interactively)
    .accessibilityIdentifier("search.start")
  }

  // MARK: Feed

  private var feed: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: metrics.shelfSpacing) {  // the mockup's tighter rhythm between shelves
        if splitsKinds {
          // The kinds lie on the banner's art.
          ZStack(alignment: .top) {
            DiscoverHeroView(type: kind, content: appContext.contentService)
              .id(kind)
            if !hasArtPages { discoverBar }
          }
          kindShelves
            .id(kind)
        } else {
          // «Всё»: what is new and popular, collections, the personal picks, then genres. What people watch right
          // now («Сейчас смотрят») is on Home. Recent searches show up under the focused search field.
          ItemsShelfView(title: "Shelf_Fresh", shortcut: .fresh, content: appContext.contentService,
                         reloadToken: feedReloadToken)
          ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, content: appContext.contentService,
                         reloadToken: feedReloadToken)
          // After what is new and popular, as in the mockup.
          CollectionsShelfView(content: appContext.contentService, reloadToken: feedReloadToken)
          // Personalised; computed once per session (see `RecommendationsStore`).
          RecommendationShelvesView(placement: .search, content: appContext.contentService) { AppRoute.details($0) }
          GenresShelfView(content: appContext.contentService, reloadToken: feedReloadToken)
        }
      }
      // A TV's kinds stand right under the folded sidebar, so the next shelf peeks from under the banners.
      .padding(.top, splitsKinds ? 0 : metrics.screenVerticalInset)
      .padding(.bottom, hasArtPages ? 28 : metrics.screenVerticalInset)
    }
    .modifier(BannerPage(isEnabled: hasArtPages))
    .scrollDismissesKeyboard(.interactively)
    // Shelves that failed behind the sign-in screen (no session yet) load again once it is accepted.
    .onChange(of: authState.signInCount) { feedReloadToken += 1 }
    .pageRefreshable {
      feedReloadToken += 1
      // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
      let content = appContext.contentService
      Task { await RecommendationsStore.shared.refresh(content: content) }
    }
  }

  /// A TV's «Фильмы» or «Сериалы»: that kind's shelves under the banners.
  @ViewBuilder
  private var kindShelves: some View {
    let content = appContext.contentService
    ItemsShelfView(title: "Shelf_Fresh", shortcut: .fresh, type: kind, content: content, reloadToken: feedReloadToken)
    ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, type: kind, content: content, reloadToken: feedReloadToken)
    RecommendationShelvesView(placement: .search, kind: kind.kind, content: content) { AppRoute.details($0) }
    CollectionsShelfView(content: content, reloadToken: feedReloadToken)
    GenresShelfView(content: content, reloadToken: feedReloadToken)
    MoreKindsShelfView { model.select(type: $0) }
  }

  // MARK: Results

  @ViewBuilder
  private var resultsView: some View {
    if hasArtPages { artCatalog } else { plainResults }
  }

  /// A catalog on an iPhone and an iPad: its name on the frame of the first title, the order and the criteria under it.
  private var artCatalog: some View {
    let found = model.phase == .loaded && !model.visible.isEmpty
    return ArtScroll(title: nil, art: found ? PageArt.first(of: model.visible) : nil, showsArt: found || isLoading) {
      VStack(alignment: .leading, spacing: 12) {
        PageHeadline(title: Text(model.filter.type?.filterTitle ?? "Tab_Discover"))
        catalogHeader
        if model.filter.criteriaCount > 0 {
          activeFilterChips
            .padding(.horizontal, -screenInset)
        }
      }
    } content: {
      if model.phase == .failed {
        MessageStateView(systemImage: network.isOnline ? "xmark.icloud" : "wifi.slash", title: "Catalog_LoadFailed",
                         message: network.isOnline ? "MediaItem_LoadFailed_Server" : "Error_Offline",
                         primary: .init("Error_Retry", systemImage: "arrow.clockwise",
                                        identifier: "search.error.retry") { model.restart() },
                         identifier: "search.error")
          .frame(maxWidth: .infinity, minHeight: 420)
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.restart() }
      } else if model.phase == .loaded, model.visible.isEmpty {
        noResultsView
          .frame(minHeight: 420)
      } else if layout == .grid {
        posterGrid
      } else {
        LazyVStack(spacing: 14) {
          ForEach(model.visible) { item in
            NavigationLink(value: AppRoute.details(item)) { SearchResultRow(item: item) }
              .cardButtonStyle()
              .opensTitle(item.id)
              .accessibilityIdentifier("search.result")
              .posterContextMenu(for: item, isEnabled: !(item.skeleton ?? false))
              .onAppear { model.loadMore(after: item) }
          }
          if model.hasMore, !isLoading { loadingFooter }
        }
        .padding(.horizontal, screenInset)
      }
    }
    .allowsHitTesting(!isLoading)
    .pageRefreshable { model.restart() }
  }

  @ViewBuilder
  private var plainResults: some View {
    switch model.phase {
    case .failed:
      // A part of the page: segments, filters and the order stay above it.
      VStack(spacing: 0) {
        if model.mode != .search {
          catalogTop
        }
      MessageStateView(systemImage: network.isOnline ? "xmark.icloud" : "wifi.slash",
                       title: model.mode == .search ? "Search_LoadFailed" : "Catalog_LoadFailed",
                       message: network.isOnline ? "MediaItem_LoadFailed_Server" : "Error_Offline",
                       primary: .init("Error_Retry", systemImage: "arrow.clockwise",
                                      identifier: "search.error.retry") { model.restart() },
                       identifier: "search.error")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
        .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.restart() }
    case .loading, .loaded:
      if model.phase == .loaded && model.visible.isEmpty {
        // The order and the count stay above, as over any catalog.
        VStack(spacing: 0) {
          catalogTop
          noResultsView
        }
      } else if layout == .grid || !metrics.offersListLayout {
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
          NavigationLink(value: AppRoute.details(item)) {
            SearchResultRow(item: item)
          }
          .cardButtonStyle()
          .opensTitle(item.id)
          .accessibilityIdentifier("search.result")
          .posterContextMenu(for: item, isEnabled: !(item.skeleton ?? false))
          .listRowBackground(Color.clear)
          .onAppear { model.loadMore(after: item) }
        }
        if model.hasMore && !isLoading {
          loadingFooter
            .listRowBackground(Color.clear)
        }
      } header: {
        catalogHeader
      }
    }
    .listStyle(.plain)
    .hidesScrollBackground()
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  private var gridColumns: [GridItem] {
    PosterGrid.columns(sizeClass, metrics: metrics)
  }

  private var resultsGrid: some View {
    ScrollView {
      catalogTop
      posterGrid
    }
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  private var posterGrid: some View {
      LazyVGrid(columns: gridColumns, spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics)) {
        ForEach(model.visible) { item in
          NavigationLink(value: AppRoute.details(item)) {
            // A catalog is one kind: «фильм» under every poster says nothing. Search results mix kinds.
            ContentItemView(mediaItem: item, showsKind: model.mode == .search, showsOriginalTitle: true)
              .onButtonFocus { if splitsKinds { focusedArt.show(URL(string: item.posters.medium)) } }
          }
          .cardButtonStyle()
          .opensTitle(item.id)
          .inertPlaceholder(item.skeleton ?? false)
          .accessibilityIdentifier("search.result")
          .onAppear { model.loadMore(after: item) }
        }
        // The next page: eight more cells of the same grid, no spinner.
        if model.hasMore && !isLoading {
          ForEach(0..<8, id: \.self) { index in
            ContentItemView(mediaItem: MediaItem.mock(id: -100 - index, skeleton: true), showsKind: model.mode == .search,
                            showsOriginalTitle: true)
              .accessibilityHidden(true)
          }
        }
      }
      // 16 pt under «Популярные ⌄» (its row is already 44 tall), the screen's margins at the sides.
      .padding(.horizontal, screenInset)
      .padding(.top, 4)
      .padding(.bottom, 16)
  }

  private var loadingFooter: some View {
    ProgressView()
      .frame(maxWidth: .infinity)
      .padding(.vertical, 16)
  }

  /// "Found: 120 · By rating · Filters: 3" (the order only for a search: while browsing it is the menu)
  @ViewBuilder
  private var summary: some View {
    if !isLoading {
      HStack(spacing: 6) {
        countText
        // While browsing the order is the menu beside it.
        if model.mode == .search {
          separator
          Text(model.filter.sort.title(hasQuery: true))
        }
        // A catalog lists its criteria as chips under the segments; search results have no such row.
        if model.mode == .search, model.filter.criteriaCount > 0 {
          separator
          Text("Search_ActiveFilters \(model.filter.criteriaCount)")
        }
      }
      .font(metrics.chipTextSize.map { .system(size: $0) } ?? .footnote)
      .foregroundStyle(Color.KinoPub.subtitle)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .textCase(nil)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("search.summary")
    }
  }

  private var separator: some View {
    Text(verbatim: "·").accessibilityHidden(true)
  }

  private var countText: Text {
    if model.mode == .browse, let total = model.serverTotal {
      // «32 670 фильмов», as in the mockup (and «10 тайтлов» in Bookmarks).
      switch model.filter.type {
      case .movie: return Text("Catalog_MoviesCount \(total)")
      case .serial: return Text("Catalog_SeriesCount \(total)")
      default: return Text("Bookmark_ItemsCount \(total)")
      }
    } else if let total = model.serverTotal {
      return Text("Filter_Results \(total)")
    } else if model.hasMore {
      return Text("Search_FoundMore \(model.visible.count)")
    } else {
      return Text("Filter_Results \(model.visible.count)")
    }
  }

  @ScaledMetric(relativeTo: .title2) private var emptyCircle: CGFloat = 64
  @ScaledMetric(relativeTo: .subheadline) private var emptyTextWidth: CGFloat = 420

  /// A circle with the magnifier, «Ничего не найдено», what to do, and white «Сбросить фильтры» with a glass
  /// «Изменить фильтры» when criteria are what hide everything.
  private var noResultsView: some View {
    let criteria = model.mode != .search && model.filter.criteriaCount > 0
    return VStack(spacing: 10) {
      // Text styles, not fixed points: 22 pt is `.title2` on iOS (unchanged there); on a TV the title is then
      // bigger than the hint under it again, and the circle grows with it.
      Image(systemName: "magnifyingglass")
        .font(.title2.weight(.semibold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: emptyCircle, height: emptyCircle)
        .background(Color.white.opacity(0.08), in: Circle())
        .padding(.bottom, 6)
      Text("Search_NoResults")
        .font(.title2.bold())
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityIdentifier("discover.empty")
      Text(criteria ? "Filter_NoMatches" : "Search_NoResults_Hint")
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
        .multilineTextAlignment(.center)
        .frame(maxWidth: emptyTextWidth)
      HStack(spacing: 10) {
        if model.hasMore {
          Button { model.loadMoreManually() } label: { Text("Search_LoadMore").foregroundStyle(Color.black) }
            .buttonStyle(.glassProminent)
            .tint(Color.white)
        }
        if criteria {
          Button { resetCriteria() } label: { Text("Filter_ResetAll").foregroundStyle(Color.black) }
            .buttonStyle(.glassProminent)
            .tint(Color.white)
            .accessibilityIdentifier("discover.empty.reset")
        }
        if criteria {
          Button { showFilters = true } label: {
            Label("Filter_Change", systemImage: "line.3.horizontal.decrease")
          }
          .buttonStyle(.glass)
          .tint(Color.KinoPub.text)
        } else if !model.filter.isDefault {
          Button("Filter_Reset") { model.resetFilter() }
            .buttonStyle(.glass)
        }
      }
      .controlSize(.large)
      .padding(.top, 8)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// Recent queries as chips, with a "clear" action.
struct RecentSearchesView: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  let recents: [String]
  let onSelect: (String) -> Void
  let onRemove: (String) -> Void
  let onClear: () -> Void

  var body: some View {
    if !recents.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          ShelfHeader(title: "Search_Recent")
          Spacer()
          Button("Search_Clear") { onClear() }
            .font(.subheadline)
            .padding(.horizontal, screenInset)
        }
        ScrollView(.horizontal) {
          HStack(spacing: 8) {
            ForEach(recents, id: \.self) { recent in
              Button { onSelect(recent) } label: {
                Text(recent)
                  .font(metrics.chipTextSize.map { .system(size: $0, weight: .medium) } ?? .subheadline)
                  .foregroundStyle(Color.KinoPub.text)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 8)
                  .background(.regularMaterial, in: Capsule())
              }
              .chipButtonStyle()
              .contextMenu {
                Button("Search_Remove", role: .destructive) { onRemove(recent) }
                  .destructiveTint()
              }
            }
          }
          .padding(.horizontal, screenInset)
        }
        .scrollIndicators(.never)
      }
      .padding(.bottom, 12)
    }
  }
}

/// A feed under full-screen banners: from the very top of the screen, a blur under the bar once they are gone.
private struct BannerPage: ViewModifier {
  let isEnabled: Bool
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.pageGeometry) private var page
  @State private var isPastArt = false

  func body(content: Content) -> some View {
    if isEnabled {
      let height = metrics.bannerHeight(on: page)
      content
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: Bool.self) {
          $0.contentOffset.y + $0.contentInsets.top > height * 0.75
        } action: { _, past in
          isPastArt = past
        }
        .artBar(nil, isBacked: isPastArt)
    } else {
      content
    }
  }
}

/// The big title beside the toolbar buttons; none over a page's art.
private struct RootTitle: ViewModifier {
  let isOnArt: Bool

  func body(content: Content) -> some View {
    if isOnArt { content.inlineNavigationTitle() } else { content.inlineLargeTitle() }
  }
}

/// `.searchable` only on the search tab: «Обзор» has no field of its own.
private struct SearchFieldModifier<Suggestions: View>: ViewModifier {
  let isEnabled: Bool
  @Binding var query: String
  @Binding var isPresented: Bool
  @ViewBuilder let suggestions: () -> Suggestions

  func body(content: Content) -> some View {
    if isEnabled {
      content
        .searchField(text: $query, isPresented: $isPresented, prompt: Text("Search_Prompt"))
        .searchSuggestions { suggestions() }
    } else {
      content
    }
  }
}
