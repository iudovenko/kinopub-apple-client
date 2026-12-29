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
  /// How many titles the whole list has: the server's count, or what came once the last page is in; nil unknown.
  private(set) var totalCount: Int?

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
    totalCount = nil
    do {
      let result = try await fetch(nil)
      guard generation == self.generation else { return }
      if emptyIsFailure, result.items.isEmpty { throw URLError(.badServerResponse) }
      items = result.items
      // The fetch may have skipped pages (a filtered list): go on after the page it ended on.
      page = result.pagination?.current ?? 1
      hasMore = Self.hasMore(result, receivedNew: !result.items.isEmpty)
      totalCount = result.pagination?.totalItems ?? (hasMore ? nil : items.count)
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
        if totalCount == nil, !hasMore { totalCount = items.count }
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

/// Scrollable poster grid with an optional header, skeletons while loading, an error state and pagination. Given a
/// `wallTitle`, a TV shows it as a wall (`WallPage`): the name and count on top, `controls` at the far end, instead
/// of `header`.
struct PagedItemsGridView<Header: View, Controls: View>: View {

  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  var model: PagedItemsModel
  var errorIdentifier = "pagedItems.error"
  var wallTitle: Text?
  /// Before the count under the wall's name: «Актёр · 12 тайтлов», «👁 10 тыс. · 24 тайтла».
  var wallCaption: Text?
  /// After `controls` (see `WallPage.trailing`).
  var wallTrailing: AnyView?
  @ViewBuilder let controls: () -> Controls
  @ViewBuilder let header: () -> Header

  init(model: PagedItemsModel, errorIdentifier: String = "pagedItems.error", wallTitle: Text?,
       wallCaption: Text? = nil, wallTrailing: AnyView? = nil, @ViewBuilder controls: @escaping () -> Controls,
       @ViewBuilder header: @escaping () -> Header) {
    self.model = model
    self.errorIdentifier = errorIdentifier
    self.wallTitle = wallTitle
    self.wallCaption = wallCaption
    self.wallTrailing = wallTrailing
    self.controls = controls
    self.header = header
  }

  private var columns: [GridItem] { PosterGrid.columns(sizeClass, metrics: metrics) }
  private var isWall: Bool { metrics.wallTitleSize != nil && wallTitle != nil }

  var body: some View {
    page
      .refreshable { await model.reload() }
      // Keyed by the model: a list that swaps its model (another sort or filter) starts the new one in place.
      .task(id: ObjectIdentifier(model)) { await model.start() }
  }

  @ViewBuilder
  private var page: some View {
    if isWall, let wallTitle {
      // Another order or list is another model: the page and its controls stay, only the posters change.
      WallPage(title: wallTitle, subtitle: wallSubtitle, controls: { controls() }, trailing: wallTrailing, content: { list })
    } else {
      ScrollView {
        header()
        list
      }
      .background(Color.KinoPub.background)
    }
  }

  private var wallSubtitle: Text? {
    let count = model.totalCount.map { Text("Bookmark_ItemsCount \($0)") }
    switch (wallCaption, count) {
    case let (caption?, count?): return caption + Text(verbatim: " · ") + count
    case let (caption?, nil): return caption
    case let (nil, count): return count
    }
  }

  @ViewBuilder
  private var list: some View {
    switch model.phase {
    case .failed:
      ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline", identifier: errorIdentifier) {
        Task { await model.reload() }
      }
      .frame(minHeight: 300)
      .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
        Task { await model.reload() }
      }
    case .loading, .loaded:
      if model.phase == .loaded && model.items.isEmpty {
        ContentUnavailableView("Search_NoResults", systemImage: "film.stack")
          .frame(minHeight: 300)
          .accessibilityIdentifier("pagedItems.empty")
      } else if isWall {
        // The screen's margins at the sides (the wall runs under the overscan margin) and room for the focus lift.
        grid(spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics))
          .padding(.horizontal, screenInset)
          .padding(.top, metrics.cardFocusRoom)
      } else {
        grid(spacing: 22)
          .padding(16)
      }
    }
  }

  private func grid(spacing: CGFloat) -> some View {
    LazyVGrid(columns: columns, spacing: spacing) {
      ForEach(model.items) { item in
        NavigationLink(value: AppRoute.details(item)) {
          ContentItemView(mediaItem: item, showsOriginalTitle: true)
            .onAppear { model.loadMore(after: item) }
        }
        .cardButtonStyle()
        .opensTitle(item.id)
      }
    }
  }
}

extension PagedItemsGridView where Controls == EmptyView {
  /// `wallTitle`: a TV shows the page as a wall with that name (and `wallCaption` before the count) instead of `header`.
  init(model: PagedItemsModel, errorIdentifier: String = "pagedItems.error", wallTitle: Text? = nil,
       wallCaption: Text? = nil, @ViewBuilder header: @escaping () -> Header) {
    self.init(model: model, errorIdentifier: errorIdentifier, wallTitle: wallTitle, wallCaption: wallCaption,
              controls: { EmptyView() }, header: header)
  }
}
