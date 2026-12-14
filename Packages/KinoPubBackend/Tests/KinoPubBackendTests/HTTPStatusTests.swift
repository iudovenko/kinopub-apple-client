import XCTest
@testable import KinoPubBackend

private final class StatusSession: URLSessionProtocol, @unchecked Sendable {
  private var script: [(Int, String)]
  private(set) var calls = 0
  init(_ script: [(Int, String)]) { self.script = script }
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    calls += 1
    let (status, body) = script.count > 1 ? script.removeFirst() : script[0]
    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}

/// A rejected call used to decode as an empty page (the lenient decoders accept almost any object), and screens
/// showed "nothing found" instead of an error with Retry.
final class HTTPStatusTests: XCTestCase {
  private let unauthorized = #"{"status":401,"error":"unauthorized"}"#

  private func page(_ status: Int, _ body: String) async throws -> ItemsPage {
    let client = APIClient(baseUrl: "https://example.com", session: StatusSession([(status, body)]))
    return try await client.performRequest(with: RequestData(path: "/v1/items", method: "GET"), decodingType: ItemsPage.self)
  }

  func testPersistent401ThrowsInsteadOfAnEmptyPage() async {
    do { _ = try await page(401, unauthorized); XCTFail("expected an error") } catch {}
  }

  func test500WithJsonBodyThrows() async {
    do { _ = try await page(500, #"{"message":"boom"}"#); XCTFail("expected an error") } catch {}
  }

  func test200EmptyItemsStillSucceeds() async throws {
    let result = try await page(200, #"{"status":200,"items":[],"pagination":{"total":1,"current":1,"perpage":20}}"#)
    XCTAssertTrue(result.items.isEmpty)
  }

  func testErrorStatusInsideA200BodyIsRejectedByEveryLenientPage() {
    let body = Data(unauthorized.utf8)
    XCTAssertThrowsError(try JSONDecoder().decode(ItemsPage.self, from: body))
    XCTAssertThrowsError(try JSONDecoder().decode(CollectionsPage.self, from: body))
    XCTAssertThrowsError(try JSONDecoder().decode(CollectionView.self, from: body))
    XCTAssertThrowsError(try JSONDecoder().decode(GenresResponse.self, from: body))
  }

  func testGoodBodiesStillDecode() throws {
    XCTAssertNoThrow(try JSONDecoder().decode(CollectionsPage.self, from: Data(#"{"status":200,"items":[]}"#.utf8)))
    XCTAssertNoThrow(try JSONDecoder().decode(GenresResponse.self, from: Data(#"[]"#.utf8)))
  }
}
