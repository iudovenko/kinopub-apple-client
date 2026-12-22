import XCTest
import Combine
@_spi(Fixtures) @testable import KinoPubKit

/// `-fixtureDownloadProgress`: a download nobody runs moves through the same published values as a real one.
final class FixtureDownloadTests: XCTestCase {
  func testAdvancesPublishesAndWraps() {
    let download = Download<String>.fixture(id: "fixture", metadata: "m", totalBytes: 1_000)
    XCTAssertEqual(download.state, .inProgress)
    var changes = 0
    let bag = download.objectWillChange.sink { changes += 1 }
    download.advanceFixture(by: 0.5)
    XCTAssertEqual(download.progress, 0.5, accuracy: 0.001)
    XCTAssertEqual(download.writtenBytes, 500)
    XCTAssertGreaterThan(changes, 0)
    download.advanceFixture(by: 0.6)
    XCTAssertEqual(download.progress, 0, "wraps instead of finishing")
    download.pause()  // no manager: nothing happens
    XCTAssertEqual(download.state, .inProgress)
    bag.cancel()
  }
}
