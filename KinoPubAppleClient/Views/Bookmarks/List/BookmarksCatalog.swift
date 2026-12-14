//
//  BookmarksCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.07.2023.
//

import Foundation
import KinoPubBackend
import OSLog
import KinoPubLogging
import Combine

@MainActor
class BookmarksCatalog: ObservableObject {

  private var authState: AuthState
  private var contentService: VideoContentService
  private var errorHandler: ErrorHandler
  private var bag = Set<AnyCancellable>()

  @Published public var items: [Bookmark] = Bookmark.skeletonMock()
  @Published public var loadFailed: Bool = false
  @Published public var isLoaded: Bool = false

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
      items = try await contentService.fetchBookmarks().items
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
    }
  }

  

  @Sendable @MainActor
  func refresh() async {
    items = Bookmark.skeletonMock()
    loadFailed = false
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
