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
  public var order: Order = .server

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
    await fetchFolderItems()
  }

  func fetchFolderItems() async {
    guard let folderId = selectedFolderId else { return }
    do {
      var loaded: [MediaItem]
      #if DEBUG
      if let fixture = DesignFixtures.bookmarkItems(folderId: folderId) { loaded = fixture } else {
        loaded = try await contentService.fetchBookmarkItems(id: "\(folderId)").items
      }
      #else
      loaded = try await contentService.fetchBookmarkItems(id: "\(folderId)").items
      #endif
      guard folderId == selectedFolderId else { return }
      folderItems = loaded
      folderFailed = false
      folderLoaded = true
    } catch {
      guard folderId == selectedFolderId else { return }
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

  /// After the folder picker of a poster changed something: counts and the shown folder.
  func refreshAfterBookmarkChange() async {
    if let folders = try? await contentService.fetchBookmarks().items { items = folders }
    await fetchFolderItems()
    TopShelfPublisher.refreshBookmarks(content: contentService, force: true)
  }

  @Sendable @MainActor
  func refresh() async {
    items = Bookmark.skeletonMock()
    loadFailed = false
    folderLoaded = false
    Logger.app.debug("refetch bookmarks")
    await fetchItems()
  }

  private func subscribeForAuth() {
    authState.userStatePublisher.filter({ $0 == .authorized }).first().sink { [weak self] _ in
      Task {
        await self?.refresh()
      }
    }.store(in: &bag)
  }
}
