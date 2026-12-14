//
//  TransferEstimatesTests.swift
//

import XCTest
@testable import KinoPubKit

final class TransferRateEstimatorTests: XCTestCase {

  private let start = Date(timeIntervalSince1970: 1_000)

  func testNothingIsReportedBeforeTheMinimumSpan() {
    var estimator = TransferRateEstimator(window: 30, minimumSpan: 8)
    XCTAssertNil(estimator.bytesPerSecond)
    estimator.record(totalBytes: 0, at: start)
    estimator.record(totalBytes: 5_000, at: start.addingTimeInterval(5))
    XCTAssertNil(estimator.bytesPerSecond)
    XCTAssertNil(estimator.timeRemaining(forRemainingBytes: 1_000))
    estimator.record(totalBytes: 10_000, at: start.addingTimeInterval(10))
    XCTAssertEqual(estimator.bytesPerSecond ?? 0, 1_000, accuracy: 0.001)
    XCTAssertEqual(estimator.timeRemaining(forRemainingBytes: 60_000) ?? 0, 60, accuracy: 0.001)
  }

  func testOldSamplesLeaveTheWindow() {
    var estimator = TransferRateEstimator(window: 10, minimumSpan: 1)
    estimator.record(totalBytes: 0, at: start)
    estimator.record(totalBytes: 100_000, at: start.addingTimeInterval(5))   // fast start
    for second in stride(from: 10, through: 40, by: 5) {                    // then 1 KB/s
      estimator.record(totalBytes: 100_000 + Int64(second - 5) * 1_000, at: start.addingTimeInterval(TimeInterval(second)))
    }
    XCTAssertEqual(estimator.bytesPerSecond ?? 0, 1_000, accuracy: 0.001)
  }

  func testDroppedBytesRestartTheEstimate() {
    var estimator = TransferRateEstimator(window: 30, minimumSpan: 1)
    estimator.record(totalBytes: 0, at: start)
    estimator.record(totalBytes: 10_000, at: start.addingTimeInterval(10))
    estimator.record(totalBytes: 2_000, at: start.addingTimeInterval(11))
    XCTAssertNil(estimator.bytesPerSecond)
    estimator.record(totalBytes: 4_000, at: start.addingTimeInterval(13))
    XCTAssertEqual(estimator.bytesPerSecond ?? 0, 1_000, accuracy: 0.001)
    estimator.reset()
    XCTAssertNil(estimator.bytesPerSecond)
  }

  func testNoProgressMeansNoEstimate() {
    var estimator = TransferRateEstimator(window: 30, minimumSpan: 1)
    estimator.record(totalBytes: 500, at: start)
    estimator.record(totalBytes: 500, at: start.addingTimeInterval(20))
    XCTAssertEqual(estimator.bytesPerSecond, 0)
    XCTAssertNil(estimator.timeRemaining(forRemainingBytes: 1_000))
  }

  func testDisplayMinutesRoundUp() {
    XCTAssertEqual(TransferRateEstimator.displayMinutes(5), 1)
    XCTAssertEqual(TransferRateEstimator.displayMinutes(60), 1)
    XCTAssertEqual(TransferRateEstimator.displayMinutes(61), 2)
    XCTAssertEqual(TransferRateEstimator.displayMinutes(3_600), 60)
  }
}

final class DownloadStorageSummaryTests: XCTestCase {

  func testFractions() {
    let summary = DownloadStorageSummary(appBytes: 10, availableBytes: 40, totalBytes: 100)
    XCTAssertEqual(summary.appFraction ?? -1, 0.1, accuracy: 0.0001)
    XCTAssertEqual(summary.otherFraction ?? -1, 0.5, accuracy: 0.0001)   // 60 used, 10 of them ours
  }

  func testUnknownVolumeAndClamping() {
    XCTAssertNil(DownloadStorageSummary(appBytes: 10, availableBytes: nil, totalBytes: nil).appFraction)
    XCTAssertNil(DownloadStorageSummary(appBytes: 10, availableBytes: nil, totalBytes: 100).otherFraction)
    // Inconsistent numbers (sizes measured at different moments) never overflow the bar.
    let odd = DownloadStorageSummary(appBytes: 150, availableBytes: 0, totalBytes: 100)
    XCTAssertEqual(odd.appFraction, 1)
    XCTAssertEqual(odd.otherFraction, 0)
    let odd2 = DownloadStorageSummary(appBytes: 50, availableBytes: 90, totalBytes: 100)
    XCTAssertEqual(odd2.otherFraction, 0)
  }

  func testLowOnSpace() {
    XCTAssertTrue(DownloadStorageSummary(appBytes: 0, availableBytes: 1_000_000_000, totalBytes: 64_000_000_000).isLowOnSpace)
    XCTAssertFalse(DownloadStorageSummary(appBytes: 0, availableBytes: 20_000_000_000, totalBytes: 64_000_000_000).isLowOnSpace)
    XCTAssertFalse(DownloadStorageSummary(appBytes: 0, availableBytes: nil, totalBytes: nil).isLowOnSpace)
  }

  func testVolumeCapacityIsReadable() {
    let capacity = DownloadStorageSummary.volumeCapacity(at: FileManager.default.temporaryDirectory)
    XCTAssertNotNil(capacity.total)
  }
}
