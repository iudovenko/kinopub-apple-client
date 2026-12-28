import XCTest
@testable import KinoPubUI

/// The views line of a collection (docs/specs/tvos-1.3.md §8); compact numbers in Russian use a no-break space.
final class ViewCountTextTests: XCTestCase {
  private let ru = Locale(identifier: "ru_RU")

  func testThousands() {
    XCTAssertEqual(ViewCountText.text(12_000, locale: ru), "12\u{A0}тыс.")
    XCTAssertEqual(ViewCountText.text(7_500, locale: ru), "7,5\u{A0}тыс.")
  }

  func testSmallNumberAsIs() {
    XCTAssertEqual(ViewCountText.text(999, locale: ru), "999")
  }

  func testNoViewsNoLine() {
    XCTAssertNil(ViewCountText.text(nil, locale: ru))
    XCTAssertNil(ViewCountText.text(0, locale: ru))
  }
}
