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
  @State private var paged: PagedItemsModel
  @State private var genres: [GenreGroup] = []
  @State private var countries: [Country] = []

  init(shortcut: MediaShortcut, content: VideoContentService) {
    _shortcut = State(initialValue: shortcut)
    self.content = content
    let type = MediaType(rawValue: UserDefaults.standard.string(forKey: "shelfList.type") ?? "") == .serial ? MediaType.serial : .movie
    _paged = State(wrappedValue: Self.model(shortcut: shortcut, type: type, filter: CatalogFilter(), content: content))
  }

  private var type: MediaType { MediaType(rawValue: typeRaw) == .serial ? .serial : .movie }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "shelfList.error",
                       title: Text(type == .serial ? "Shelf_Series" : "Shelf_Movies")) {
      if metrics.showsArtHeaders { typeMenu }
      SegmentSwitch(values: ShortcutSegment.order, selected: $shortcut, identifierPrefix: "shelfList.sort",
                    title: ShortcutSegment.title)
      wallFilterButton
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
    // Another list: a fresh model, a fresh first page. The page itself stays, and with it the focus on the switch.
    .onChange(of: shortcut) { reload() }
    .onChange(of: typeRaw) { reload() }
    .onChange(of: filter) { reload() }
    .navigationTitle(type == .serial ? "Shelf_Series" : "Shelf_Movies")
    .inlineLargeTitle(when: sizeClass == .compact)
    // Movies / Series in the title's menu («Фильмы ▾»).
    .toolbarTitleMenu { typePicker }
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

  private var typePicker: some View {
    Picker("Shelf_All", selection: $typeRaw) {
      Text("Shelf_Movies").tag(MediaType.movie.rawValue)
      Text("Shelf_Series").tag(MediaType.serial.rawValue)
    }
    .accessibilityIdentifier("shelfList.type")
  }

  /// «Фильмы ⌄» on the page's art: the bar has no title to hang the menu on.
  private var typeMenu: some View {
    Menu { typePicker } label: { WallMenuLabel(title: type == .serial ? "Shelf_Series" : "Shelf_Movies") }
      .accessibilityIdentifier("shelfList.typeMenu")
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
        .font(.system(size: 14, weight: .semibold))
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .glassEffect(filter.isActive ? .regular.tint(.white.opacity(0.25)) : .regular, in: Capsule())
        .frame(minHeight: 44)
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("shelfList.filter")
  }

  /// The same button in a TV's headline.
  private var wallFilterButton: some View {
    let count = filter.criteriaCount
    return Button { showFilters = true } label: {
      Label { count > 0 ? Text("Discover_FiltersCount \(count)") : Text("Discover_Filters") } icon: {
        Image(systemName: "line.3.horizontal.decrease")
      }
      .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
    }
    .actionPlate(round: false) { $0.modifier(ControlGlass()) }
    .fixedSize()
    .accessibilityIdentifier("shelfList.filter")
  }

  private func reload() {
    paged = Self.model(shortcut: shortcut, type: type, filter: filter, content: content)
  }

  private static func model(shortcut: MediaShortcut, type: MediaType, filter: CatalogFilter,
                            content: VideoContentService) -> PagedItemsModel {
    // A filter may leave a page empty: that is not a sick server then.
    PagedItemsModel(emptyIsFailure: !filter.isActive) { page in
      // Filtered on the device: a page that leaves nothing would end the list, so keep fetching (up to 10 pages)
      // until something passes or the server has no more.
      var next = page
      for _ in 0..<10 {
        let result = try await content.fetch(shortcut: shortcut, contentType: type, page: next)
        let kept = filter.apply(to: result.items)
        let current = result.pagination.current
        let hasMore = current < result.pagination.total
        if !kept.isEmpty || !hasMore || !filter.isActive {
          return ItemsPage(items: kept, pagination: result.pagination)
        }
        next = current + 1
      }
      return ItemsPage(items: [], pagination: nil)
    }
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
  static let order: [MediaShortcut] = [.popular, .fresh, .hot]

  @Binding var selected: MediaShortcut

  var body: some View {
    HStack(spacing: 2) {
      ForEach(Self.order, id: \.self) { value in
        let isSelected = value == selected
        Button { withAnimation(.snappy) { selected = value } } label: {
          Text(Self.title(value))
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background { if isSelected { Capsule().fill(Color.white) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
