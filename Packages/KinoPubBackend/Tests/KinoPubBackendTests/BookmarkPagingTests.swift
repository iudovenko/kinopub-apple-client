import XCTest
@testable import KinoPubBackend

final class BookmarkPagingTests: XCTestCase {

  func testHasMoreFollowsPaginationAndNewItems() {
    XCTAssertTrue(BookmarkPaging.hasMore(Pagination(total: 3, current: 1, perpage: 20), page: 1, receivedNew: true))
    XCTAssertFalse(BookmarkPaging.hasMore(Pagination(total: 3, current: 3, perpage: 20), page: 3, receivedNew: true))
    XCTAssertFalse(BookmarkPaging.hasMore(Pagination(total: 3, current: 1, perpage: 20), page: 1, receivedNew: false))
    XCTAssertFalse(BookmarkPaging.hasMore(nil, page: 1, receivedNew: true))
    XCTAssertFalse(BookmarkPaging.hasMore(Pagination(total: 99, current: 25, perpage: 20), page: 25, receivedNew: true))
  }

  func testRequestSendsPageFromTheSecondOn() {
    let builder = RequestBuilder(baseURL: URL(string: "https://api.example.com")!)
    XCTAssertEqual(builder.build(with: BookmarkItemsRequest(id: "7"))?.url?.absoluteString, "https://api.example.com/v1/bookmarks/7")
    XCTAssertEqual(builder.build(with: BookmarkItemsRequest(id: "7", page: 1))?.url?.absoluteString, "https://api.example.com/v1/bookmarks/7")
    XCTAssertEqual(builder.build(with: BookmarkItemsRequest(id: "7", page: 2))?.url?.absoluteString, "https://api.example.com/v1/bookmarks/7?page=2")
  }

  func testFolderLoadsEveryPage() async throws {
    final class Session: URLSessionProtocol, @unchecked Sendable {
      var pages: [String] = []
      func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let page = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
          .queryItems?.first { $0.name == "page" }?.value ?? "1"
        pages.append(page)
        let ids = page == "1" ? [1, 2] : page == "2" ? [3, 4] : [5]
        let items = ids.map { String(data: try! JSONEncoder().encode(MediaItem.mock(id: $0)), encoding: .utf8)! }
          .joined(separator: ",")
        let body = #"{"status":200,"items":[\#(items)],"pagination":{"total":3,"current":\#(page),"perpage":2}}"#
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
      }
    }
    let session = Session()
    let service = VideoContentServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session))
    let folder = try await service.fetchBookmarkItems(id: "7")
    XCTAssertEqual(folder.items.map(\.id), [1, 2, 3, 4, 5])
    XCTAssertEqual(session.pages, ["1", "2", "3"])
  }
}
