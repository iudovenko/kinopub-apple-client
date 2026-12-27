//
//  KindSearchModel.swift
//  KinoPubAppleClient
//

import Foundation
import Observation
import KinoPubBackend
import KinoPubLogging
import OSLog

/// A search that answers by kind: movies, series and the rest, each with its own count and pages.
@MainActor
@Observable
final class KindSearchModel {
  enum Group: CaseIterable, Hashable {
    case movies, series, other

    /// What to ask the server for; the rest is picked out of the answer about everything.
    var type: MediaType? {
      switch self {
      case .movies: .movie
      case .series: .serial
      case .other: nil
      }
    }

    init(_ item: MediaItem) {
      switch MediaType(rawValue: item.type) {
      case .movie: self = .movies
      case .serial: self = .series
      default: self = .other
      }
    }
  }

  struct Found {
    var items: [MediaItem]
    var pagination: Pagination?

    var total: Int { max(pagination?.totalItems ?? 0, items.count) }
    var hasMore: Bool { pagination.map { $0.current < $0.total } ?? false }
  }

  var query = "" {
    didSet { if query != oldValue { schedule() } }
  }
  /// The kind shown alone; nil: all of them, the first titles of each.
  var shown: Group?
  /// Kinds that have something, the one with the best match first.
  private(set) var groups: [Group] = []
  private(set) var found: [Group: Found] = [:]
  private(set) var phase: LoadPhase = .loaded
  private(set) var recents: [String] = RecentSearches().values

  @ObservationIgnored private let content: VideoContentService
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var loadingMore: Set<Group> = []

  init(content: VideoContentService) {
    self.content = content
    #if DEBUG
    query = UserDefaults.standard.string(forKey: "searchQuery") ?? ""
    if isSearching { load() }
    #endif
  }

  var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  var isSearching: Bool { trimmedQuery.count >= SearchModel.minQueryLength }

  /// At once, without waiting for the typing to stop.
  func load() {
    task?.cancel()
    task = Task { await run() }
  }

  func loadMore(_ group: Group, after item: MediaItem) {
    guard let type = group.type, let current = found[group], current.hasMore, current.items.last?.id == item.id,
          let page = current.pagination?.current, loadingMore.insert(group).inserted else { return }
    let text = trimmedQuery
    Task {
      defer { loadingMore.remove(group) }
      guard let next = await answer(text, type: type, page: page + 1), text == trimmedQuery else { return }
      let known = Set(found[group]?.items.map(\.id) ?? [])
      let fresh = next.items.filter { !known.contains($0.id) }
      found[group]?.items += fresh
      // A page with nothing new would be asked for again and again.
      found[group]?.pagination = fresh.isEmpty ? nil : next.pagination
    }
  }

  func select(recent: String) {
    query = recent
    commit()
    load()
  }

  /// Remembers the query: on submit and when a title is opened, not on every letter.
  func commit() {
    guard isSearching else { return }
    recents = RecentSearches().add(trimmedQuery)
  }

  func remove(recent: String) { recents = RecentSearches().remove(recent) }

  func clearRecents() {
    RecentSearches().clear()
    recents = []
  }

  private func schedule() {
    task?.cancel()
    guard isSearching else {
      clear()
      phase = .loaded
      return
    }
    // The old titles stay while the new ones come; with none there, the page says it is looking.
    if groups.isEmpty { phase = .loading }
    task = Task {
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled else { return }
      await run()
    }
  }

  private func run() async {
    let text = trimmedQuery
    phase = .loading
    async let moviesAnswer = answer(text, type: .movie)
    async let seriesAnswer = answer(text, type: .serial)
    async let everythingAnswer = answer(text, type: nil)
    let (movies, series, everything) = await (moviesAnswer, seriesAnswer, everythingAnswer)
    guard !Task.isCancelled, text == trimmedQuery else { return }
    guard movies != nil || series != nil || everything != nil else {
      clear()
      phase = .failed
      return
    }
    let mixed = everything?.items ?? []
    func rest(_ group: Group) -> Found { Found(items: mixed.filter { Group($0) == group }) }
    found = [.movies: movies.map { Found(items: $0.items, pagination: $0.pagination) } ?? rest(.movies),
             .series: series.map { Found(items: $0.items, pagination: $0.pagination) } ?? rest(.series),
             .other: rest(.other)]
    let best = mixed.first.map(Group.init)
    let filled = Group.allCases.filter { found[$0]?.items.isEmpty == false }
    groups = filled.filter { $0 == best } + filled.filter { $0 != best }
    if let shown, !groups.contains(shown) { self.shown = nil }
    phase = .loaded
  }

  private func clear() {
    groups = []
    found = [:]
    shown = nil
  }

  private func answer(_ text: String, type: MediaType?, page: Int? = nil) async -> ItemsPage? {
    #if DEBUG
    if let fixture = DesignFixtures.search(query: text, type: type) { return fixture }
    #endif
    do {
      return try await content.searchItems(query: text, type: type, page: page)
    } catch {
      if !Task.isCancelled { Logger.app.error("Search failed: \(String(reflecting: error), privacy: .public)") }
      return nil
    }
  }
}
