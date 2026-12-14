import XCTest
@testable import KinoPubBackend

final class ContinueWatchMarkPolicyTests: XCTestCase {

  private func entry(time: Double?, duration: Double?) -> HistoryEntry {
    let media = HistoryEntry.Media(id: nil, number: 1, snumber: 1, title: nil, duration: duration, thumbnail: nil)
    return HistoryEntry(time: time, counter: nil, lastSeen: nil, item: .init(id: 1, title: "T", type: "serial", year: nil, posters: nil), media: media)
  }

  func testMidEpisodeNeedsNoCheck() {
    XCTAssertFalse(ContinueWatchMarkPolicy.needsCheck(entry(time: 1190, duration: 3553)))
  }

  func testNearTheEndNeedsACheck() {
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: 3200, duration: 3553)))
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: 3553, duration: 3553)))
  }

  func testBoundaryIsNinetyPercent() {
    XCTAssertFalse(ContinueWatchMarkPolicy.needsCheck(entry(time: 899, duration: 1000)))
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: 900, duration: 1000)))
  }

  func testUnknownLengthOrPositionKeepsTheCheck() {
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: 100, duration: nil)))
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: nil, duration: 1000)))
    XCTAssertTrue(ContinueWatchMarkPolicy.needsCheck(entry(time: 100, duration: 0)))
  }
}
