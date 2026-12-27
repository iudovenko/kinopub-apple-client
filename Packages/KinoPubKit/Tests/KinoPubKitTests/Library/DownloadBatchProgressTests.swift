import XCTest
@testable import KinoPubKit

final class DownloadBatchProgressTests: XCTestCase {

  func testFinishedDownloadStillCounts() {
    var batch = DownloadBatchProgress()
    batch.update(all: ["a": 0.995, "b": 0.5], running: ["a", "b"])
    batch.update(all: ["b": 0.5], running: ["b"])
    XCTAssertEqual(batch.fraction, 0.75, accuracy: 0.001)
  }

  func testCancelledDownloadLeaves() {
    var batch = DownloadBatchProgress()
    batch.update(all: ["a": 0.2, "b": 0.6], running: ["a", "b"])
    batch.update(all: ["b": 0.6], running: ["b"])
    XCTAssertEqual(batch.fraction, 0.6, accuracy: 0.001)
  }

  func testPausedFromTheStartIsNotCounted() {
    var batch = DownloadBatchProgress()
    XCTAssertEqual(batch.fraction, 0)
    batch.update(all: ["a": 0.4, "paused": 0.1], running: ["a"])
    XCTAssertEqual(batch.fraction, 0.4, accuracy: 0.001)
  }
}
