//
//  CollectionsModel.swift
//  KinoPubAppleClient
//

import Foundation
import Observation
import Combine
import KinoPubBackend
import KinoPubLogging
import OSLog

/// "All collections": server-side title search (3+ characters), sorting and pagination. Loaded pages are cached
/// per (title, sort, direction), so switching back to a previous query or sort is instant.
@MainActor
@Observable
final class CollectionsModel {

  static let minServerQueryLength = 3
  private static let perPage = 20

  var query = "" { didSet { if query != oldValue { scheduleApply() } } }
  var sort: CollectionSort = .watchers { didSet { if sort != oldValue { scheduleApply() } } }
  var descending = true { didSet { if descending != oldValue { scheduleApply() } } }
  private(set) var items: [MediaCollection] = []
  private(set) var phase: LoadPhase = .loading

  private struct Key: Hashable {
    let title: String
    let sort: CollectionSort
    let descending: Bool
  }

  private struct Snapshot {
    var items: [MediaCollection]
    var page: Int
    var hasMore: Bool
  }

  private let content: VideoContentService
  private var cache: [Key: Snapshot] = [:]
  private var key: Key
  private var isLoadingMore = false
  private var task: Task<Void, Never>?
  private var debounce: Task<Void, Never>?

  init(content: VideoContentService) {
    self.content = content
    key = Key(title: "", sort: .watchers, descending: true)
  }

  /// Typing and sort changes settle for 0.4 s before the request is made.
  private func scheduleApply() {
    debounce?.cancel()
    debounce = Task { [weak self] in
      try? await Task.sleep(for: .seconds(0.4))
      guard !Task.isCancelled else { return }
      self?.apply()
    }
  }

  private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

  /// Queries shorter than the server minimum filter what is already loaded.
  var visibleItems: [MediaCollection] {
    let text = trimmedQuery
    guard !text.isEmpty, text.count < Self.minServerQueryLength else { return items }
    return items.filter { TextMatch.contains($0.title, text) }
  }

  func start() {
    guard task == nil, cache[key] == nil else { return }
    apply()
  }

  func retry() {
    cache[key] = nil
    apply()
  }

  private func apply() {
    task?.cancel()
    let text = trimmedQuery
    key = Key(title: text.count >= Self.minServerQueryLength ? text : "", sort: sort, descending: descending)
    isLoadingMore = false
    if let snapshot = cache[key] {
      items = snapshot.items
      phase = .loaded
      return
    }
    items = []
    phase = .loading
    fetch(page: 1)
  }

  func loadMore(after collection: MediaCollection) {
    guard phase == .loaded, !isLoadingMore, let snapshot = cache[key], snapshot.hasMore,
          visibleItems.last?.id == collection.id else { return }
    isLoadingMore = true
    fetch(page: snapshot.page + 1)
  }

  private func fetch(page: Int) {
    let key = key
    task = Task { [weak self] in
      guard let self else { return }
      do {
        #if DEBUG
        if page == 1, key.title.isEmpty, let fixture = DesignFixtures.collections() {
          cache[key] = Snapshot(items: fixture, page: 1, hasMore: false)
          items = fixture
          phase = .loaded
          isLoadingMore = false
          return
        }
        #endif
        let result = try await content.fetchCollections(title: key.title.isEmpty ? nil : key.title,
                                                        sort: key.sort,
                                                        descending: key.descending,
                                                        page: page == 1 ? nil : page)
        guard key == self.key else { return }
        if EmptyResultPolicy.isSuspiciousCollections(itemsEmpty: result.items.isEmpty, page: page == 1 ? nil : page, title: key.title) {
          throw URLError(.badServerResponse)
        }
        var snapshot = cache[key] ?? Snapshot(items: [], page: 0, hasMore: false)
        var seen = Set(snapshot.items.map(\.id))
        let fresh = result.items.filter { seen.insert($0.id).inserted }
        snapshot.items += fresh
        snapshot.page = page
        // Without pagination info, a full page means there may be more; a page with nothing new means the end.
        if let pagination = result.pagination {
          snapshot.hasMore = pagination.current < pagination.total && !fresh.isEmpty
        } else {
          snapshot.hasMore = result.items.count >= Self.perPage && !fresh.isEmpty
        }
        cache[key] = snapshot
        items = snapshot.items
        phase = .loaded
      } catch {
        guard key == self.key, !Task.isCancelled else { return }
        Logger.app.error("Collections failed: \(String(reflecting: error), privacy: .public)")
        if page == 1 { phase = .failed } else { cache[key]?.hasMore = false }
      }
      isLoadingMore = false
    }
  }
}
