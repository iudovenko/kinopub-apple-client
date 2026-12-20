import XCTest
@testable import KinoPubBackend

final class TextMatchTests: XCTestCase {
  func testYoMatchesYeBothWays() {
    XCTAssertTrue(TextMatch.contains("Квентин Тарантино: фильмография режиссёра", "режиссер"))
    XCTAssertTrue(TextMatch.contains("Ёлки", "елки"))
    XCTAssertTrue(TextMatch.contains("Елки", "ёлки"))
    XCTAssertTrue(TextMatch.contains("Мир Тима Бёртона", "БЕРТОН"))
  }

  func testCaseIsIgnored() {
    XCTAssertTrue(TextMatch.contains("Чёрные-пречёрные комедии", "ЧЕРНЫЕ"))
    XCTAssertTrue(TextMatch.contains("Comedy", "comED"))
  }

  func testShortIAndIStayApart() {
    XCTAssertFalse(TextMatch.contains("Мой", "мои"))
    XCTAssertFalse(TextMatch.contains("Мои", "мой"))
  }

  func testEmptyQueryMatchesEverything() {
    XCTAssertTrue(TextMatch.contains("Драма", ""))
  }

  func testNoMatch() {
    XCTAssertFalse(TextMatch.contains("Драма", "ужасы"))
  }

  func testEquals() {
    XCTAssertTrue(TextMatch.equals("Ёлки", "елки"))
    XCTAssertFalse(TextMatch.equals("Ёлки", "елки 2"))
  }
}
