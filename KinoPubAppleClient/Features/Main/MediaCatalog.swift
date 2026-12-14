//
//  MediaCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 27.07.2023.
//

import Foundation
import Observation
import KinoPubBackend
import KinoPubUI
import OSLog
import KinoPubLogging
import Combine

/// The Main feed: one content type + sort, loaded page by page.
///
/// Loading rules: the first page is loaded once (`loadIfNeeded`, safe to call on every appearance); further pages
/// only come from `loadMoreContent` / `fillFilteredResults`; one request at a time. Every (re)start bumps
/// `generation` and cancels the running request, so a late page of the previous type / sort is dropped.
@MainActor
@Observable
class MediaCatalog {

  private var authState: AuthState
  private var errorHandler: ErrorHandler
  private var itemsService: VideoContentService
  private var bag = Set<AnyCancellable>()

  public var items: [MediaItem] = MediaItem.skeletonMock()
  public var pagination: Pagination?
  public var contentType: MediaType = .movie {
    didSet { if contentType != oldValue { hop { $0.reload() } } }
  }
  public var shortcut: MediaShortcut = .popular {
    didSet { if shortcut != oldValue { hop { $0.reload() } } }
  }
  var filter = MediaFilter() {
    didSet {
      guard filter != oldValue else { return }
      hop { $0.autoLoadedPages = 0; $0.fillFilteredResults() }
    }
  }
  /// `true` when the first page failed to load, so the UI can offer a retry instead of endless skeletons.
  public var loadFailed: Bool = false
  /// Why the first load failed, so the failed screen says the truth (offline, server).
  public var loadError: UserFacingError?

  /// The running request (first page, next page or refresh); `nil` when idle.
  private var loadTask: Task<Void, Never>?
  private var generation = 0
  private var autoLoadedPages = 0

  /// Items after the client-side filter (skeleton placeholders always pass).
  var filteredItems: [MediaItem] { filter.apply(to: items) }

  private var showsSkeleton: Bool { items.contains { $0.skeleton ?? false } }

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

  // MARK: - Loading

  /// Loads the first page unless it is already there or on its way. Called on every appearance of the screen.
  func loadIfNeeded() {
    guard pagination == nil, loadTask == nil else { return }
    startLoad(page: nil)
  }

  /// Next page when the last visible item appears.
  func loadMoreContent(after item: MediaItem) {
    guard let pagination, pagination.hasNextPage, loadTask == nil, filteredItems.last?.id == item.id else { return }
    Logger.app.debug("load more content after item: \(item.id)")
    startLoad(page: pagination.current + 1)
  }

  /// With an active filter the visible list can be much shorter than the loaded one, so keep pulling pages
  /// (bounded) until the screen is reasonably filled.
  func fillFilteredResults() {
    guard filter.isActive, let pagination, pagination.hasNextPage, loadTask == nil,
          filteredItems.count < 24, autoLoadedPages < 6 else {
      return
    }
    autoLoadedPages += 1
    let task = startLoad(page: pagination.current + 1)
    Task {
      await task?.value
      fillFilteredResults()
    }
  }

  /// Pull to refresh: the current items stay until the new first page arrives; returns when it did (or failed),
  /// so the refresh spinner lasts as long as the request.
  func refresh() async {
    autoLoadedPages = 0
    // Only our own toast: the handler is shared with the other screens.
    errorHandler.reset(owner: self)
    Logger.app.debug("refetch items")
    await startLoad(page: nil)?.value
  }

  /// Start over with placeholders: another content type / sort, retry after a failure, sign-in.
  func reload() {
    items = MediaItem.skeletonMock()
    pagination = nil
    loadFailed = false
    loadError = nil
    autoLoadedPages = 0
    errorHandler.reset(owner: self)
    startLoad(page: nil)
  }

  /// Cancels whatever is running and requests `page` (`nil` = first page, replacing the items).
  @discardableResult
  private func startLoad(page: Int?) -> Task<Void, Never>? {
    // Signed out: the sign-in observer (see `subscribe`) starts the load.
    guard authState.userState == .authorized else { return nil }
    loadTask?.cancel()
    generation += 1
    let generation = generation
    let shortcut = shortcut
    let contentType = contentType
    let task = Task { [weak self] in
      guard let self else { return }
      defer { if generation == self.generation { self.loadTask = nil } }
      do {
        let data = try await itemsService.fetch(shortcut: shortcut, contentType: contentType, page: page)
        guard generation == self.generation, !Task.isCancelled else { return }
        handleData(data, replacing: page == nil)
      } catch {
        // Superseded requests stay silent: a refresh or a type change cancelled them on purpose.
        guard generation == self.generation, !Task.isCancelled else { return }
        Logger.app.debug("fetch items error: \(error)")
        if page == nil, showsSkeleton {
          items = []
          loadFailed = true
          loadError = UserFacingError(error)?.adjusted(sessionIsAlive: authState.userState == .authorized)
          // The failed view already explains it and offers a retry: no toast on top.
          return
        }
        errorHandler.setError(error, owner: self)
      }
    }
    loadTask = task
    return task
  }

  private func handleData(_ data: PaginatedData<MediaItem>, replacing: Bool) {
    loadFailed = false
    let base = replacing || showsSkeleton ? [] : items
    items = base.appendingUnique(data.items, by: \.id)
    pagination = data.pagination
  }

  // MARK: - Observing

  /// Runs `work` on the next main-actor turn, so it sees the value that was just stored (what the Combine
  /// `receive(on:)` hop used to guarantee).
  private func hop(_ work: @escaping @MainActor (MediaCatalog) -> Void) {
    Task { @MainActor [weak self] in
      guard let self else { return }
      work(self)
    }
  }

  private func subscribe() {
    // Every sign-in (first launch, or logout and back in with another account) starts the feed over.
    authState.userStatePublisher
      .removeDuplicates()
      .dropFirst()
      .filter { $0 == .authorized }
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.reload()
      }.store(in: &bag)
  }
}
