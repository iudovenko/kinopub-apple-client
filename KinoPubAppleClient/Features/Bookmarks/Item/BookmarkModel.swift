//
//  BookmarkModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import Observation
import KinoPubBackend
import OSLog
import KinoPubLogging

@MainActor
@Observable
class BookmarkModel {

  private var contentService: VideoContentService
  private var errorHandler: ErrorHandler

  public var bookmark: Bookmark
  public var items: [MediaItem] = MediaItem.skeletonMock()
  public var loadFailed: Bool = false
  public var isLoaded: Bool = false

  init(bookmark: Bookmark, itemsService: VideoContentService, errorHandler: ErrorHandler) {
    self.contentService = itemsService
    self.bookmark = bookmark
    self.errorHandler = errorHandler
  }

  func fetchItems() async {
    do {
      items = try await contentService.fetchBookmarkItems(id: "\(bookmark.id)").items
      loadFailed = false
      isLoaded = true
    } catch {
      Logger.app.debug("fetch bookmark items error: \(error)")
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

  @MainActor
  func refresh() {
    items = MediaItem.skeletonMock()
    loadFailed = false
    Task {
      Logger.app.debug("refetch bookmark items")
      await fetchItems()
    }
  }

}
