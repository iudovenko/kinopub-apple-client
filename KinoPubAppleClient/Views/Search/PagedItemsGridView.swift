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
final class PagedItemsModel: ObservableObject {

  typealias Fetch = (_ page: Int?) async throws -> ItemsPage

  @Published private(set) var items: [MediaItem] = MediaItem.skeletonMock()
  @Published private(set) var phase: LoadPhase = .loading

  private let fetch: Fetch
  private var page = 0
  private var hasMore = false
  private var isLoadingMore = false
  private var generation = 0
  private var started = false

  init(fetch: @escaping Fetch) {
    self.fetch = fetch
  }

  func start() async {
    guard !started else { return }
    started = true
    await reload()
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
      items = result.items
      page = 1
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
        page = next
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

  @EnvironmentObject var network: NetworkMonitor
  @ObservedObject var model: PagedItemsModel
  @ViewBuilder let header: () -> Header

  private let columns = [GridItem(.adaptive(minimum: 130), spacing: 16, alignment: .top)]

  var body: some View {
    ScrollView {
      header()
      switch model.phase {
      case .failed:
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") {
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
        } else {
          LazyVGrid(columns: columns, spacing: 22) {
            ForEach(model.items) { item in
              NavigationLink(value: SearchRoutes.details(item)) {
                ContentItemView(mediaItem: item)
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
    .task { await model.start() }
  }
}
