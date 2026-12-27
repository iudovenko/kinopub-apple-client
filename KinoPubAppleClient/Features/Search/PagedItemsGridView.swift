//
//  PagedItemsGridView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

/// Paginated list of regular items (collection content, genre content).
@MainActor
@Observable
final class PagedItemsModel {

  typealias Fetch = (_ page: Int?) async throws -> ItemsPage

  private(set) var items: [MediaItem] = MediaItem.skeletonMock()
  private(set) var phase: LoadPhase = .loading

  private let fetch: Fetch
  private var page = 0
  private var hasMore = false
  private var isLoadingMore = false
  private var generation = 0
  private var started = false

  /// `emptyIsFailure`: the list can not be empty (collection content, a genre), so an empty first page means a
  /// sick server and shows Retry instead of "nothing found".
  private let emptyIsFailure: Bool

  init(emptyIsFailure: Bool = false, fetch: @escaping Fetch) {
    self.emptyIsFailure = emptyIsFailure
    self.fetch = fetch
  }

  func start() async {
    guard !started else { return }
    started = true
    await reload()
    // Left before the answer came: the next visit asks again instead of showing blank posters for good.
    if phase == .loading { started = false }
  }

  func reload() async {
    generation += 1
    let generation = generation
    page = 0
    hasMore = false
    isLoadingMore = false
    phase = .loading
    items = MediaItem.skeletonMock()
    do {
      let result = try await fetch(nil)
      guard generation == self.generation else { return }
      if emptyIsFailure, result.items.isEmpty { throw URLError(.badServerResponse) }
      items = result.items
      // The fetch may have skipped pages (a filtered list): go on after the page it ended on.
      page = result.pagination?.current ?? 1
      hasMore = Self.hasMore(result, receivedNew: !result.items.isEmpty)
      phase = .loaded
    } catch {
      guard generation == self.generation, !Task.isCancelled else { return }
      Logger.app.error("Paged items failed: \(String(reflecting: error), privacy: .public)")
      items = []
      phase = .failed
    }
  }

  func loadMore(after item: MediaItem) {
    guard phase == .loaded, hasMore, !isLoadingMore, items.last?.id == item.id else { return }
    isLoadingMore = true
    let generation = generation
    let next = page + 1
    Task {
      defer { isLoadingMore = false }
      do {
        let result = try await fetch(next)
        guard generation == self.generation else { return }
        var seen = Set(items.map(\.id))
        let fresh = result.items.filter { seen.insert($0.id).inserted }
        items += fresh
        page = max(result.pagination?.current ?? next, next)
        hasMore = Self.hasMore(result, receivedNew: !fresh.isEmpty)
      } catch {
        // Stop paginating quietly: the loaded part stays usable.
        if generation == self.generation { hasMore = false }
      }
    }
  }

  /// Pagination info is not confirmed for every endpoint: without it, stop when a page brings nothing new.
  private static func hasMore(_ result: ItemsPage, receivedNew: Bool) -> Bool {
    guard receivedNew else { return false }
    if let pagination = result.pagination { return pagination.current < pagination.total }
    return false
  }
}

/// Scrollable poster grid with an optional header, skeletons while loading, an error state and pagination.
struct PagedItemsGridView<Header: View, Controls: View>: View {

  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  var model: PagedItemsModel
  var errorIdentifier = "pagedItems.error"
  /// A TV's headline (see `WallPage`); elsewhere the navigation bar and `header` say it.
  let title: Text
  var subtitle: Text?
  var cover: URL?
  /// The page's frame when it has one of its own; otherwise the first titles'.
  var art: PageArt?
  @ViewBuilder let controls: () -> Controls
  @ViewBuilder let header: () -> Header

  @FocusState private var focus: Int?
  /// The focus waits on a blank poster: the first real one takes it over.
  @State private var waitsOnPlaceholder = false

  private var isWall: Bool { metrics.showsWalls }
  private var hasArt: Bool { model.phase == .loading || !model.items.isEmpty }

  var body: some View {
    WallPage(title: title, subtitle: subtitle, cover: cover,
             firstArt: model.phase == .loaded ? URL(string: model.items.first?.posters.medium ?? "") : cover,
             art: art ?? (model.phase == .loaded ? PageArt.first(of: model.items) : nil), hasArt: hasArt) {
      controls()
    } content: {
      if !isWall { header() }
      switch model.phase {
      case .failed:
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline", identifier: errorIdentifier) {
          Task { await model.reload() }
        }
        .frame(minHeight: metrics.isFocusDriven ? 560 : 300)
        .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
          Task { await model.reload() }
        }
      case .loading, .loaded:
        if model.phase == .loaded && model.items.isEmpty {
          ContentUnavailableView("Search_NoResults", systemImage: "film.stack")
            .frame(maxWidth: .infinity, minHeight: metrics.isFocusDriven ? 560 : 300)
            .accessibilityIdentifier("pagedItems.empty")
        } else {
          grid
        }
      }
    }
    .pageRefreshable { await model.reload() }
    // Another order or list is another model: the page and its controls stay, only the posters change.
    .task(id: ObjectIdentifier(model)) { await model.start() }
    .onChange(of: ObjectIdentifier(model)) { waitsOnPlaceholder = false }
    .onChange(of: focus) { _, id in
      if id != nil { waitsOnPlaceholder = model.phase == .loading }
    }
    .onChange(of: model.phase) { _, phase in
      guard phase == .loaded, waitsOnPlaceholder, let first = model.items.first else { return }
      waitsOnPlaceholder = false
      Task { focus = first.id }
    }
  }

  private var grid: some View {
    LazyVGrid(columns: PosterGrid.columns(sizeClass, metrics: metrics), spacing: metrics.posterGridRowSpacing ?? 22) {
      ForEach(model.items) { item in
        Group {
          if item.skeleton ?? false {
            // Takes the focus while the page loads (with nowhere to stand it went off to the tabs) and opens nothing.
            Button {} label: { ContentItemView(mediaItem: item, showsOriginalTitle: true) }
          } else {
            NavigationLink(value: AppRoute.details(item)) {
              ContentItemView(mediaItem: item, showsOriginalTitle: true)
                .showsArtInFocus(item)
                .onAppear { model.loadMore(after: item) }
            }
            .opensTitle(item.id)
          }
        }
        .cardButtonStyle()
        .focused($focus, equals: item.id)
      }
    }
    .padding(.horizontal, isWall ? screenInset : 16)
    .padding(.vertical, isWall ? metrics.cardFocusRoom : 16)
  }
}
