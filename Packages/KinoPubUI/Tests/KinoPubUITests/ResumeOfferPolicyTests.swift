import XCTest
@testable import KinoPubUI

/// Starts that are not «Продолжить» play from 0:00 and offer the saved position for a few seconds.
final class ResumeOfferPolicyTests: XCTestCase {
  func testOffersAHalfWatchedEpisode() {
    XCTAssertEqual(ResumeOfferPolicy.offer(saved: 1700, duration: 3120, position: 0), 1700)
  }

  func testOffersWithAnUnknownDuration() {
    XCTAssertEqual(ResumeOfferPolicy.offer(saved: 1700, duration: nil, position: .nan), 1700)
  }

  func testNothingSavedOrTooEarly() {
    XCTAssertNil(ResumeOfferPolicy.offer(saved: nil, duration: 3120, position: 0))
    XCTAssertNil(ResumeOfferPolicy.offer(saved: 5, duration: 3120, position: 0))
  }

  /// A fully watched episode (position in the credits) offers nothing: a re-watch just starts.
  func testNoOfferNearTheEnd() {
    XCTAssertNil(ResumeOfferPolicy.offer(saved: 3100, duration: 3120, position: 0))
    XCTAssertNil(ResumeOfferPolicy.offer(saved: 2980, duration: 3120, position: 0))
  }

  func testNoOfferOnceThePlayheadIsThere() {
    XCTAssertNil(ResumeOfferPolicy.offer(saved: 1700, duration: 3120, position: 1695))
  }

  func testGoesAfterTheWindowOfPlayback() {
    XCTAssertFalse(ResumeOfferPolicy.isOver(offer: 1700, shownAt: 1, position: 8.5))
    XCTAssertTrue(ResumeOfferPolicy.isOver(offer: 1700, shownAt: 1, position: 9))
    XCTAssertFalse(ResumeOfferPolicy.isOver(offer: 1700, shownAt: 1, position: 15, window: ResumeOfferPolicy.voiceOverWindow))
    XCTAssertTrue(ResumeOfferPolicy.isOver(offer: 30, shownAt: 0, position: 21))
  }

  /// A short look from the beginning stores nothing, so the saved position survives (no «start over» flag).
  func testShortRewatchKeepsTheServerPosition() {
    XCTAssertFalse(PlayerClosePolicy.shouldSavePosition(30, startedOver: false))
  }
}
