//
//  ShelfListView.swift
//  KinoPubAppleClient
//
//  «All ›» of a Discover shelf: the full paged list, with «Популярные | Свежие | Горячие» and «Фильтр» (as on
//  kino.watch). The API needs a content type for these lists: Movies / Series is the title's menu (remembered). It has skeletons, an error with Retry and pagination from
//  `PagedItemsGridView`; an empty first page counts as a failure (a sick server), never as «nothing found».
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct ShelfListView: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  let content: VideoContentService
  /// The list shown: opened from one shelf, switched with «Популярные | Свежие | Горячие» (as on kino.watch).
  @State private var shortcut: MediaShortcut
  @AppStorage("shelfList.type") private var typeRaw: String = MediaType.movie.rawValue
  /// Narrows the loaded pages on the device: these lists take only a type on the server.
  @State private var filter = CatalogFilter()
  @State private var showFilters = false
  /// Bumped when the filter changes (`CatalogFilter` is not hashable): a fresh list.
  @State private var filterVersion = 0
  @State private var genres: [GenreGroup] = []
  @State private var countries: [Country] = []

  init(shortcut: MediaShortcut, content: VideoContentService) {
    _shortcut = State(initialValue: shortcut)
    self.content = content
  }

  private var type: MediaType { MediaType(rawValue: typeRaw) == .serial ? .serial : .movie }

  var body: some View {
    // A TV: a wall named after the list («Сейчас смотрят»), the segment, Movies / Series and «Фильтр» at its far end
    // (the navigation bar with the title's menu is hidden there).
    ShelfListGrid(key: ListKey(shortcut: shortcut, type: type, filter: filterVersion),
                  filter: filter, content: content,
                  wallTitle: metrics.wallTitleSize == nil ? nil : Text(Self.wallTitle(shortcut)),
                  wallTrailing: AnyView(wallTrailing)) {
      ShortcutSegment(selected: $shortcut)
    } header: {
      // The segment and «Фильтр» do not shrink: on a narrow phone the row was wider than the screen and widened the
      // whole scroll content (grid cut on both sides). Too narrow: «Фильтр» keeps only its icon.
      ViewThatFits(in: .horizontal) {
        headerRow(compactFilter: false)
        headerRow(compactFilter: true)
      }
      .padding(.horizontal, screenInset)
      .padding(.vertical, 8)
    }
    // Another list: a fresh model and first page under the same header, so on a TV the focus stays on the segment
    // or «Фильтр» (rebuilding the whole page with `.id` dropped it).
    .onChange(of: filter) { filterVersion += 1 }
    .background(Color.KinoPub.background)
    .navigationTitle(type == .serial ? "Shelf_Series" : "Shelf_Movies")
    .inlineLargeTitle(when: sizeClass == .compact)
    // Movies / Series in the title's menu («Фильмы ▾»).
    .toolbarTitleMenu {
      Picker("Shelf_All", selection: $typeRaw) {
        Text("Shelf_Movies").tag(MediaType.movie.rawValue)
        Text("Shelf_Series").tag(MediaType.serial.rawValue)
      }
      .accessibilityIdentifier("shelfList.type")
    }
    .sheet(isPresented: $showFilters) {
      CatalogFilterSheet(filter: $filter, genres: genres, countries: countries, hasQuery: false)
    }
    .task {
      async let loadedGenres = try? SharedGenres.fetch(using: content)
      async let loadedCountries = try? content.fetchCountries()
      genres = GenreGroup.group(await loadedGenres ?? []).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
      countries = (await loadedCountries ?? []).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }
    .accessibilityIdentifier("shelfList.\(shortcut.rawValue)")
  }

  /// Movies / Series and «Фильтр» after the segment at the far end of a TV's wall.
  private var wallTrailing: some View {
    HStack(spacing: 24) {
      Menu {
        Picker("Shelf_All", selection: $typeRaw) {
          Text("Shelf_Movies").tag(MediaType.movie.rawValue)
          Text("Shelf_Series").tag(MediaType.serial.rawValue)
        }
      } label: {
        WallMenuLabel(title: type == .serial ? "Shelf_Series" : "Shelf_Movies")
      }
      .accessibilityIdentifier("shelfList.type")
      filterButton(compact: false)
    }
  }

  /// The wall's name: the list's shelf.
  private static func wallTitle(_ shortcut: MediaShortcut) -> LocalizedStringKey {
    switch shortcut {
    case .hot: "Shelf_Hot"
    case .fresh: "Shelf_Fresh"
    case .popular: "Shelf_Popular"
    }
  }

  private func headerRow(compactFilter: Bool) -> some View {
    HStack(spacing: 10) {
      ShortcutSegment(selected: $shortcut)
      Spacer(minLength: 0)
      filterButton(compact: compactFilter)
    }
  }

  private func filterButton(compact: Bool) -> some View {
    Button { showFilters = true } label: {
      Label("Filter_Title", systemImage: "line.3.horizontal.decrease")
        .labelStyle(FilterLabelStyle(iconOnly: compact))
        .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, metrics.chipPadding ?? 14)
        .frame(height: metrics.chipHeight ?? 36)
        .glassEffect(filter.isActive ? .regular.tint(.white.opacity(0.25)) : .regular, in: Capsule())
        .frame(minHeight: 44)
        .contentShape(Capsule())
    }
    .chipButtonStyle()
    .accessibilityIdentifier("shelfList.filter")
  }

  fileprivate struct ListKey: Hashable {
    let shortcut: MediaShortcut
    let type: MediaType
    let filter: Int
  }
}

/// «Фильтр» with its title, or only the icon when the row is too narrow (the title stays for VoiceOver).
private struct FilterLabelStyle: LabelStyle {
  let iconOnly: Bool
  @ViewBuilder
  func makeBody(configuration: LabelStyleConfiguration) -> some View {
    if iconOnly {
      configuration.icon.frame(minWidth: 16)
    } else {
      Label(configuration)
    }
  }
}

/// «Популярные | Свежие | Горячие»: each segment as wide as its label, the shown one a white pill.
private struct ShortcutSegment: View {
  @Binding var selected: MediaShortcut
  /// A TV takes the kind chips' sizes and their focus.
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 2) {
      ForEach([MediaShortcut.popular, .fresh, .hot], id: \.self) { value in
        let isSelected = value == selected
        Button { withAnimation(.snappy) { selected = value } } label: {
          Text(Self.title(value))
            .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
            .padding(.horizontal, metrics.chipPadding ?? 12)
            .frame(height: metrics.chipHeight ?? 30)
            .background { if isSelected { Capsule().fill(Color.white) } }
            .contentShape(Capsule())
        }
        .chipButtonStyle()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("shelfList.sort.\(value.rawValue)")
      }
    }
    .padding(3)
    .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    .sensoryFeedback(.selection, trigger: selected)
    .fixedSize()
  }

  static func title(_ shortcut: MediaShortcut) -> LocalizedStringKey {
    switch shortcut {
    case .hot: "Shelf_Sort_Hot"
    case .fresh: "Shelf_Sort_Fresh"
    case .popular: "Shelf_Sort_Popular"
    }
  }
}

private struct ShelfListGrid<Controls: View, Header: View>: View {
  let key: ShelfListView.ListKey
  let filter: CatalogFilter
  let content: VideoContentService
  let wallTitle: Text?
  let wallTrailing: AnyView?
  @State private var paged: PagedItemsModel
  @ViewBuilder let controls: () -> Controls
  @ViewBuilder let header: () -> Header

  init(key: ShelfListView.ListKey, filter: CatalogFilter, content: VideoContentService, wallTitle: Text?,
       wallTrailing: AnyView?, @ViewBuilder controls: @escaping () -> Controls,
       @ViewBuilder header: @escaping () -> Header) {
    self.key = key
    self.filter = filter
    self.content = content
    self.wallTitle = wallTitle
    self.wallTrailing = wallTrailing
    self.controls = controls
    self.header = header
    _paged = State(wrappedValue: Self.model(key: key, filter: filter, content: content))
  }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "shelfList.error", wallTitle: wallTitle,
                       wallTrailing: wallTrailing, controls: controls, header: header)
      .onChange(of: key) { paged = Self.model(key: key, filter: filter, content: content) }
  }

  private static func model(key: ShelfListView.ListKey, filter: CatalogFilter,
                            content: VideoContentService) -> PagedItemsModel {
    // A filter may leave a page empty: that is not a sick server then.
    PagedItemsModel(emptyIsFailure: !filter.isActive) { page in
      #if DEBUG
      if let fixture = DesignFixtures.shelfList(type: key.type, filter: filter) { return fixture }
      #endif
      // Filtered on the device: a page that leaves nothing would end the list, so keep fetching (up to 10 pages)
      // until something passes or the server has no more.
      var next = page
      for _ in 0..<10 {
        let result = try await content.fetch(shortcut: key.shortcut, contentType: key.type, page: next)
        let kept = filter.apply(to: result.items)
        let current = result.pagination.current
        let hasMore = current < result.pagination.total
        if !kept.isEmpty || !hasMore || !filter.isActive {
          // The server's count is of the unfiltered list.
          let server = result.pagination
          let pagination = filter.isActive
            ? Pagination(total: server.total, current: server.current, perpage: server.perpage) : server
          return ItemsPage(items: kept, pagination: pagination)
        }
        next = current + 1
      }
      return ItemsPage(items: [], pagination: nil)
    }
  }
}
