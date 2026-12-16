import XCTest
@testable import KinoPubBackend

/// The history row's item may or may not carry the scores; neither case may break decoding.
final class HistoryEntryRatingsTests: XCTestCase {
  private func decode(_ item: String) throws -> HistoryEntry {
    try JSONDecoder().decode(HistoryEntry.self, from: Data(#"{"time": 10, "item": \#(item)}"#.utf8))
  }

  func testDecodesTheScoresWhenSent() throws {
    let entry = try decode(#"{"id": 1, "title": "Пацаны", "imdb_rating": 8.7, "kinopoisk_rating": 8.0}"#)
    XCTAssertEqual(entry.item.imdbRating, 8.7)
    XCTAssertEqual(entry.item.kinopoiskRating, 8.0)
  }

  func testDecodesWithoutTheScores() throws {
    let entry = try decode(#"{"id": 1, "title": "Пацаны"}"#)
    XCTAssertNil(entry.item.imdbRating)
    XCTAssertNil(entry.item.kinopoiskRating)
  }

  /// A snapshot written by this version round-trips (the app re-encodes history rows into its shelf snapshot).
  func testRoundTripsThroughTheSnapshot() throws {
    let entry = try decode(#"{"id": 1, "imdb_rating": 8.7}"#)
    let again = try JSONDecoder().decode(HistoryEntry.self, from: JSONEncoder().encode(entry))
    XCTAssertEqual(again.item.imdbRating, 8.7)
  }
}
