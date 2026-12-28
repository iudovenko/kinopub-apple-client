import XCTest
@testable import KinoPubUI

/// «Все ›» on a TV follows the focus (docs/specs/tvos-1.3.md §4).
final class ShelfSeeAllPolicyTests: XCTestCase {
  private let own = UUID(), other = UUID()

  func testHeroHidesEveryShelfsSeeAll() {
    XCTAssertFalse(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: true, focused: own, shelf: own))
    XCTAssertFalse(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: true, focused: nil, shelf: own))
  }

  func testOwnShelfShowsIt() {
    XCTAssertTrue(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: false, focused: own, shelf: own))
  }

  func testOtherShelfHidesIt() {
    XCTAssertFalse(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: false, focused: other, shelf: own))
  }

  func testUnknownShelfShowsIt() {
    XCTAssertTrue(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: false, focused: own, shelf: nil))
    XCTAssertTrue(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: false, focused: nil, shelf: nil))
  }

  /// Before any card had the focus, and once it went up to the page's controls, no shelf shows «Все ›».
  func testNoShelfInFocusHidesIt() {
    XCTAssertFalse(ShelfSeeAllPolicy.allowsSeeAll(isOnHero: false, focused: nil, shelf: own))
  }

  @MainActor
  func testPageFocusDelegates() {
    let focus = PageFocus()
    focus.shelf = own
    XCTAssertTrue(focus.allowsSeeAll(of: own))
    XCTAssertFalse(focus.allowsSeeAll(of: other))
    focus.isOnHero = true
    XCTAssertFalse(focus.allowsSeeAll(of: own))
  }
}
