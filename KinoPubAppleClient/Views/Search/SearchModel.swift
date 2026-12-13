//
//  SearchModel.swift
//  KinoPubAppleClient
//

import Foundation
import Combine
import KinoPubBackend
import KinoPubLogging
import OSLog

/// State of the typed-search results.
@MainActor
final class SearchModel: ObservableObject {

  static let minQueryLength = 2

  #if DEBUG
  /// `-searchQuery <text>` launch argument pre-fills the search (UI tests cannot type in the simulator).
  @Published var query = UserDefaults.standard.string(forKey: "searchQuery") ?? ""
  #else
  @Published var query = ""
  #endif
  /// `nil` searches every content type.
  @Published var scope: MediaType?
  @Published var filter = MediaFilter()
  @Published private(set) var results: [MediaItem] = []
  @Published private(set) var phase: LoadPhase = .loaded
  @Published private(set) var recents: [String]

  private let content: VideoContentService
  private let store = RecentSearches()
  private var pagination: Pagination?
  private var task: Task<Void, Never>?
  private var generation = 0
  private var isLoadingMore = false
  private var bag = Set<AnyCancellable>()

  init(content: VideoContentService) {
    self.content = content
    recents = RecentSearches().values
    Publishers.CombineLatest($query.removeDuplicates(), $scope.removeDuplicates())
      .dropFirst()
      .debounce(for: .seconds(0.4), scheduler: DispatchQueue.main)
      .sink { [weak self] _, _ in self?.restart() }
      .store(in: &bag)
    if isSearching { restart() }   // a pre-filled query (debug launch argument) is searched right away
  }

  var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  var isSearching: Bool { trimmedQuery.count >= Self.minQueryLength }
  var filteredResults: [MediaItem] { filter.apply(to: results) }

  /// Genres present in the loaded results, for the filter sheet.
  var availableGenres: [TypeClass] {
    var seen = Set<Int>()
    return results.flatMap(\.genres)
      .filter { $0.title != nil && seen.insert($0.id).inserted }
      .sorted { ($0.title ?? "") < ($1.title ?? "") }
  }

  /// Recent queries matching what is typed, for `searchSuggestions`.
  var suggestions: [String] {
    let text = trimmedQuery
    guard !text.isEmpty else { return recents }
    return recents.filter { $0.localizedCaseInsensitiveContains(text) && $0.caseInsensitiveCompare(text) != .orderedSame }
  }

  // MARK: Recents

  /// Remember the current query. Called on submit and when a result is opened, not on every keystroke.
  func commitQuery() {
    guard isSearching else { return }
    recents = store.add(trimmedQuery)
  }

  func clearRecents() {
    store.clear()
    recents = []
  }

  func removeRecent(_ value: String) {
    recents = store.remove(value)
  }

  func select(recent: String) {
    query = recent
    restart()
    commitQuery()
  }

  // MARK: Loading

  func restart() {
    task?.cancel()
    generation += 1
    pagination = nil
    isLoadingMore = false
    results = []
    guard isSearching else {
      phase = .loaded
      return
    }
    phase = .loading
    fetch(page: nil)
  }

  func loadMore(after item: MediaItem) {
    guard phase == .loaded, !isLoadingMore, let pagination, pagination.current < pagination.total,
          filteredResults.last?.id == item.id else { return }
    isLoadingMore = true
    fetch(page: pagination.current + 1)
  }

  private func fetch(page: Int?) {
    let generation = generation
    let text = trimmedQuery
    let type = scope
    task = Task { [weak self] in
      guard let self else { return }
      do {
        let result = try await content.searchItems(query: text, type: type, page: page)
        guard generation == self.generation else { return }
        var seen = Set(results.map(\.id))
        results += result.items.filter { seen.insert($0.id).inserted }
        pagination = result.pagination
        phase = .loaded
      } catch {
        guard generation == self.generation, !Task.isCancelled else { return }
        Logger.app.error("Search failed: \(String(reflecting: error), privacy: .public)")
        // A failed "next page" is not worth an error screen; just stop paginating.
        if page == nil { phase = .failed } else { pagination = nil }
      }
      isLoadingMore = false
    }
  }
}
