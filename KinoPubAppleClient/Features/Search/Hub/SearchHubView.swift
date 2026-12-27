//
//  SearchHubView.swift
//  KinoPubAppleClient
//
//  A TV's search: the system's field and keyboard, and what was found beside or under it, movies and series apart.
//  Nothing typed: recent queries and what is popular.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct SearchHubView: View {
  let content: VideoContentService
  /// Screens over the search: one more means a title was opened, and its query is worth remembering.
  let openedScreens: Int

  @State private var holder: LazyModel<KindSearchModel>
  @Environment(\.screenInset) private var rootInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(NetworkMonitor.self) private var network
  private var model: KindSearchModel { holder.value }
  private var screenInset: CGFloat { metrics.searchInset ?? rootInset }

  /// How many titles of a kind stand on the page of all kinds: two lines beside the keyboard.
  private static let perKind = 8
  /// Four posters across beside the keyboard, six when it stands on top.
  private static let columns = [GridItem(.adaptive(minimum: 240), spacing: 40, alignment: .top)]

  init(content: VideoContentService, openedScreens: Int) {
    self.content = content
    self.openedScreens = openedScreens
    _holder = State(wrappedValue: LazyModel { KindSearchModel(content: content) })
  }

  var body: some View {
    @Bindable var model = model
    ScrollView {
      Group {
        if model.isSearching { results } else { start }
      }
      .padding(.vertical, 8)
      .environment(\.screenInset, screenInset)
    }
    .searchField(text: $model.query, isPresented: .constant(true), prompt: Text("Search_Prompt"))
    .onSubmit(of: .search) { model.commit() }
    .onChange(of: openedScreens) { old, new in if new > old { model.commit() } }
  }

  // MARK: - Nothing typed

  private var start: some View {
    VStack(alignment: .leading, spacing: metrics.shelfSpacing) {
      RecentSearchesView(recents: model.recents, onSelect: { model.select(recent: $0) },
                         onRemove: { model.remove(recent: $0) }, onClear: { model.clearRecents() })
      ItemsShelfView(title: "Search_PopularMovies", shortcut: .popular, type: .movie, content: content,
                     identifierPrefix: "search")
      ItemsShelfView(title: "Search_PopularSeries", shortcut: .popular, type: .serial, content: content,
                     identifierPrefix: "search")
      GenresShelfView(content: content, reloadToken: 0)
    }
    .accessibilityIdentifier("search.start")
  }

  // MARK: - Found

  @ViewBuilder
  private var results: some View {
    if !model.groups.isEmpty {
      VStack(alignment: .leading, spacing: 34) {
        kinds
        ForEach(model.shown.map { [$0] } ?? model.groups, id: \.self) { group in section(group) }
      }
      .padding(.horizontal, screenInset)
    } else if model.phase == .loading {
      ProgressView()
        .frame(maxWidth: .infinity, minHeight: 420)
    } else if model.phase == .failed {
      MessageStateView(systemImage: network.isOnline ? "xmark.icloud" : "wifi.slash", title: "Search_LoadFailed",
                       message: network.isOnline ? "MediaItem_LoadFailed_Server" : "Error_Offline",
                       primary: .init("Error_Retry", systemImage: "arrow.clockwise",
                                      identifier: "search.error.retry") { model.load() },
                       identifier: "search.error")
        .frame(maxWidth: .infinity, minHeight: 420)
    } else {
      MessageStateView(systemImage: "magnifyingglass", title: "Search_NoResults", message: "Search_NoResults_Hint",
                       identifier: "discover.empty")
        .frame(maxWidth: .infinity, minHeight: 420)
    }
  }

  /// «Всё · Фильмы 8 · Сериалы 5»: a kind alone lists everything found in it.
  private var kinds: some View {
    HStack(spacing: 14) {
      kindTab(nil, count: nil)
      ForEach(model.groups, id: \.self) { kindTab($0, count: model.found[$0]?.total) }
    }
    .focusGroup()
  }

  private func kindTab(_ group: KindSearchModel.Group?, count: Int?) -> some View {
    let isSelected = model.shown == group
    return Button { model.shown = group } label: {
      HStack(spacing: 10) {
        Text(name(group))
        if let count { Text(verbatim: "\(count)").opacity(0.55) }
      }
      .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
      .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
      .padding(.horizontal, metrics.chipPadding ?? 14)
      .frame(height: metrics.chipHeight ?? 36)
      .background(Color.white.opacity(isSelected ? 1 : 0.1), in: Capsule())
    }
    .chipButtonStyle()
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier("search.kind")
  }

  private func name(_ group: KindSearchModel.Group?) -> LocalizedStringKey {
    switch group {
    case nil: "Discover_All"
    case .movies: MediaType.movie.filterTitle
    case .series: MediaType.serial.filterTitle
    case .other: "Search_Kind_Other"
    }
  }

  private func section(_ group: KindSearchModel.Group) -> some View {
    let found = model.found[group] ?? .init(items: [])
    let isAlone = model.shown == group
    return VStack(alignment: .leading, spacing: 20) {
      if !isAlone {
        Text(name(group))
          .font(.system(size: metrics.sectionTitleSize ?? 34, weight: .heavy))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
      }
      LazyVGrid(columns: Self.columns, spacing: 40) {
        ForEach(isAlone ? found.items : Array(found.items.prefix(Self.perKind))) { item in
          NavigationLink(value: AppRoute.details(item)) {
            // The name and what is on the poster (ratings, 4K, ✓); the kind only where kinds are mixed.
            ContentItemView(mediaItem: item, showsKind: group == .other)
          }
          .cardButtonStyle()
          .opensTitle(item.id)
          .accessibilityIdentifier("search.result")
          .onAppear { if isAlone { model.loadMore(group, after: item) } }
        }
      }
      .focusGroup()
      if !isAlone, found.total > Self.perKind {
        Button { model.shown = group } label: {
          Text("Search_ShowAll \(found.total)")
            .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(height: metrics.chipHeight ?? 36)
            .background(Color.white.opacity(0.1), in: Capsule())
        }
        .chipButtonStyle()
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusGroup()
        .accessibilityIdentifier("search.showAll")
      }
    }
  }
}
