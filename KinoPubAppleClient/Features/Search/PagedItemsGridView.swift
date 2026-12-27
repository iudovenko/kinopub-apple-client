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
struct PagedItemsGridView<Header: View>: View {

  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  var model: PagedItemsModel
  var errorIdentifier = "pagedItems.error"
  @ViewBuilder let header: () -> Header

  private var columns: [GridItem] { PosterGrid.columns(sizeClass, metrics: metrics) }

  var body: some View {
    ScrollView {
      header()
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
        } else {
          LazyVGrid(columns: columns, spacing: 22) {
            ForEach(model.items) { item in
              NavigationLink(value: AppRoute.details(item)) {
                ContentItemView(mediaItem: item, showsOriginalTitle: true)
                  .onAppear { model.loadMore(after: item) }
              }
              .buttonStyle(.plain)
            }
          }
          .padding(16)
        }
      }
    }
    .background(Color.KinoPub.background)
    .refreshable { await model.reload() }
    // Keyed by the model: a list that swaps its model (another sort or filter) starts the new one in place.
    .task(id: ObjectIdentifier(model)) { await model.start() }
  }
}
