import XCTest
@testable import KinoPubPlayer

final class EpisodesSheetLayoutTests: XCTestCase {
  func testTallPhoneKeepsTheUsualShare() {
    // iPhone 17 Pro upright: 874 − 62 status bar.
    XCTAssertEqual(EpisodesSheetLayout.sheetHeight(height: 812, width: 402), 812 * 0.57, accuracy: 0.5)
  }

  func testShortScreenStopsUnderTheVideo() {
    // A foldable folded: 678 − 44.
    let height = EpisodesSheetLayout.sheetHeight(height: 634, width: 466)
    XCTAssertEqual(height, 634 - 466 * 9 / 16 - 12, accuracy: 0.5)
    XCTAssertLessThanOrEqual(height + EpisodesSheetLayout.videoHeight(width: 466), 634)
  }

  func testNeverBelowTheMinimum() {
    XCTAssertEqual(EpisodesSheetLayout.sheetHeight(height: 400, width: 440), 300)
  }
}
