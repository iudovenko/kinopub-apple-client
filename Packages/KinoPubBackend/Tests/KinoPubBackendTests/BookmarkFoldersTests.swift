import XCTest
@testable import KinoPubBackend

final class BookmarkFoldersTests: XCTestCase {

  private let builder = RequestBuilder(baseURL: URL(string: "https://api.example.com")!)

  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
  }

  // MARK: - Requests

  func testItemFoldersRequest_BuildsGetWithItemQuery() {
    let request = builder.build(with: ItemBookmarkFoldersRequest(itemId: 42))
    XCTAssertEqual(request?.httpMethod, "GET")
    XCTAssertEqual(request?.url?.absoluteString, "https://api.example.com/v1/bookmarks/get-item-folders?item=42")
    XCTAssertNil(request?.httpBody)
  }

  func testToggleRequest_BuildsPostWithFormBody() {
    let request = builder.build(with: ToggleBookmarkItemRequest(itemId: 42, folderId: 7))
    XCTAssertEqual(request?.httpMethod, "POST")
    XCTAssertEqual(request?.url?.absoluteString, "https://api.example.com/v1/bookmarks/toggle-item")
    XCTAssertEqual(request?.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertEqual(request?.httpBody.flatMap { String(data: $0, encoding: .utf8) }, "folder=7&item=42")
  }

  func testFormBody_EncodesReservedCharacters() {
    let body = RequestBuilder.formBody(["title": "A&B=C+D Е"]).flatMap { String(data: $0, encoding: .utf8) }
    XCTAssertEqual(body, "title=A%26B%3DC%2BD%20%D0%95")
  }

  // MARK: - get-item-folders

  func testItemFolders_DecodesMinimalRows() throws {
    let response = try decode(ItemBookmarkFoldersResponse.self, """
      {"status": 200, "folders": [{"id": 1, "title": "basket", "count": 3}, {"id": 2}]}
      """)
    XCTAssertEqual(response.folders, [BookmarkFolderRef(id: 1, title: "basket"), BookmarkFolderRef(id: 2)])
  }

  func testItemFolders_DecodesStringIdsAndSkipsBrokenRows() throws {
    let response = try decode(ItemBookmarkFoldersResponse.self, """
      {"folders": [{"id": "5", "title": "later", "count": "12"}, {"title": "no id"}, 7]}
      """)
    XCTAssertEqual(response.folders, [BookmarkFolderRef(id: 5, title: "later")])
  }

  func testItemFolders_EmptyAndAlternativeShapes() throws {
    XCTAssertEqual(try decode(ItemBookmarkFoldersResponse.self, #"{"status": 200, "folders": []}"#).folders, [])
    XCTAssertEqual(try decode(ItemBookmarkFoldersResponse.self, #"{"status": 200}"#).folders, [])
    XCTAssertEqual(try decode(ItemBookmarkFoldersResponse.self, #"{"items": [{"id": 3}]}"#).folders.map(\.id), [3])
    XCTAssertEqual(try decode(ItemBookmarkFoldersResponse.self, #"[{"id": 4}]"#).folders.map(\.id), [4])
  }

  func testItemFolders_ThroughAPIClient() async throws {
    let session = URLSessionMock()
    session.data = Data(#"{"status": 200, "folders": [{"id": 9, "title": "x", "count": 1}]}"#.utf8)
    let client = APIClient(baseUrl: "https://api.example.com", session: session)
    let response = try await client.performRequest(with: ItemBookmarkFoldersRequest(itemId: 1),
                                                   decodingType: ItemBookmarkFoldersResponse.self)
    XCTAssertEqual(response.folders.map(\.id), [9])
  }

  // MARK: - toggle-item

  func testToggle_DecodesStatusOnly() throws {
    let response = try decode(ToggleBookmarkResponse.self, #"{"status": 200}"#)
    XCTAssertEqual(response.status, 200)
    XCTAssertNil(response.isMember)
  }

  func testToggle_DecodesMembershipFlag() throws {
    XCTAssertEqual(try decode(ToggleBookmarkResponse.self, #"{"status": 200, "exists": true}"#).isMember, true)
    XCTAssertEqual(try decode(ToggleBookmarkResponse.self, #"{"status": 200, "exists": false}"#).isMember, false)
    XCTAssertEqual(try decode(ToggleBookmarkResponse.self, #"{"status": 200, "added": 1}"#).isMember, true)
  }

  func testToggle_AcceptsNull() throws {
    let response = try decode(ToggleBookmarkResponse.self, "null")
    XCTAssertEqual(response.status, 200)
    XCTAssertNil(response.isMember)
  }

  func testErrorPayloads_FailDecoding() {
    let error = #"{"status": 404, "name": "Not Found", "message": "Item not found"}"#
    XCTAssertThrowsError(try decode(ToggleBookmarkResponse.self, error))
    XCTAssertThrowsError(try decode(ItemBookmarkFoldersResponse.self, error))
  }

  // MARK: - merge

  func testMerge_FlagsMembershipAndKeepsOrder() {
    let folders = [Bookmark.mock(id: 1), Bookmark.mock(id: 2), Bookmark.mock(id: 3)]
    let merged = BookmarkFolderMembership.merge(folders: folders,
                                                containing: [BookmarkFolderRef(id: 2), BookmarkFolderRef(id: 8, title: "new"),
                                                             BookmarkFolderRef(id: 9)])
    XCTAssertEqual(merged.map(\.id), [1, 2, 3, 8])
    XCTAssertEqual(merged.map(\.isMember), [false, true, false, true])
    XCTAssertEqual(merged.last?.title, "new")
  }
}
