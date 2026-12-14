import XCTest
@testable import KinoPubBackend

final class DiscoverFeedTests: XCTestCase {
  private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
  private func date(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

  private func collection(_ id: Int, _ title: String, views: Int?, poster: String? = "p") -> MediaCollection {
    let json = #"{"id":\#(id),"title":"\#(title)","views":\#(views.map(String.init) ?? "null"),"posters":{"medium":\#(poster.map { "\"\($0)\"" } ?? "null")}}"#
    return try! JSONDecoder().decode(MediaCollection.self, from: Data(json.utf8))
  }

  func testSeasonBoundaries() {
    XCTAssertNil(SeasonalTheme.current(date(2026, 11, 30), calendar: cal))
    XCTAssertEqual(SeasonalTheme.current(date(2026, 12, 1), calendar: cal), .newYear)
    XCTAssertEqual(SeasonalTheme.current(date(2027, 1, 14), calendar: cal), .newYear)
    XCTAssertNil(SeasonalTheme.current(date(2027, 1, 15), calendar: cal))
    XCTAssertEqual(SeasonalTheme.current(date(2027, 2, 14), calendar: cal), .valentine)
    XCTAssertNil(SeasonalTheme.current(date(2027, 2, 15), calendar: cal))
    XCTAssertEqual(SeasonalTheme.current(date(2026, 10, 31), calendar: cal), .halloween)
    XCTAssertNil(SeasonalTheme.current(date(2026, 7, 4), calendar: cal))
  }

  func testNewYearPicksMatchingCollectionWithMostViews() {
    let list = [collection(1, "Киберпанк", views: 900),
                collection(3, "Любимые новогодние фильмы", views: 300),
                collection(301, "Рождественская феерия", views: 500)]
    XCTAssertEqual(SeasonalTheme.newYear.pick(from: list)?.id, 301)
  }

  func testPickIgnoresOtherCollectionsAndEmptyInput() {
    XCTAssertNil(SeasonalTheme.newYear.pick(from: [collection(1, "Киберпанк", views: 9)]))
    XCTAssertNil(SeasonalTheme.newYear.pick(from: []))
  }

  func testPickIsCaseInsensitive() {
    XCTAssertEqual(SeasonalTheme.newYear.pick(from: [collection(5, "НОВОГОДНЯЯ ночь", views: 1)])?.id, 5)
  }

  func testHeroUsesSeasonalInSeason() {
    let list = [collection(1, "Киберпанк", views: 900), collection(3, "Любимые новогодние фильмы", views: 300)]
    let hero = DiscoverFeed.hero(from: list, now: date(2026, 12, 14), calendar: cal)
    XCTAssertEqual(hero?.collection.id, 3)
    XCTAssertEqual(hero?.theme, .newYear)
  }

  func testHeroFallsBackToMostViewedWithPosterOutOfSeason() {
    let list = [collection(1, "Киберпанк", views: 900, poster: nil), collection(2, "Постапокалипсис", views: 500),
                collection(3, "Любимые новогодние фильмы", views: 300)]
    let hero = DiscoverFeed.hero(from: list, now: date(2026, 7, 4), calendar: cal)
    XCTAssertEqual(hero?.collection.id, 2)
    XCTAssertNil(hero?.theme)
    XCTAssertNil(DiscoverFeed.hero(from: [], now: date(2026, 7, 4), calendar: cal))
  }

  func testTopYearUsesPreviousYearInJanuaryAndFebruary() {
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2027, 1, 20), calendar: cal), 2026)
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2027, 3, 1), calendar: cal), 2027)
    XCTAssertEqual(DiscoverFeed.topYear(for: date(2026, 12, 14), calendar: cal), 2026)
  }
}

final class DiscoverMergeTests: XCTestCase {
  func testSeasonalCollectionsComeFirstWithoutRepeats() {
    let a = MediaCollection(id: 1, title: "A"), b = MediaCollection(id: 2, title: "B"), c = MediaCollection(id: 301, title: "Рождественская феерия")
    let merged = DiscoverFeed.merge(seasonal: [c, a], into: [a, b])
    XCTAssertEqual(merged.map(\.id), [301, 1, 2])
  }

  func testNothingFoundKeepsTheList() {
    let a = MediaCollection(id: 1, title: "A")
    XCTAssertEqual(DiscoverFeed.merge(seasonal: [], into: [a]).map(\.id), [1])
  }
}
