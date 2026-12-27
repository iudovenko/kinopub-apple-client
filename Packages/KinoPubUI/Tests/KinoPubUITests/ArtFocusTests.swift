//
//  ArtFocusTests.swift
//

import XCTest
@testable import KinoPubUI

/// Which strip of a wide frame a tall banner shows.
final class ArtFocusTests: XCTestCase {

  func testWithoutASubjectTheMiddle() {
    XCTAssertEqual(ArtFocus(spans: []).leading(window: 0.4), 0.3, accuracy: 0.001)
  }

  func testCentredOnTheFace() {
    XCTAssertEqual(ArtFocus(spans: [0.6...0.7]).leading(window: 0.4), 0.45, accuracy: 0.001)
  }

  func testNeverLeavesThePicture() {
    XCTAssertEqual(ArtFocus(spans: [0.0...0.1]).leading(window: 0.4), 0, accuracy: 0.001)
    XCTAssertEqual(ArtFocus(spans: [0.92...1.0]).leading(window: 0.4), 0.6, accuracy: 0.001)
  }

  func testPrefersTheBigFaceToSmallOnesInTheBack() {
    XCTAssertEqual(ArtFocus(spans: [0.05...0.08, 0.1...0.13, 0.7...0.9]).leading(window: 0.4), 0.6, accuracy: 0.001)
  }

  func testTwoFacesThatFitTogether() {
    XCTAssertEqual(ArtFocus(spans: [0.3...0.4, 0.5...0.6]).leading(window: 0.4), 0.25, accuracy: 0.001)
  }

  func testAWholePictureIsNotMoved() {
    XCTAssertEqual(ArtFocus(spans: [0.8...0.9]).leading(window: 1.2), 0)
  }
}
