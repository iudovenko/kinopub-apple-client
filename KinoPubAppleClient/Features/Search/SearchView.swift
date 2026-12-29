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
  @Environment(\.screenInset) private var rootInset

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
  /// A TV's Обзор: «Фильмы» or «Сериалы», the last one picked; the same choice as in the lists behind «Все ›».
  @AppStorage("shelfList.type") private var kindRaw: String = MediaType.movie.rawValue
  /// A TV's Обзор: the focus in the kinds row. Coming into the row (Down from the tab bar lands on «Фильтры», right
  /// under the tab) it goes to the picked kind.
  @FocusState private var barFocus: DiscoverBarTarget?
  /// The row's control the focus left last; forgotten once the focus went down into the page. The focus coming back
  /// to it (from the filter sheet, a title opened by «Что посмотреть?», the tab bar) stays there.
  @State private var lastBarTarget: DiscoverBarTarget?
  /// A TV: which shelf of the feed has the focus, so only its «Все ›» shows.
  @State private var pageFocus = PageFocus()
  /// Bumped on pull-to-refresh of the feed so the shelves reload.
  @State private var feedReloadToken = 0

  private let role: SearchRole

  init(model: @autoclosure @escaping () -> SearchModel, role: SearchRole = .discover) {
    _modelHolder = State(wrappedValue: LazyModel(model))
    self.role = role
  }

  /// The search tab may have its own margin (a TV's results pane); the screens it opens keep the root's.
  private var screenInset: CGFloat {
    role == .search ? metrics.searchInset ?? rootInset : rootInset
  }

  private var backdrop: Color {
    role == .search && metrics.searchKeepsSystemBackdrop ? .clear : Color.KinoPub.background
  }

  /// A TV's «Обзор»: a feed per kind under full-screen banners, instead of «Всё» and a catalog per kind.
  private var splitsKinds: Bool { role == .discover && metrics.discoverSplitsKinds }
  private var kind: MediaType { MediaType(rawValue: kindRaw) == .serial ? .serial : .movie }

  /// A criterion picked over a kind's feed opens that kind's catalog (not the movies of «Всё»).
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
        if role == .search, !model.isSearching {
          searchStart
        } else if model.mode == .feed {
          feed
        } else {
          resultsView
        }
      }
      .environment(\.screenInset, screenInset)
      // From a catalog Back leads to the kind's feed, not out of the tab (a TV).
      .onBack(splitsKinds && model.mode != .feed ? { model.resetFilter() } : nil)
      // Attached above the feed / catalog switch: a criterion picked on «Всё» turns the feed into the movie catalog
      // under the sheet, and a sheet attached lower would close with it.
      .pageSheet(isPresented: $showFilters) {
        CatalogFilterSheet(filter: sheetFilter, genres: model.genres, countries: model.countries,
                           hasQuery: model.mode == .search)
      }
      .safeAreaBar(edge: .top, spacing: 0) {
        // The search tab shows the kinds and filters once there are results to narrow.
        // A TV's kinds scroll away with the page (see `feed` and `catalogTop`): pinned, they would need a backing.
        if !splitsKinds, role == .discover || (model.isSearching && metrics.searchOffersRefinements) { discoverBar }
      }
      // Over the bar too: its chips tell the page that no shelf has the focus any more.
      .environment(\.pageFocus, metrics.seeAllFollowsFocus ? pageFocus : nil)
      // The search tab's results share the screen with the system keyboard: its margins stay.
      .fullBleedContent(role == .discover)
      // A calm page (the focused card's colours are Home's only); the search tab keeps the system's backdrop behind
      // its keyboard. Under the safe areas: on the Mac the sidebar's glass and the title bar show the page's colour.
      .background { backdrop.ignoresSafeArea() }
      .navigationTitle(role == .search ? "Tab_Search" : "Tab_Discover")
      // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
      .inlineLargeTitle()
      .hidesNavigationBar(role == .discover && !metrics.tabRootShowsTitle)
      .modifier(SearchFieldModifier(isEnabled: role == .search, query: $model.query, isPresented: $searchPresented) {
        suggestions
      })
      .onSubmit(of: .search) { model.commitQuery() }
      .toolbar { if role == .discover, !metrics.randomInFilterBar { toolbar } }
      .sensoryFeedback(.selection, trigger: model.filter)
      .task { await model.loadFacets() }
      .tint(Color.KinoPub.text)
      .alert("Search_Random_Nothing", isPresented: $pickFailed) {
        Button("Filter_Done", role: .cancel) {}
      }
      .systemDialogTint()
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
        .padding(.horizontal, metrics.chipPadding ?? 14)
        .frame(height: metrics.chipHeight ?? 36)
        .chipGlass()
        .contentShape(Capsule())
        .leavesShelves()
    }
    .chipButtonStyle()
    .modifier(BarTargetFocus(binding: splitsKinds ? $barFocus : nil, target: .random))
    .fixedSize()
    .disabled(model.isPicking)
    .accessibilityIdentifier("discover.random")
  }

  // MARK: Type segments and filters

  /// «Всё» and the kinds of content, with «Фильтры» pinned at the end.
  private var discoverBar: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        // A TV's kind feeds follow the focus; over a catalog a kind is picked with a press, since picking one there
        // drops the catalog and its filters.
        DiscoverTypeBar(selected: splitsKinds && model.mode == .feed ? kind : model.selectedSegment,
                        onSelectAll: { model.selectAll() },
                        onSelect: { select(type: $0) }, mainKindsOnly: splitsKinds,
                        followsFocus: splitsKinds && model.mode == .feed,
                        focus: splitsKinds ? $barFocus : nil)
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
    .background {
      if metrics.opaqueTypeBar && !splitsKinds {
        // Opaque up to the screen's top, and a short fade below, so the shelves scrolling under the bar slide out
        // of sight instead of ending at a hard edge.
        Color.KinoPub.background.ignoresSafeArea(edges: .top)
          .overlay(alignment: .bottom) {
            LinearGradient(colors: [Color.KinoPub.background, Color.KinoPub.background.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
              .frame(height: 40)
              .offset(y: 40)
              .allowsHitTesting(false)
          }
      }
    }
    .onChange(of: barFocus) { old, new in
      guard let new else { return }
      // Coming into the row anew (from the tab bar above or the banner below), the focus goes to the picked kind
      // (landing on the other kind would switch the feed, now that the kinds follow the focus).
      if old == nil, new == .otherKind, model.mode == .feed {
        barFocus = .selectedKind
      } else if old == nil, new == .filters || new == .random, new != lastBarTarget, model.mode == .feed {
        barFocus = .selectedKind
      } else {
        lastBarTarget = new
      }
    }
    .onChange(of: pageFocus.isOnHero) { _, onHero in if onHero { lastBarTarget = nil } }
    .onChange(of: pageFocus.shelf) { _, shelf in if shelf != nil { lastBarTarget = nil } }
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
      .padding(.horizontal, metrics.chipPadding ?? 14)
      .frame(height: metrics.chipHeight ?? 36)
      // Picked criteria turn it white, as in the mockup.
      .chipGlass(tinted: count > 0)
      .contentShape(Capsule())
      .leavesShelves()
    }
    .chipButtonStyle()
    .modifier(BarTargetFocus(binding: splitsKinds ? $barFocus : nil, target: .filters))
    .fixedSize()
    .accessibilityLabel(count > 0 ? Text("Discover_FiltersCount \(count)") : Text("Discover_Filters"))
    .accessibilityIdentifier("discover.filters")
  }

  /// What stands over a catalog: its header, and on a TV the kinds (they scroll with the page) and the catalog's name.
  private var catalogTop: some View {
    VStack(alignment: .leading, spacing: 14) {
      if splitsKinds {
        discoverBar
        if let type = model.filter.type {
          Text(type.filterTitle)
            .font(.system(size: metrics.wallTitleSize ?? 34, weight: .heavy))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, screenInset)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("discover.catalog.title")
        }
      }
      catalogHeader
        .padding(.horizontal, screenInset)
        .padding(.top, 4)
        // Across the width: Down from «Фильтры» at the far end reaches the order menu at the start.
        .focusGroup()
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
        RecentSearchesView(model: model)
        if metrics.searchStartShowsPopular {
          ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, content: appContext.contentService,
                         reloadToken: feedReloadToken, identifierPrefix: "search")
        } else {
          GenresShelfView(content: appContext.contentService, reloadToken: feedReloadToken)
        }
      }
      .padding(.vertical, 8)
    }
    .scrollDismissesKeyboard(.interactively)
    .accessibilityIdentifier("search.start")
  }

  // MARK: Feed

  private var feed: some View {
    ScrollView {
      if splitsKinds {
        kindFeed
      } else {
        LazyVStack(alignment: .leading, spacing: 8) {  // the mockup's tighter rhythm between shelves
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
        .padding(.vertical, 8)
      }
    }
    .scrollDismissesKeyboard(.interactively)
    // Shelves that failed behind the sign-in screen (no session yet) load again once it is accepted.
    .onChange(of: authState.signInCount) { feedReloadToken += 1 }
    .refreshable {
      feedReloadToken += 1
      // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
      let content = appContext.contentService
      Task { await RecommendationsStore.shared.refresh(content: content) }
    }
  }

  /// A TV's «Фильмы» or «Сериалы» (docs/specs/tvos-1.3.md §6): the kinds and «Фильтры» on the banners of the kind's
  /// new titles, then its shelves: Новинки, Популярное, Подборки, Жанры and «Ещё разделы» (the other kinds).
  private var kindFeed: some View {
    let content = appContext.contentService
    return LazyVStack(alignment: .leading, spacing: metrics.shelfSpacing) {
      ZStack(alignment: .top) {
        DiscoverHeroView(type: kind, content: content)
          .id(kind)
        discoverBar
      }
      Group {
        // Without the titles on the banners above: the same list, and they showed twice in a row.
        ItemsShelfView(title: "Shelf_Fresh", shortcut: .fresh, type: kind, content: content, reloadToken: feedReloadToken,
                       shownAbove: DiscoverHeroView.picks)
        ItemsShelfView(title: "Shelf_Popular", shortcut: .popular, type: kind, content: content, reloadToken: feedReloadToken)
        CollectionsShelfView(content: content, reloadToken: feedReloadToken)
        GenresShelfView(content: content, reloadToken: feedReloadToken)
        MoreKindsShelfView { type in
          model.select(type: type)
          // The pressed tile goes with the feed: the focus would fall back to the tab bar, out of the catalog.
          Task {
            try? await Task.sleep(for: .milliseconds(300))
            barFocus = .filters
          }
        }
      }
      .id(kind)
    }
    .padding(.bottom, metrics.screenVerticalInset)
  }

  // MARK: Results

  /// A TV's catalog without posters (an error, nothing found) still in a scroll view of its own, the screen tall. The
  /// feed it replaced was a scroll view scrolled far down (to the kinds' tiles at its end): the tab bar stayed hidden
  /// with that offset and the focus could leave «Фильтры» in no direction.
  @ViewBuilder
  private func catalogState<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    if splitsKinds {
      ScrollView { content().containerRelativeFrame(.vertical, alignment: .top) }
    } else {
      content()
    }
  }

  @ViewBuilder
  private var resultsView: some View {
    switch model.phase {
    case .failed:
      // A part of the page: segments, filters and the order stay above it.
      catalogState {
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
      }
        .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.restart() }
    case .loading, .loaded:
      if model.phase == .loaded && model.visible.isEmpty {
        // The order and the count stay above, as over any catalog.
        catalogState {
          VStack(spacing: 0) {
            catalogTop
            noResultsView
          }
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
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  private var gridColumns: [GridItem] {
    PosterGrid.columns(sizeClass, metrics: metrics)
  }

  /// A TV's search by kind (docs/specs/tvos-1.3.md §11): the chips over the results, and under «Всё» a section per kind.
  private var groupsKinds: Bool { role == .search && model.groupsKinds && model.mode == .search }

  private var resultsGrid: some View {
    ScrollView {
      if groupsKinds {
        // One kind only: «Всё» and that kind would show the same, and the chips would be one more stop on the way down
        // from the keyboard; its section's name says the kind (docs/specs/tvos-1.3-ux.md).
        if let groups = model.kindGroups, groups.groups.count > 1 || model.shownKind != nil {
          SearchKindChips(model: model, groups: groups)
        }
      } else {
        catalogTop
      }
      if groupsKinds, model.shownKind == nil, let groups = model.kindGroups {
        kindSections(groups)
      } else {
        resultsGridCells
      }
    }
    .allowsHitTesting(!isLoading)
    .scrollDismissesKeyboard(.interactively)
  }

  /// Under «Всё»: each kind's name and its first titles in a row.
  private func kindSections(_ groups: SearchKindGroups) -> some View {
    // Three sections at most: no need to be lazy.
    VStack(alignment: .leading, spacing: metrics.shelfSpacing) {
      ForEach(groups.groups) { group in
        VStack(alignment: .leading, spacing: 0) {
          Text(SearchKindChips.name(group.kind))
            .font(.system(size: metrics.shelfTitleSize, weight: .bold))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, screenInset)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("search.section.\(group.kind.rawValue)")
          ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
              ForEach(group.items) { item in
                NavigationLink(value: AppRoute.details(item)) {
                  ContentItemView(mediaItem: item, showsKind: group.kind == .other, showsOriginalTitle: true)
                    .frame(width: metrics.posterWidth)
                }
                .cardButtonStyle()
                .opensTitle(item.id)
                .accessibilityIdentifier("search.result")
              }
            }
            .padding(.horizontal, screenInset)
            .padding(.vertical, metrics.cardFocusRoom)
          }
          .scrollIndicators(.never)
          .shelfScrollClip()
        }
        .focusGroup()
      }
    }
    .padding(.top, 4)
    .padding(.bottom, 16)
  }

  /// Search results mix kinds: «сериал» under the poster, but not in a grid of one kind.
  private var showsKindUnderPosters: Bool {
    model.mode == .search && (!groupsKinds || model.shownKind == .other)
  }

  private var resultsGridCells: some View {
      LazyVGrid(columns: gridColumns, spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics)) {
        ForEach(model.shownItems) { item in
          NavigationLink(value: AppRoute.details(item)) {
            // A catalog is one kind: «фильм» under every poster says nothing. Search results mix kinds.
            ContentItemView(mediaItem: item, showsKind: showsKindUnderPosters, showsOriginalTitle: true)
          }
          .cardButtonStyle()
          .opensTitle(item.id)
          .inertPlaceholder(item.skeleton ?? false)
          .accessibilityIdentifier("search.result")
          .onAppear { model.loadMore(after: item) }
        }
        // The next page: eight more cells of the same grid, no spinner.
        if model.hasMore && !isLoading && !model.showsOther {
          ForEach(0..<8, id: \.self) { index in
            ContentItemView(mediaItem: MediaItem.mock(id: -100 - index, skeleton: true), showsKind: showsKindUnderPosters,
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
    // Nothing found is not what a failed load says: no «Найдено: 0» beside the error.
    if !isLoading, model.phase != .failed {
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
      .font(.footnote)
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
private struct RecentSearchesView: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  var model: SearchModel

  var body: some View {
    if !model.recents.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          ShelfHeader(title: "Search_Recent")
          Spacer()
          Button("Search_Clear") { model.clearRecents() }
            .font(.subheadline)
            .padding(.horizontal, screenInset)
        }
        ScrollView(.horizontal) {
          HStack(spacing: 8) {
            ForEach(model.recents, id: \.self) { recent in
              Button { model.select(recent: recent) } label: {
                Text(recent)
                  .font(metrics.chipTextSize.map { .system(size: $0, weight: .medium) } ?? .subheadline)
                  .foregroundStyle(Color.KinoPub.text)
                  .padding(.horizontal, 14)
                  .padding(.vertical, 8)
                  .background(.regularMaterial, in: Capsule())
              }
              .chipButtonStyle()
              .contextMenu {
                Button("Search_Remove", role: .destructive) { model.removeRecent(recent) }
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


/// «Всё · Сериалы 3 · Фильмы 12 · Другое 2» over a TV's search results (docs/specs/tvos-1.3.md §11). The focused chip is
/// white with black text and lifts; the picked one, out of focus, is a faint plate in bold.
private struct SearchKindChips: View {
  let model: SearchModel
  let groups: SearchKindGroups
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

  static func name(_ kind: SearchKindGroups.Kind?) -> LocalizedStringKey {
    switch kind {
    case nil: "Discover_All"
    case .movie: MediaType.movie.filterTitle
    case .serial: MediaType.serial.filterTitle
    case .other: "Search_Kind_Other"
    }
  }

  /// The chip in focus: «Всё» stands for nil, so the focus has a value of its own for it.
  @FocusState private var focused: Chip?

  private enum Chip: Hashable { case all, kind(SearchKindGroups.Kind) }

  private static func chip(_ kind: SearchKindGroups.Kind?) -> Chip { kind.map(Chip.kind) ?? .all }

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 16) {
        chip(nil, count: nil)
        ForEach(groups.groups) { chip($0.kind, count: $0.total) }
      }
      .padding(.horizontal, screenInset)
      .padding(.vertical, metrics.chipFocusRoom)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
    .focusGroup()
    // Coming in from the keyboard or the results the remote lands on the shown kind, so it switches nothing.
    .onChange(of: focused) { old, new in
      let shown = Self.chip(model.shownKind)
      if old == nil, let new, new != shown { focused = shown }
    }
  }

  private func chip(_ kind: SearchKindGroups.Kind?, count: Int?) -> some View {
    let isSelected = model.shownKind == kind
    return Button { model.show(kind: kind) } label: {
      HStack(spacing: 10) {
        Text(Self.name(kind))
        if let count { Text(verbatim: "\(count)").opacity(0.6) }
      }
      .font(.system(size: metrics.chipTextSize ?? 14, weight: isSelected ? .bold : .medium))
      .lineLimit(1)
      .fixedSize()
      // A TV: the kind the focus rests on shows, as the system's top tabs.
      .selectsOnFocus(isSelected: isSelected) { model.show(kind: kind) }
    }
    .buttonStyle(KindChipStyle(isSelected: isSelected, height: metrics.chipHeight ?? 36,
                               padding: metrics.chipPadding ?? 14))
    .focused($focused, equals: Self.chip(kind))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier("search.kind.\(kind?.rawValue ?? "all")")
  }
}

/// Focused: white, black text, ×1.05 with a shadow. Picked: white 0.24. Otherwise clear.
private struct KindChipStyle: ButtonStyle {
  let isSelected: Bool
  let height: CGFloat
  let padding: CGFloat

  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Chip(configuration: configuration, isSelected: isSelected, height: height, padding: padding)
  }

  private struct Chip: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let height: CGFloat
    let padding: CGFloat
    @Environment(\.isFocused) private var isFocused
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .foregroundStyle(isFocused ? Color.black : Color.KinoPub.text)
        .padding(.horizontal, padding)
        .frame(height: height)
        .background(Capsule().fill(Color.white.opacity(isFocused ? 1 : (isSelected ? 0.24 : 0.08))))
        .scaleEffect(configuration.isPressed ? 1.02 : (isFocused ? 1.05 : 1))
        .shadow(color: .black.opacity(isFocused ? 0.35 : 0), radius: 14, y: 8)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isFocused)
    }
  }
}
