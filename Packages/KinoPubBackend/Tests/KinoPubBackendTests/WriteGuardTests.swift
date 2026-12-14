import XCTest
@testable import KinoPubBackend

/// Records every request so tests can assert that nothing reached the network.
private final class RecordingSession: URLSessionProtocol, @unchecked Sendable {
  private(set) var requests: [URLRequest] = []
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    requests.append(request)
    let url = request.url ?? URL(string: "https://example.com")!
    return (Data("{\"status\":200}".utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
  }
}

final class WriteGuardTests: XCTestCase {

  func testBlockedActionsNeverTouchTheNetwork() async throws {
    let session = RecordingSession()
    let client = APIClient(baseUrl: "https://example.com", session: session)
    let actions = UserActionsServiceImpl(apiClient: client, isWriteBlocked: { true })
    let content = VideoContentServiceImpl(apiClient: client, isWriteBlocked: { true })

    try await actions.markWatch(id: 1, time: 10, video: 1, season: nil)
    try await actions.toggleWatching(id: 1, video: 1, season: nil)
    let toggled = try await content.toggleBookmark(item: 1, folder: 2)

    XCTAssertNil(toggled)
    XCTAssertTrue(session.requests.isEmpty, "Blocked writes reached the network: \(session.requests)")
  }

  func testUnblockedActionsSendRequests() async throws {
    let session = RecordingSession()
    let client = APIClient(baseUrl: "https://example.com", session: session)
    let actions = UserActionsServiceImpl(apiClient: client)

    try await actions.markWatch(id: 1, time: 10, video: 1, season: nil)

    XCTAssertEqual(session.requests.count, 1)
  }
}
