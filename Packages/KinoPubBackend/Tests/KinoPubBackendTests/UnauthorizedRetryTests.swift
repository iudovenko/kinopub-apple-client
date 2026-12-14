import XCTest
@testable import KinoPubBackend

/// Answers with a scripted list of (status, body) pairs and counts the calls.
private final class ScriptedSession: URLSessionProtocol, @unchecked Sendable {
  private var script: [(Int, String)]
  private(set) var calls = 0
  init(_ script: [(Int, String)]) { self.script = script }
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    calls += 1
    let (status, body) = script.count > 1 ? script.removeFirst() : script[0]
    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}

final class UnauthorizedRetryTests: XCTestCase {

  private struct Answer: Decodable { let ok: Bool }
  private let unauthorized = (401, #"{"status":401,"error":"unauthorized"}"#)
  private let good = (200, #"{"ok":true}"#)

  func testSingleUnauthorizedOnAGetIsRetriedAndSucceeds() async throws {
    let session = ScriptedSession([unauthorized, good])
    let client = APIClient(baseUrl: "https://example.com", session: session)
    let answer: Answer = try await client.performRequest(with: RequestData(path: "/v1/history", method: "GET"), decodingType: Answer.self)
    XCTAssertTrue(answer.ok)
    XCTAssertEqual(session.calls, 2)
  }

  func testPersistentUnauthorizedIsRetriedOnlyOnceThenFails() async {
    let session = ScriptedSession([unauthorized])
    let client = APIClient(baseUrl: "https://example.com", session: session)
    do {
      let _: Answer = try await client.performRequest(with: RequestData(path: "/v1/history", method: "GET"), decodingType: Answer.self)
      XCTFail("expected an error")
    } catch {
      XCTAssertEqual(session.calls, 2)
    }
  }

  func testUnauthorizedOnAWriteIsNeverRetried() async {
    let session = ScriptedSession([unauthorized, good])
    let client = APIClient(baseUrl: "https://example.com", session: session)
    do {
      let _: Answer = try await client.performRequest(with: RequestData(path: "/v1/watching/marktime", method: "POST"), decodingType: Answer.self)
      XCTFail("expected an error")
    } catch {
      XCTAssertEqual(session.calls, 1)
    }
  }
}
