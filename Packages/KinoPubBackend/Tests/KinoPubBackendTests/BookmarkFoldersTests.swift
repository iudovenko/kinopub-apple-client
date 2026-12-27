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
    XCTAssertEqual(request?.httpBody.map { String(decoding: $0, as: UTF8.self) }, "folder=7&item=42")
    XCTAssertEqual(request?.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded; charset=utf-8")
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

  // MARK: - setBookmark

  /// Keeps one folder's state like the server: toggles, and answers `toggle-item` with a bare status.
  private final class FolderServer: URLSessionProtocol, @unchecked Sendable {
    var isMember: Bool
    private(set) var toggles = 0
    init(isMember: Bool) { self.isMember = isMember }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
      var body = #"{"status": 200}"#
      if request.url?.path.hasSuffix("toggle-item") == true {
        // Like the real one: parameters outside the body are not seen, so nothing is found.
        guard request.httpBody.map({ String(decoding: $0, as: UTF8.self) }) == "folder=7&item=1" else {
          return (Data(#"{"status": 404, "name": "Not Found", "message": "Not found"}"#.utf8),
                  HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }
        isMember.toggle()
        toggles += 1
      } else if isMember {
        body = #"{"status": 200, "folders": [{"id": 7, "title": "Смотреть позже"}]}"#
      } else {
        body = #"{"status": 200, "folders": []}"#
      }
      return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
  }

  private func service(_ server: FolderServer) -> VideoContentServiceImpl {
    VideoContentServiceImpl(apiClient: APIClient(baseUrl: "https://api.example.com", session: server))
  }

  func testSetBookmark_AddsAndConfirms() async throws {
    let server = FolderServer(isMember: false)
    let result = try await service(server).setBookmark(item: 1, folder: 7, isMember: true)
    XCTAssertTrue(result)
    XCTAssertTrue(server.isMember)
  }

  func testSetBookmark_AlreadyAddedStaysAdded() async throws {
    let server = FolderServer(isMember: true)
    let result = try await service(server).setBookmark(item: 1, folder: 7, isMember: true)
    XCTAssertTrue(result)
    XCTAssertTrue(server.isMember)
    XCTAssertEqual(server.toggles, 0)
  }

  func testSetBookmark_Removes() async throws {
    let server = FolderServer(isMember: true)
    let result = try await service(server).setBookmark(item: 1, folder: 7, isMember: false)
    XCTAssertFalse(result)
    XCTAssertFalse(server.isMember)
  }

  func testSetBookmark_MissingFolderThrows404() async throws {
    do {
      _ = try await service(FolderServer(isMember: false)).setBookmark(item: 1, folder: 8, isMember: true)
      XCTFail("A 404 must not pass for a change")
    } catch {
      XCTAssertEqual((error as? APIClientError)?.httpStatus, 404)
    }
  }

  func testCreateFolder_DecodesTheNewFolder() throws {
    let response = try decode(CreateBookmarkFolderResponse.self, #"{"status": 200, "folder": {"id": 134, "title": "Later"}}"#)
    XCTAssertEqual(response.folder, BookmarkFolderRef(id: 134, title: "Later"))
    let request = builder.build(with: CreateBookmarkFolderRequest(title: "Кино & co"))
    XCTAssertEqual(request?.url?.absoluteString, "https://api.example.com/v1/bookmarks/create")
    XCTAssertEqual(request?.httpBody.map { String(decoding: $0, as: UTF8.self) },
                   "title=%D0%9A%D0%B8%D0%BD%D0%BE%20%26%20co")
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
