import XCTest
@testable import KinoPubBackend

private struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state = state &* 6364136223846793005 &+ 1442695040888963407
    return state
  }
}

private func makeItem(id: Int, type: String = "movie", year: Int = 2020, cast: String = "", director: String = "") -> MediaItem {
  let json: [String: Any] = [
    "id": id, "type": type, "subtype": "", "title": "T\(id)", "year": year, "cast": cast, "director": director,
    "genres": [], "countries": [], "duration": ["average": 0, "total": 0], "langs": 0, "quality": 1080, "plot": "",
    "rating": 0, "rating_votes": 0, "rating_percentage": 0, "views": 0, "comments": 0,
    "posters": ["small": "", "medium": "", "big": "", "wide": ""],
    "finished": true, "advert": false, "poor_quality": false, "created_at": 0, "updated_at": 0
  ]
  return try! JSONDecoder().decode(MediaItem.self, from: try! JSONSerialization.data(withJSONObject: json))
}

final class MainShelfFilterTests: XCTestCase {

  func testTypeToKindMapping() {
    XCTAssertEqual(MediaType.movie.kind, .movies)
    XCTAssertEqual(MediaType.documovie.kind, .movies)
    XCTAssertEqual(MediaType.threeD.kind, .movies)
    XCTAssertEqual(MediaType.concert.kind, .movies)
    XCTAssertEqual(MediaType.serial.kind, .series)
    XCTAssertEqual(MediaType.docuserial.kind, .series)
    XCTAssertEqual(MediaType.tvshow.kind, .series)
  }

  func testDedupeFilterAndUnknownTypes() {
    let shelves = [[makeItem(id: 1), makeItem(id: 2, type: "serial")],
                   [makeItem(id: 2, type: "serial"), makeItem(id: 3, type: "weird"), makeItem(id: 4, type: "docuserial")]]
    XCTAssertEqual(MainShelfFilter.items(from: shelves, kind: .all).map(\.id), [1, 2, 3, 4])
    XCTAssertEqual(MainShelfFilter.items(from: shelves, kind: .series).map(\.id), [2, 4])
    XCTAssertEqual(MainShelfFilter.items(from: shelves, kind: .movies).map(\.id), [1])
    XCTAssertEqual(MainShelfFilter.items(from: shelves, kind: .all, limit: 2).map(\.id), [1, 2])
  }

  func testNeedsTopUp() {
    let few = (1...3).map { makeItem(id: $0) }
    let enough = (1...4).map { makeItem(id: $0) }
    XCTAssertTrue(MainShelfFilter.needsTopUp(few, kind: .movies))
    XCTAssertFalse(MainShelfFilter.needsTopUp(enough, kind: .movies))
    XCTAssertFalse(MainShelfFilter.needsTopUp(few, kind: .all))
    XCTAssertEqual(MediaType.forcedType(for: .series), .serial)
    XCTAssertNil(MediaType.forcedType(for: .all))
  }
}

final class TonightPickerTests: XCTestCase {

  func testNoRepeatsUntilBagIsEmpty() {
    var picker = TonightPicker(items: (1...5).map { makeItem(id: $0) })
    var rng = SeededGenerator(state: 42)
    let first = (0..<5).compactMap { _ in picker.next(using: &rng)?.id }
    XCTAssertEqual(Set(first), [1, 2, 3, 4, 5])
    let second = (0..<5).compactMap { _ in picker.next(using: &rng)?.id }
    XCTAssertEqual(Set(second), [1, 2, 3, 4, 5])
    XCTAssertNotEqual(first.last, second.first, "A new bag must not start with the last shown title")
  }

  func testExcludesWatchedAndDuplicatesAndHandlesEmpty() {
    var picker = TonightPicker(items: [makeItem(id: 1), makeItem(id: 1), makeItem(id: 2)], excluding: [2])
    XCTAssertEqual(picker.count, 1)
    var rng = SeededGenerator(state: 1)
    XCTAssertEqual(picker.next(using: &rng)?.id, 1)
    XCTAssertEqual(picker.next(using: &rng)?.id, 1)
    var empty = TonightPicker(items: [])
    XCTAssertNil(empty.next(using: &rng))
    XCTAssertTrue(empty.isEmpty)
  }

  func testDefaultFolder() {
    func folder(_ id: Int, _ title: String) -> Bookmark {
      Bookmark(id: id, title: title, views: 0, count: "0", created: 0, updated: 0)
    }
    XCTAssertEqual(WatchLaterFolder.defaultFolder(in: [folder(1, "Любимое"), folder(2, " Смотреть ПОЗЖЕ ")])?.id, 2)
    XCTAssertEqual(WatchLaterFolder.defaultFolder(in: [folder(1, "Любимое"), folder(2, "Другое")])?.id, 1)
    XCTAssertEqual(WatchLaterFolder.defaultFolder(in: [folder(3, "Watch later")])?.id, 3)
    XCTAssertNil(WatchLaterFolder.defaultFolder(in: []))
  }
}

final class PeopleTests: XCTestCase {

  func testParserTrimsDedupesAndDropsFillers() {
    XCTAssertEqual(PeopleParser.names(from: "Крис Пратт,  Зои Салдана , крис пратт, и др."), ["Крис Пратт", "Зои Салдана"])
    XCTAssertEqual(PeopleParser.names(from: ""), [])
    XCTAssertEqual(PeopleParser.names(from: " , ,"), [])
  }

  func testFilmographyMatchesWholeNamesAndSortsByYear() {
    let items = [makeItem(id: 1, year: 2010, cast: "Ли Мин, Иван Петров"),
                 makeItem(id: 2, year: 2020, cast: "Лиам Нисон"),
                 makeItem(id: 3, year: 2022, cast: "Ли Мин"),
                 makeItem(id: 3, year: 2022, cast: "Ли Мин"),
                 makeItem(id: 4, year: 2015, director: "Ли Мин")]
    let actor = PersonFilmography.filter(items, for: PersonQuery(name: "ли мин", role: .actor))
    XCTAssertEqual(actor.map(\.id), [3, 1])
    XCTAssertEqual(PersonFilmography.filter(items, for: PersonQuery(name: "Ли", role: .actor)).count, 0)
    XCTAssertEqual(PersonFilmography.filter(items, for: PersonQuery(name: "Ли Мин", role: .director)).map(\.id), [4])
  }
}

final class NewEpisodesTests: XCTestCase {

  private func watch(_ seasons: [(Int, [Int])], progress: [EpisodeRef: TimeInterval] = [:]) -> WatchData {
    // statuses: 1 watched, 0 not; `seasons` gives (number, statuses per episode)
    let parts = seasons.map { number, statuses in
      WatchData.Season(id: number, number: number, status: 0, episodes: statuses.enumerated().map { index, status in
        WatchData.WatchDataVideoItem(id: number * 100 + index, number: index + 1, title: "",
                                     time: progress[EpisodeRef(season: number, episode: index + 1)] ?? 0, status: status)
      })
    }
    return WatchData(item: WatchData.WatchDataItem(seasons: parts, videos: nil))
  }

  func testNothingWatchedIsNil() {
    XCTAssertNil(NewEpisodesResolver.summary(showId: 1, watch: watch([(1, [0, 0, 0])])))
  }

  func testPartlyWatchedCountsTheRest() {
    let summary = NewEpisodesResolver.summary(showId: 1, watch: watch([(1, [1, 1, 1, 0, 0, 0, 0, 0, 0, 0])]))
    XCTAssertEqual(summary?.unwatched, 7)
    XCTAssertEqual(summary?.next, EpisodeRef(season: 1, episode: 4))
  }

  func testFullyWatchedIsNil() {
    XCTAssertNil(NewEpisodesResolver.summary(showId: 1, watch: watch([(1, [1, 1]), (2, [1])])))
  }

  func testNextIsInTheFollowingSeason() {
    let summary = NewEpisodesResolver.summary(showId: 1, watch: watch([(1, [1, 1]), (2, [0, 0])]))
    XCTAssertEqual(summary?.next, EpisodeRef(season: 2, episode: 1))
    XCTAssertEqual(summary?.unwatched, 2)
  }

  func testInProgressEpisodeIsTheNextOne() {
    let data = watch([(1, [1, 0, 0])], progress: [EpisodeRef(season: 1, episode: 2): 300])
    XCTAssertEqual(NewEpisodesResolver.summary(showId: 1, watch: data)?.next, EpisodeRef(season: 1, episode: 2))
  }

  func testEpisodeAfterAcrossSeasonsAndAtTheEnd() {
    let data = watch([(1, [1, 1]), (2, [0])])
    XCTAssertEqual(NewEpisodesResolver.episode(after: 1, 2, in: data), EpisodeRef(season: 2, episode: 1))
    XCTAssertNil(NewEpisodesResolver.episode(after: 2, 1, in: data))
    XCTAssertNil(NewEpisodesResolver.episode(after: 9, 9, in: data))
  }

  func testFreshness() {
    XCTAssertTrue(NewEpisodesResolver.isFresh(updatedAt: 200, lastSeen: 100))
    XCTAssertFalse(NewEpisodesResolver.isFresh(updatedAt: 100, lastSeen: 200))
    XCTAssertFalse(NewEpisodesResolver.isFresh(updatedAt: nil, lastSeen: 100))
  }
}
