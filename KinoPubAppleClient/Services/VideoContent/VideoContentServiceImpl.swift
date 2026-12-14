//
//  VideoContentServiceImpl.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 26.07.2023.
//

import Foundation
import KinoPubBackend

final class VideoContentServiceImpl: VideoContentService {

  private var apiClient: APIClient

  init(apiClient: APIClient) {
    self.apiClient = apiClient
  }

  func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem> {
    let request = ShortcutItemsRequest(shortcut: shortcut, contentType: contentType, page: page)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: PaginatedData<MediaItem>.self)
    return response
  }

  func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem> {
    let request = SearchItemsRequest(contentType: nil, page: page, query: query)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: PaginatedData<MediaItem>.self)
    return response
  }

  func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem> {
    let request = ItemDetailsRequest(id: id)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: SingleItemData<MediaItem>.self)
    return response
  }
  
  func fetchHistory() async throws -> [HistoryEntry] {
    let response = try await apiClient.performRequest(with: HistoryRequest(), decodingType: HistoryResponse.self)
    return response.history
  }

  func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry] {
    let request = HistoryRequest(page: page, perPage: perPage)
    return try await apiClient.performRequest(with: request, decodingType: HistoryResponse.self).history
  }

  func fetchBookmarks() async throws -> ArrayData<Bookmark> {
    let request = BookmarksRequest()
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: ArrayData<Bookmark>.self)
    return response
  }
  
  func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem> {
    let request = BookmarkItemsRequest(id: id)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: ArrayData<MediaItem>.self)
    return response
  }

  func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership] {
    async let folders = apiClient.performRequest(with: BookmarksRequest(), decodingType: ArrayData<Bookmark>.self)
    async let containing = apiClient.performRequest(with: ItemBookmarkFoldersRequest(itemId: itemId),
                                                    decodingType: ItemBookmarkFoldersResponse.self)
    return try await BookmarkFolderMembership.merge(folders: folders.items, containing: containing.folders)
  }

  @discardableResult
  func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool? {
    guard !ReadOnlyGuards.isEnabled else { return nil }
    let request = ToggleBookmarkItemRequest(itemId: itemId, folderId: folderId)
    return try await apiClient.performRequest(with: request, decodingType: ToggleBookmarkResponse.self).isMember
  }

  // MARK: - Search / Discover

  func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage {
    let request = SearchItemsRequest(contentType: type, page: page, query: query)
    return try await apiClient.performRequest(with: request, decodingType: ItemsPage.self)
  }

  func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage {
    let request = ShortcutItemsRequest(shortcut: shortcut, contentType: type)
    return try await apiClient.performRequest(with: request, decodingType: ItemsPage.self)
  }

  func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage {
    try await withSortFallback(sort: sort?.rawValue, descending: descending) { sortValue in
      let request = DiscoverItemsRequest(type: type, genreIds: genreIds, countryIds: countryIds, year: year,
                                         sort: sortValue, page: page)
      return try await self.apiClient.performRequest(with: request, decodingType: ItemsPage.self)
    } isEmpty: { $0.items.isEmpty && (page ?? 1) == 1 }
  }

  func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage {
    try await withSortFallback(sort: sort.rawValue, descending: descending) { sortValue in
      let request = CollectionsRequest(title: title, sort: sortValue, page: page)
      return try await self.apiClient.performRequest(with: request, decodingType: CollectionsPage.self)
    } isEmpty: { $0.items.isEmpty && (page ?? 1) == 1 }
  }

  func fetchCollection(id: Int, page: Int?) async throws -> CollectionView {
    try await apiClient.performRequest(with: CollectionViewRequest(id: id, page: page), decodingType: CollectionView.self)
  }

  func fetchSimilar(to id: Int) async throws -> [MediaItem] {
    try await apiClient.performRequest(with: SimilarItemsRequest(id: id), decodingType: ItemsPage.self).items
  }

  func fetchGenres() async throws -> [DiscoverGenre] {
    // The catalog also lists music genres (Chillout, Hip-Hop...), which have no place next to movies and series.
    try await apiClient.performRequest(with: GenresRequest(), decodingType: GenresResponse.self).items
      .filter { $0.type != "music" }
  }

  func fetchCountries() async throws -> [Country] {
    try await apiClient.performRequest(with: CountriesRequest(), decodingType: CountriesResponse.self).items
  }

  /// The descending-sort syntax is unverified (`-field` vs `field-`). Try the default style first; when the server
  /// rejects it (a backend or decoding error, not a flaky connection) or returns nothing, retry once with the other.
  private func withSortFallback<T>(sort: String?, descending: Bool,
                                   _ call: (String?) async throws -> T,
                                   isEmpty: (T) -> Bool) async throws -> T {
    guard let sort, descending else { return try await call(sort) }
    let style = SortStyle.defaultStyle
    do {
      let result = try await call(SortParameter.encode(sort, descending: true, style: style))
      if !isEmpty(result) { return result }
      if let retry = try? await call(SortParameter.encode(sort, descending: true, style: style.alternative)), !isEmpty(retry) {
        return retry
      }
      return result
    } catch {
      var rejected = false
      if case APIClientError.decodingError = error { rejected = true }
      if case APIClientError.networkError(let inner) = error, !(inner is URLError) { rejected = true }
      if rejected, let retry = try? await call(SortParameter.encode(sort, descending: true, style: style.alternative)) {
        return retry
      }
      throw error
    }
  }

}
