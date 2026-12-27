//
//  VideoContentService.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 26.07.2023.
//

import Foundation
import KinoPubBackend

public protocol VideoContentService {
  func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem>
  func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem>
  func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem>
  func fetchBookmarks() async throws -> ArrayData<Bookmark>
  func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem>
  /// One page of a folder's titles; `fetchBookmarkItems(id:)` is the first one.
  func fetchBookmarkItems(id: String, page: Int) async throws -> ItemsPage
  /// Every bookmark folder, flagged with whether the item is in it.
  func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership]
  /// Toggles the item's membership in a folder; returns the new membership when the server reports it.
  @discardableResult
  func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool?
  /// Puts the item into a folder or takes it out, whatever its state was; returns the membership the server confirms.
  func setBookmark(item itemId: Int, folder folderId: Int, isMember: Bool) async throws -> Bool
  func createBookmarkFolder(title: String) async throws -> BookmarkFolderRef
  func fetchHistory() async throws -> [HistoryEntry]
  /// One page of the history (newest first); `fetchHistory()` is the first page of 40.
  func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry]

  // MARK: Search / Discover
  func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage
  /// Fresh / popular / hot shelf; `type == nil` means all types (unverified that the API accepts a missing type).
  func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage
  func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage
  /// Server-side filter by exact person name (`/v1/items?actor=` / `director=`); verified on the live API.
  func fetchPersonItems(_ person: PersonQuery, page: Int?) async throws -> ItemsPage
  func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage
  func fetchCollection(id: Int, page: Int?) async throws -> CollectionView
  func fetchSimilar(to id: Int) async throws -> [MediaItem]
  func fetchGenres() async throws -> [DiscoverGenre]
  func fetchCountries() async throws -> [Country]
  func fetchTVChannels() async throws -> [TVChannel]
}

extension VideoContentService {
  public func fetchHistory(page: Int, perPage: Int) async throws -> [HistoryEntry] {
    page == 1 ? try await fetchHistory() : []
  }

  public func setBookmark(item itemId: Int, folder folderId: Int, isMember: Bool) async throws -> Bool {
    try await toggleBookmark(item: itemId, folder: folderId) ?? isMember
  }

  public func createBookmarkFolder(title: String) async throws -> BookmarkFolderRef { throw APIClientError.urlError }

  public func fetchBookmarkItems(id: String, page: Int) async throws -> ItemsPage {
    ItemsPage(items: page == 1 ? try await fetchBookmarkItems(id: id).items : [], pagination: nil)
  }
}


public struct VideoContentServiceMock: VideoContentService {

  public init() {}

  public func fetchHistory() async throws -> [HistoryEntry] { [] }


  public func searchItems(query: String, type: MediaType?, page: Int?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  public func fetchShelf(shortcut: MediaShortcut, type: MediaType?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  public func discoverItems(type: MediaType?, genreIds: [Int], countryIds: [Int], year: String?,
                     sort: ItemsSort?, descending: Bool, page: Int?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  public func fetchTVChannels() async throws -> [TVChannel] { [] }

  public func fetchPersonItems(_ person: PersonQuery, page: Int?) async throws -> ItemsPage {
    ItemsPage(items: [], pagination: nil)
  }

  public func fetchCollections(title: String?, sort: CollectionSort, descending: Bool, page: Int?) async throws -> CollectionsPage {
    try decodeEmpty()
  }

  public func fetchCollection(id: Int, page: Int?) async throws -> CollectionView {
    try decodeEmpty()
  }

  public func fetchSimilar(to id: Int) async throws -> [MediaItem] { [] }

  public func fetchGenres() async throws -> [DiscoverGenre] { [] }

  public func fetchCountries() async throws -> [Country] { [] }

  private func decodeEmpty<T: Decodable>() throws -> T {
    try JSONDecoder().decode(T.self, from: Data("{}".utf8))
  }

  public func fetch(shortcut: MediaShortcut, contentType: MediaType, page: Int?) async throws -> PaginatedData<MediaItem> {
    return PaginatedData.mock(data: [])
  }

  public func search(query: String?, page: Int?) async throws -> PaginatedData<MediaItem> {
    return PaginatedData.mock(data: [])
  }

  public func fetchDetails(for id: String) async throws -> SingleItemData<MediaItem> {
    return SingleItemData.mock(data: MediaItem.mock())
  }
  
  public func fetchBookmarks() async throws -> ArrayData<Bookmark> {
    return ArrayData.mock(data: [])
  }
  
  public func fetchBookmarkItems(id: String) async throws -> ArrayData<MediaItem> {
    return ArrayData.mock(data: [])
  }

  public func fetchBookmarkFolders(forItem itemId: Int) async throws -> [BookmarkFolderMembership] { [] }

  public func toggleBookmark(item itemId: Int, folder folderId: Int) async throws -> Bool? { nil }

}

public extension VideoContentService {
  /// Titles of a person: the server-side `actor` / `director` filter first; when it finds nothing (a Latin name,
  /// an older server) it falls back to a name search that keeps the titles whose cast / director lists that exact
  /// name, reading a few pages until enough match.
  func fetchFilmography(_ query: PersonQuery, minCount: Int = 12, maxPages: Int = 3) async throws -> [MediaItem] {
    if let direct = try? await fetchPersonItems(query, page: 1), !direct.items.isEmpty {
      var items = direct.items
      var page = 1
      while items.count < minCount, page < maxPages, let pagination = direct.pagination, page < pagination.total {
        page += 1
        guard let more = try? await fetchPersonItems(query, page: page), !more.items.isEmpty else { break }
        items += more.items
      }
      return PersonFilmography.filter(items, for: query).isEmpty ? items : PersonFilmography.filter(items, for: query)
    }
    var found: [MediaItem] = []
    var seen = Set<Int>()
    var page = 1
    while page <= maxPages {
      let result = try await searchItems(query: query.name, type: nil, page: page)
      found += result.items.filter { seen.insert($0.id).inserted }
      let matching = PersonFilmography.filter(found, for: query)
      let hasMore = result.pagination.map { $0.current < $0.total } ?? false
      if matching.count >= minCount || !hasMore || result.items.isEmpty { return matching }
      page += 1
    }
    return PersonFilmography.filter(found, for: query)
  }
}
