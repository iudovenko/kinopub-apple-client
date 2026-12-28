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

  /// The focus left the page (up to the tab bar): once nothing else took it, no shelf has it.
  @MainActor
  func testLeavingThePageClearsTheShelf() async throws {
    let focus = PageFocus(settle: .milliseconds(20))
    let card = UUID()
    focus.enter(own, holder: card)
    focus.leave(holder: card)
    XCTAssertEqual(focus.shelf, own, "Cleared before the focus could land elsewhere")
    try await Task.sleep(for: .milliseconds(120))
    XCTAssertNil(focus.shelf)
  }

  /// Moving along a shelf or to another one keeps the new shelf, whichever card hears of the move first.
  @MainActor
  func testMovingOnKeepsTheNewShelf() async throws {
    let focus = PageFocus(settle: .milliseconds(20))
    let first = UUID(), second = UUID(), third = UUID()
    focus.enter(own, holder: first)
    focus.leave(holder: first)
    focus.enter(own, holder: second)
    try await Task.sleep(for: .milliseconds(120))
    XCTAssertEqual(focus.shelf, own)
    // The new card first, then the old one losing it.
    focus.enter(other, holder: third)
    focus.leave(holder: second)
    try await Task.sleep(for: .milliseconds(120))
    XCTAssertEqual(focus.shelf, other)
  }

  /// The page's chips take the focus: no shelf has it at once.
  @MainActor
  func testChipsClearTheShelfAtOnce() {
    let focus = PageFocus()
    focus.enter(own, holder: UUID())
    focus.leaveShelves()
    XCTAssertNil(focus.shelf)
  }
}
