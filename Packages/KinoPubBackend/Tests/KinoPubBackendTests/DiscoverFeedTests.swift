import XCTest
@testable import KinoPubBackend

final class DiscoverFeedTests: XCTestCase {
  private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
  private func date(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

  func testTopYearUsesPreviousYearInJanuaryAndFebruary() {
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2027, 1, 20), calendar: cal), 2026)
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2027, 3, 1), calendar: cal), 2027)
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2026, 12, 14), calendar: cal), 2026)
  }
}
