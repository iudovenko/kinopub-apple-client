//
//  VideoContentServiceImpl.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 26.07.2023.
//

import Foundation
import KinoPubBackend

public final class VideoContentServiceImpl: VideoContentService {

  private var apiClient: APIClient

  /// Debug hook: when it returns `true`, calls that change the user's account are skipped.
  private let isWriteBlocked: @Sendable () -> Bool

  public init(apiClient: APIClient, isWriteBlocked: @escaping @Sendable () -> Bool = { false }) {
    self.apiClient = apiClient
    self.isWriteBlocked = isWriteBlocked
  }

  public func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem> {
    let request = ShortcutItemsRequest(shortcut: shortcut, contentType: contentType, page: page)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: PaginatedData<MediaItem>.self)
    return response
  }

  public func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem> {
    let request = SearchItemsRequest(contentType: nil, page: page, query: query)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: PaginatedData<MediaItem>.self)
    return response
  }

  public func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem> {
    let request = ItemDetailsRequest(id: id)
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: SingleItemData<MediaItem>.self)
    return response
  }
  
  public func fetchHistory() async throws -> [HistoryEntry] {
    let response = try await apiClient.performRequest(with: HistoryRequest(), decodingType: HistoryResponse.self)
    return response.history
  }

  public func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry] {
    let request = HistoryRequest(page: page, perPage: perPage)
    return try await apiClient.performRequest(with: request, decodingType: HistoryResponse.self).history
  }

  public func fetchBookmarks() async throws -> ArrayData<Bookmark> {
    let request = BookmarksRequest()
    let response = try await apiClient.performRequest(with: request,
                                                      decodingType: ArrayData<Bookmark>.self)
    return response
  }
  
  /// Every title of the folder: the server pages it by 20, and a folder showed only its first 20 titles.
  public func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem> {
    var items: [MediaItem] = []
    var page = 1
    while true {
      let response = try await apiClient.performRequest(with: BookmarkItemsRequest(id: id, page: page),
                                                        decodingType: ItemsPage.self)
      let known = Set(items.map(\.id))
      let fresh = response.items.filter { !known.contains($0.id) }
      items += fresh
      guard BookmarkPaging.hasMore(response.pagination, page: page, receivedNew: !fresh.isEmpty) else { break }
      page += 1
    }
    return ArrayData(items: items)
  }

  public func fetchBookmarkItems(id: String, page: Int) async throws -> ItemsPage {
    try await apiClient.performRequest(with: BookmarkItemsRequest(id: id, page: page), decodingType: ItemsPage.self)
  }

  public func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership] {
    async let folders = apiClient.performRequest(with: BookmarksRequest(), decodingType: ArrayData<Bookmark>.self)
    async let containing = apiClient.performRequest(with: ItemBookmarkFoldersRequest(itemId: itemId),
                                                    decodingType: ItemBookmarkFoldersResponse.self)
    return try await BookmarkFolderMembership.merge(folders: folders.items, containing: containing.folders)
  }

  @discardableResult
  public func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool? {
    guard !isWriteBlocked() else { return nil }
    let request = ToggleBookmarkItemRequest(itemId: itemId, folderId: folderId)
    return try await apiClient.performRequest(with: request, decodingType: ToggleBookmarkResponse.self).isMember
  }

  public func setBookmark(item itemId: Int, folder folderId: Int, isMember: Bool) async throws -> Bool {
    guard !isWriteBlocked() else { return isMember }
    // The server only toggles: a title added meanwhile (the site, another device) would be taken out instead.
    guard try await isInFolder(item: itemId, folder: folderId) != isMember else { return isMember }
    // By its documentation the answer does not say whether the title was added or removed: ask.
    _ = try await toggleBookmark(item: itemId, folder: folderId)
    return (try? await isInFolder(item: itemId, folder: folderId)) ?? isMember
  }

  public func createBookmarkFolder(title: String) async throws -> BookmarkFolderRef {
    guard !isWriteBlocked() else { throw APIClientError.serverBusy }
    return try await apiClient.performRequest(with: CreateBookmarkFolderRequest(title: title),
                                              decodingType: CreateBookmarkFolderResponse.self).folder
  }

  private func isInFolder(item itemId: Int, folder folderId: Int) async throws -> Bool {
    try await apiClient.performRequest(with: ItemBookmarkFoldersRequest(itemId: itemId),
                                       decodingType: ItemBookmarkFoldersResponse.self).folders.contains { $0.id == folderId }
  }

  // MARK: - Search / Discover

  public func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage {
    let request = SearchItemsRequest(contentType: type, page: page, query: query)
    return try await apiClient.performRequest(with: request, decodingType: ItemsPage.self)
  }

  public func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage {
    let request = ShortcutItemsRequest(shortcut: shortcut, contentType: type)
    return try await apiClient.performRequest(with: request, decodingType: ItemsPage.self)
  }

  public func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage {
    try await withSortFallback(sort: sort?.rawValue, descending: descending) { sortValue in
      let request = DiscoverItemsRequest(type: type, genreIds: genreIds, countryIds: countryIds, year: year,
                                         sort: sortValue, page: page)
      return try await self.apiClient.performRequest(with: request, decodingType: ItemsPage.self)
    } isEmpty: { $0.items.isEmpty && (page ?? 1) == 1 }
  }

  public func fetchTVChannels() async throws -> [TVChannel] {
    try await apiClient.performRequest(with: TVChannelsRequest(), decodingType: TVChannelsResponse.self).channels
  }

  public func fetchPersonItems(_ person: PersonQuery, page: Int?) async throws -> ItemsPage {
    let request = DiscoverItemsRequest(sort: "year-", page: page, perPage: 40,
                                       actor: person.role == .actor ? person.name : nil,
                                       director: person.role == .director ? person.name : nil)
    return try await apiClient.performRequest(with: request, decodingType: ItemsPage.self)
  }

  public func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage {
    try await withSortFallback(sort: sort.rawValue, descending: descending) { sortValue in
      let request = CollectionsRequest(title: title, sort: sortValue, page: page)
      return try await self.apiClient.performRequest(with: request, decodingType: CollectionsPage.self)
    } isEmpty: { $0.items.isEmpty && (page ?? 1) == 1 }
  }

  public func fetchCollection(id: Int, page: Int?) async throws -> CollectionView {
    try await apiClient.performRequest(with: CollectionViewRequest(id: id, page: page), decodingType: CollectionView.self)
  }

  public func fetchSimilar(to id: Int) async throws -> [MediaItem] {
    try await apiClient.performRequest(with: SimilarItemsRequest(id: id), decodingType: ItemsPage.self).items
  }

  public func fetchGenres() async throws -> [DiscoverGenre] {
    // The catalog also lists music genres (Chillout, Hip-Hop...), which have no place next to movies and series.
    try await apiClient.performRequest(with: GenresRequest(), decodingType: GenresResponse.self).items
      .filter { $0.type != "music" }
  }

  public func fetchCountries() async throws -> [Country] {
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
