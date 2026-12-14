import XCTest
@testable import KinoPubBackend

private struct HeaderPlugin: APIClientPlugin {
  let name: String
  func prepare(_ request: URLRequest) -> URLRequest {
    var copy = request
    copy.setValue("1", forHTTPHeaderField: name)
    return copy
  }
  func willSend(_ request: URLRequest) {}
  func didReceive(_ response: URLResponse, data: Data?) {}
}

private final class CapturingSession: URLSessionProtocol, @unchecked Sendable {
  private(set) var last: URLRequest?
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    last = request
    return (Data(#"{"ok":true}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
}

final class PluginChainTests: XCTestCase {
  private struct Answer: Decodable { let ok: Bool }

  func testEveryPluginsPreparedRequestSurvives() async throws {
    let session = CapturingSession()
    let client = APIClient(baseUrl: "https://example.com", plugins: [HeaderPlugin(name: "X-First"), HeaderPlugin(name: "X-Second")], session: session)
    let _: Answer = try await client.performRequest(with: RequestData(path: "/v1/types", method: "GET"), decodingType: Answer.self)
    XCTAssertEqual(session.last?.value(forHTTPHeaderField: "X-First"), "1")
    XCTAssertEqual(session.last?.value(forHTTPHeaderField: "X-Second"), "1")
  }
}
