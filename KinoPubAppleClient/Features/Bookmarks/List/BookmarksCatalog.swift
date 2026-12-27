//
//  BookmarksCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.07.2023.
//

import Foundation
import Observation
import KinoPubBackend
import OSLog
import KinoPubLogging
import Combine

/// The Bookmarks tab: the folders, and the titles of the one picked (one screen, no push into a folder).
@MainActor
@Observable
class BookmarksCatalog {

  /// Order of a folder's titles: the API has no «date added», so «as on the server» is the first choice.
  enum Order: String, CaseIterable, Identifiable {
    case server, title, year
    var id: String { rawValue }
  }

  private var authState: AuthState
  private var contentService: VideoContentService
  private var errorHandler: ErrorHandler
  private var bag = Set<AnyCancellable>()
  /// The last page loaded of the shown folder.
  private var page = 1
  private var isLoadingMore = false
  /// Bumped by every load from the start: an older answer is dropped.
  private var loadGeneration = 0

  /// The folders.
  public var items: [Bookmark] = Bookmark.skeletonMock()
  public var loadFailed: Bool = false
  public var isLoaded: Bool = false

  /// The folder shown; remembered between launches.
  public var selectedFolderId: Int? {
    didSet { if let selectedFolderId { UserDefaults.standard.set(selectedFolderId, forKey: Self.lastFolderKey) } }
  }
  /// Titles of the shown folder, in server order.
  public var folderItems: [MediaItem] = MediaItem.skeletonMock()
  public var folderLoaded = false
  public var folderFailed = false
  public var order: Order = .server {
    didSet { if order != .server { Task { await loadAll() } } }
  }
  /// The server has more titles of the shown folder than are loaded.
  private(set) var hasMore = false

  /// The folder shown.
  var selectedFolder: Bookmark? { items.first { $0.id == selectedFolderId } }
  /// How many titles the folder has, not only the loaded ones.
  var folderCount: Int {
    hasMore ? max(selectedFolder.flatMap { Int($0.count) } ?? 0, folderItems.count) : folderItems.count
  }

  static let lastFolderKey = "bookmarks.selectedFolder"

  /// Titles of the shown folder in the order picked.
  var sortedItems: [MediaItem] {
    switch order {
    case .server: return folderItems
    case .title: return folderItems.sorted { $0.localizedTitle.localizedStandardCompare($1.localizedTitle) == .orderedAscending }
    case .year: return folderItems.sorted { $0.year > $1.year }
    }
  }

  init(itemsService: VideoContentService, authState: AuthState, errorHandler: ErrorHandler) {
    self.contentService = itemsService
    self.authState = authState
    self.errorHandler = errorHandler
    // Changed anywhere in the app: a title added on its page is here at once.
    NotificationCenter.default.publisher(for: .bookmarksChanged)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        guard let self, self.isLoaded else { return }
        Task { await self.refreshAfterBookmarkChange() }
      }
      .store(in: &bag)
  }

  func fetchItems() async {
    guard authState.userState == .authorized else {
      subscribeForAuth()
      return
    }

    do {
      #if DEBUG
      if let fixture = DesignFixtures.bookmarks() { items = fixture } else {
        items = try await contentService.fetchBookmarks().items
      }
      #else
      items = try await contentService.fetchBookmarks().items
      #endif
      loadFailed = false
      isLoaded = true
    } catch {
      Logger.app.debug("fetch bookmarks error: \(error)")
      if items.contains(where: { $0.skeleton ?? false }) {
        items = []
        loadFailed = true
      } else {
        errorHandler.setError(error, retry: { [weak self] in
          Task { await self?.fetchItems() }
        })
      }
      return
    }
    // The remembered folder if it is still there, otherwise the first one.
    let remembered = selectedFolderId ?? UserDefaults.standard.object(forKey: Self.lastFolderKey) as? Int
    let folder = items.first { $0.id == remembered } ?? items.first
    guard let folder else { return }
    if folder.id != selectedFolderId || !folderLoaded {
      await select(folderId: folder.id)
    }
  }

  /// Shows a folder: skeleton posters until its titles arrive.
  func select(folderId: Int) async {
    selectedFolderId = folderId
    folderItems = MediaItem.skeletonMock()
    folderLoaded = false
    folderFailed = false
    hasMore = false
    await fetchFolderItems()
  }

  func fetchFolderItems() async {
    guard let folderId = selectedFolderId else { return }
    // A refresh brings back as much of the folder as was on screen.
    let pages = folderLoaded ? page : 1
    loadGeneration += 1
    let generation = loadGeneration
    do {
      var loaded: [MediaItem] = []
      var more = false
      var last = 0
      repeat {
        last += 1
        let result = try await fetchPage(last, folderId: folderId)
        let known = Set(loaded.map(\.id))
        let fresh = result.items.filter { !known.contains($0.id) }
        loaded += fresh
        more = Self.hasMore(result, receivedNew: !fresh.isEmpty)
      } while more && last < pages
      guard folderId == selectedFolderId, generation == loadGeneration else { return }
      folderItems = loaded
      page = last
      hasMore = more
      isLoadingMore = false
      folderFailed = false
      folderLoaded = true
      if order != .server { await loadAll() }
    } catch {
      guard folderId == selectedFolderId, generation == loadGeneration else { return }
      Logger.app.debug("fetch bookmark items error: \(error)")
      if folderItems.contains(where: { $0.skeleton ?? false }) {
        folderItems = []
        folderFailed = true
      } else {
        errorHandler.setError(error, retry: { [weak self] in
          Task { await self?.fetchFolderItems() }
        })
      }
    }
  }

  /// The next page once the last card shows up.
  func loadMore(after item: MediaItem) async {
    guard hasMore, sortedItems.last?.id == item.id else { return }
    await loadNextPage()
  }

  /// Every page: an order of our own is only right over the whole folder.
  func loadAll() async {
    while hasMore, !Task.isCancelled {
      let before = page
      await loadNextPage()
      if page == before { return }
    }
  }

  /// After the folder picker of a poster changed something: counts and the shown folder.
  func refreshAfterBookmarkChange() async {
    if let folders = try? await contentService.fetchBookmarks().items { items = folders }
    // The first folder of all has just been made.
    guard selectedFolder != nil else { return await fetchItems() }
    await fetchFolderItems()
  }

  @Sendable @MainActor
  func refresh() async {
    items = Bookmark.skeletonMock()
    loadFailed = false
    folderLoaded = false
    Logger.app.debug("refetch bookmarks")
    await fetchItems()
  }

  private func loadNextPage() async {
    guard folderLoaded, hasMore, !isLoadingMore, let folderId = selectedFolderId else { return }
    isLoadingMore = true
    let generation = loadGeneration
    let next = page + 1
    do {
      let result = try await fetchPage(next, folderId: folderId)
      guard generation == loadGeneration else { return }
      let known = Set(folderItems.map(\.id))
      let fresh = result.items.filter { !known.contains($0.id) }
      folderItems += fresh
      page = next
      hasMore = Self.hasMore(result, receivedNew: !fresh.isEmpty)
      isLoadingMore = false
    } catch {
      // Quietly: the loaded part stays, and the last card asks again when it next shows up.
      Logger.app.debug("fetch more bookmark items error: \(error)")
      if generation == loadGeneration { isLoadingMore = false }
    }
  }

  private func fetchPage(_ page: Int, folderId: Int) async throws -> ItemsPage {
    #if DEBUG
    if let fixture = DesignFixtures.bookmarkItems(folderId: folderId) {
      return ItemsPage(items: page == 1 ? fixture : [], pagination: nil)
    }
    #endif
    return try await contentService.fetchBookmarkItems(id: "\(folderId)", page: page)
  }

  private static func hasMore(_ result: ItemsPage, receivedNew: Bool) -> Bool {
    guard receivedNew, let pagination = result.pagination else { return false }
    return pagination.current < pagination.total
  }

  private func subscribeForAuth() {
    authState.userStatePublisher.filter({ $0 == .authorized }).first().sink { [weak self] _ in
      Task {
        await self?.refresh()
      }
    }.store(in: &bag)
  }
}
