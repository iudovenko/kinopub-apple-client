import XCTest
import KinoPubLogging
@testable import KinoPubBackend

final class LogRedactionTests: XCTestCase {
  func testCurlOfTokenRequestHidesSecrets() {
    var request = URLRequest(url: URL(string: "https://api.example/oauth2/token")!)
    request.httpMethod = "POST"
    request.setValue("Bearer acc3ss", forHTTPHeaderField: "Authorization")
    request.httpBody = Data(#"{"refresh_token":"r3fr","client_secret":"s3cr","client_id":"app"}"#.utf8)
    let line = Redactor.redact(request.cURL(pretty: true))
    for secret in ["r3fr", "s3cr", "acc3ss"] { XCTAssertFalse(line.contains(secret), secret) }
    XCTAssertTrue(line.contains("app"))
  }
}
