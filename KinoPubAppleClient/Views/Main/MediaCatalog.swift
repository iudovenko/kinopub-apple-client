//
//  MediaCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import KinoPubBackend
import OSLog
import KinoPubLogging
import Combine

@MainActor
class MediaCatalog: ObservableObject {

  private var authState: AuthState
  private var errorHandler: ErrorHandler
  private var itemsService: VideoContentService
  private var bag = Set<AnyCancellable>()

  @Published public var items: [MediaItem] = MediaItem.skeletonMock()
  @Published public var pagination: Pagination?
  @Published public var contentType: MediaType = .movie
  @Published public var shortcut: MediaShortcut = .popular
  @Published var filter = MediaFilter()
  /// `true` when the first page failed to load, so the UI can offer a retry instead of endless skeletons.
  @Published public var loadFailed: Bool = false

  /// Items after the client-side filter (skeleton placeholders always pass).
  var filteredItems: [MediaItem] { filter.apply(to: items) }

  /// Genres present in the loaded items, for the filter sheet.
  var availableGenres: [TypeClass] {
    var seen = Set<Int>()
    return items.filter { !($0.skeleton ?? false) }
      .flatMap(\.genres)
      .filter { $0.title != nil && seen.insert($0.id).inserted }
      .sorted { ($0.title ?? "") < ($1.title ?? "") }
  }

  var title: String {
    contentType.title
  }

  init(itemsService: VideoContentService, authState: AuthState, errorHandler: ErrorHandler) {
    self.itemsService = itemsService
    self.authState = authState
    self.errorHandler = errorHandler
    subscribe()
  }

  func fetchItems() async {
    guard authState.userState == .authorized else {
      subscribeForAuth()
      return
    }

    do {
      let page = pagination.map { $0.current + 1 }
      let data = try await itemsService.fetch(shortcut: shortcut, contentType: contentType, page: page)
      handleData(data)
    } catch {
      Logger.app.debug("fetch items error: \(error)")
      if items.contains(where: { $0.skeleton ?? false }) {
        items = []
        loadFailed = true
      }
      errorHandler.setError(error)
    }
  }

  private func handleData(_ data: PaginatedData<MediaItem>) {
    loadFailed = false
    if items.first(where: { $0.skeleton ?? false }) != nil {
      items = data.items
    } else {
      items.append(contentsOf: data.items)
    }
    pagination = data.pagination
  }

  /// With an active filter the visible list can be much shorter than the loaded one, so keep pulling pages
  /// (bounded) until the screen is reasonably filled.
  func fillFilteredResults() {
    guard filter.isActive, let pagination, pagination.current < pagination.total, !isLoadingMore,
          filteredItems.count < 24, autoLoadedPages < 6 else {
      return
    }
    autoLoadedPages += 1
    isLoadingMore = true
    Task {
      await fetchItems()
      isLoadingMore = false
      fillFilteredResults()
    }
  }

  private var isLoadingMore = false
  private var autoLoadedPages = 0

  func loadMoreContent(after item: MediaItem) {
    guard let pagination = pagination else {
      return
    }

    let visible = filteredItems
    let thresholdIndex = visible.index(visible.endIndex, offsetBy: -1)
    if thresholdIndex == visible.firstIndex(of: item), pagination.current <= pagination.total {
      Logger.app.debug("load more content after item: \(item.id)")
      Task {
        await fetchItems()
      }
    }
  }

  @MainActor
  func refresh() {
    items = MediaItem.skeletonMock()
    pagination = nil
    loadFailed = false
    errorHandler.reset()
    Task {
      Logger.app.debug("refetch items")
      await fetchItems()
    }
  }

  private func subscribe() {
    $filter
      .dropFirst()
      .removeDuplicates()
      .sink { [weak self] _ in
        self?.autoLoadedPages = 0
        self?.fillFilteredResults()
      }.store(in: &bag)

    $contentType
      .dropFirst()
      .removeDuplicates()
      .sink { [weak self] _ in
      self?.refresh()
    }.store(in: &bag)

    $shortcut
      .dropFirst()
      .removeDuplicates()
      .sink { [weak self] _ in
      self?.refresh()
    }.store(in: &bag)
  }

  private func subscribeForAuth() {
    authState.$userState.filter({ $0 == .authorized })
      .first()
      .removeDuplicates()
      .sink { [weak self] _ in
      self?.refresh()
    }.store(in: &bag)
  }

}
