//
//  VideoContentService.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 26.07.2023.
//

import Foundation
import KinoPubBackend

protocol VideoContentService {
  func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem>
  func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem>
  func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem>
  func fetchBookmarks() async throws -> ArrayData<Bookmark>
  func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem>
  /// Every bookmark folder, flagged with whether the item is in it.
  func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership]
  /// Toggles the item's membership in a folder; returns the new membership when the server reports it.
  @discardableResult
  func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool?
  func fetchHistory() async throws -> [HistoryEntry]
  /// One page of the history (newest first); `fetchHistory()` is the first page of 40.
  func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry]

  // MARK: Search / Discover
  func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage
  /// Fresh / popular / hot shelf; `type == nil` means all types (unverified that the API accepts a missing type).
  func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage
  func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage
  func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage
  func fetchCollection(id: Int, page: Int?) async throws -> CollectionView
  func fetchSimilar(to id: Int) async throws -> [MediaItem]
  func fetchGenres() async throws -> [DiscoverGenre]
  func fetchCountries() async throws -> [Country]
}

extension VideoContentService {
  func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry] {
    page == 1 ? try await fetchHistory() : []
  }
}

protocol VideoContentServiceProvider {
  var contentService: VideoContentService { get set }
}

struct VideoContentServiceMock: VideoContentService {

  func fetchHistory() async throws -> [HistoryEntry] { [] }


  func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage {
    try decodeEmpty()
  }

  func fetchCollection(id: Int, page: Int?) async throws -> CollectionView {
    try decodeEmpty()
  }

  func fetchSimilar(to id: Int) async throws -> [MediaItem] { [] }

  func fetchGenres() async throws -> [DiscoverGenre] { [] }

  func fetchCountries() async throws -> [Country] { [] }

  private func decodeEmpty<T: Decodable>() throws -> T {
    try JSONDecoder().decode(T.self, from: Data("{}".utf8))
  }

  func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem> {
    return PaginatedData.mock(data: [])
  }

  func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem> {
    return PaginatedData.mock(data: [])
  }

  func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem> {
    return SingleItemData.mock(data: MediaItem.mock())
  }
  
  func fetchBookmarks() async throws -> ArrayData<Bookmark> {
    return ArrayData.mock(data: [])
  }
  
  func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem> {
    return ArrayData.mock(data: [])
  }

  func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership] { [] }

  func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool? { nil }

}
