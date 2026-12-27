import XCTest
@testable import KinoPubKit

final class EpisodeScheduleTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private func day(_ offset: Double) -> Date { now.addingTimeInterval(offset * 24 * 3600) }

  private func schedule(ended: Bool = false) -> EpisodeSchedule {
    EpisodeSchedule(airings: [.init(season: 2, number: 3, date: day(7)), .init(season: 2, number: 1, date: day(-7)),
                              .init(season: 2, number: 2, date: day(-2)), .init(season: 1, number: 9, date: day(-400))],
                    hasEnded: ended)
  }

  func testNext() {
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 2, now: now), .airs(.init(season: 2, number: 3, date: day(7))))
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 1, now: now), .awaited(.init(season: 2, number: 2, date: day(-2))))
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 3, now: now), .unknown)
    XCTAssertEqual(schedule(ended: true).next(afterSeason: 2, number: 3, now: now), .ended)
  }

  func testLongAiredEpisodesAreNotPromised() {
    XCTAssertEqual(schedule().upcoming(afterSeason: 1, number: 1, now: now).map(\.number), [1, 2, 3])
  }

  func testParse() throws {
    let json = """
    {"id":1,"status":"Running","_embedded":{"episodes":[
      {"season":1,"number":1,"airstamp":"2026-08-12T12:00:00+00:00"},
      {"season":1,"number":null,"airstamp":"2026-08-13T12:00:00+00:00"},
      {"season":1,"number":2,"airstamp":null}]}}
    """
    let parsed = try XCTUnwrap(EpisodeScheduleLoader.parse(Data(json.utf8)))
    XCTAssertFalse(parsed.hasEnded)
    XCTAssertEqual(parsed.airings.map(\.number), [1])
    XCTAssertNotNil(parsed.date(season: 1, number: 1))
    XCTAssertNil(EpisodeScheduleLoader.parse(Data("[]".utf8)))
  }
}
