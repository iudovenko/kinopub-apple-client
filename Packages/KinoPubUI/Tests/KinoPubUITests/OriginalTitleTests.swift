import XCTest
import KinoPubBackend
@testable import KinoPubUI

/// The poster's second line on catalog cards: the original title when there is one apart from the Russian.
final class OriginalTitleTests: XCTestCase {
  private func item(_ title: String) -> MediaItem {
    MediaItem.fixture(id: 1, title: title, year: 2020, type: "movie", poster: "", imdb: nil, views: 0)
  }

  func testShowsTheOriginalAfterTheSlash() {
    XCTAssertEqual(ContentItemView.originalTitle(of: item("Одиссея / The Odyssey")), "The Odyssey")
  }

  func testNothingWithoutAnOriginal() {
    XCTAssertNil(ContentItemView.originalTitle(of: item("Надежда")))
  }

  func testNothingWhenBothHalvesMatch() {
    XCTAssertNil(ContentItemView.originalTitle(of: item("Avatar / avatar")))
  }
}
