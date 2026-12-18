import XCTest
@testable import KinoPubBackend

final class UnauthorizedStreakTests: XCTestCase {
  private final class Counter: @unchecked Sendable { var value = 0 }

  func testFiresOnceAfterThreeRejectionsInARow() async {
    let streak = UnauthorizedStreak()
    let fired = Counter()
    await streak.setHandler { fired.value += 1 }
    for _ in 0..<5 { await streak.record(status: 401) }
    XCTAssertEqual(fired.value, 1)
  }

  func testASuccessInBetweenStartsOver() async {
    let streak = UnauthorizedStreak()
    let fired = Counter()
    await streak.setHandler { fired.value += 1 }
    for status in [401, 401, 200, 401, 401, 500, 401] { await streak.record(status: status) }
    XCTAssertEqual(fired.value, 1, "500 neither counts nor re-arms")
    await streak.reset()
    for _ in 0..<3 { await streak.record(status: 401) }
    XCTAssertEqual(fired.value, 2)
  }

  func testHTTPStatusOfRejectedCalls() {
    let plain = APIClientError.decodingError(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Error status 400.")))
    XCTAssertEqual(plain.httpStatus, 400)
    XCTAssertNil(APIClientError.serverBusy.httpStatus)
  }

  func testClientReportsRejectionsAndSkipsTokenCalls() async throws {
    let streak = UnauthorizedStreak()
    let fired = Counter()
    await streak.setHandler { fired.value += 1 }
    let client = APIClient(baseUrl: "https://example.invalid", session: Rejecting(), unauthorizedStreak: streak,
                           sleeper: { _ in })
    for _ in 0..<3 {
      _ = try? await client.performRequest(with: RefreshTokenRequest(clientID: "a", clientSecret: "b", refreshToken: "c"),
                                           decodingType: AccessToken.self)
    }
    XCTAssertEqual(fired.value, 0, "token calls do not count")
    for _ in 0..<3 { _ = try? await client.performRequest(with: UserDataRequest(), decodingType: UserDataResponse.self) }
    XCTAssertEqual(fired.value, 1)
  }

  private struct Rejecting: URLSessionProtocol {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
      (Data(#"{"error":"invalid_grant"}"#.utf8),
       HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!)
    }
  }
}
