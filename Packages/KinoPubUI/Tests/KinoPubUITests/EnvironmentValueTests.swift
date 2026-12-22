import XCTest
import KinoPubBackend
@testable import KinoPubUI

/// Review step B: the environment carries Equatable values, equal for the same source, so re-rendering a root does
/// not invalidate every poster below it.
@MainActor
final class WatchStatusMarksTests: XCTestCase {
  private final class Source: WatchStatusSource {
    var statuses: [Int: WatchStatus] = [:]
    func status(for id: Int) -> WatchStatus? { statuses[id] }
  }

  func testEqualForTheSameSourceOnly() {
    let source = Source()
    XCTAssertEqual(WatchStatusMarks(source), WatchStatusMarks(source))
    XCTAssertNotEqual(WatchStatusMarks(source), WatchStatusMarks(Source()))
    XCTAssertEqual(WatchStatusMarks.none, WatchStatusMarks.none)
    XCTAssertNotEqual(WatchStatusMarks(source), WatchStatusMarks.none)
    XCTAssertNotEqual(WatchStatusMarks(source), WatchStatusMarks(source).hidingWatched())
    XCTAssertEqual(WatchStatusMarks(source).hidingWatched(), WatchStatusMarks(source).hidingWatched())
  }

  func testLooksUpTheSourceEveryTime() {
    let source = Source()
    let marks = WatchStatusMarks(source)
    XCTAssertNil(marks.status(for: 1))
    source.statuses[1] = WatchStatus(watched: true)
    XCTAssertEqual(marks.status(for: 1)?.watched, true, "a change in the source shows without a new value")
    XCTAssertNil(WatchStatusMarks.none.status(for: 1))
  }

  func testHidingWatchedKeepsTheOtherMarks() {
    let source = Source()
    source.statuses = [1: WatchStatus(watched: true),
                       2: WatchStatus(watched: true, downloaded: true),
                       3: WatchStatus(progress: 0.5, episodesWatched: 5, episodesTotal: 10)]
    let marks = WatchStatusMarks(source).hidingWatched()
    XCTAssertNil(marks.status(for: 1), "only ✓: nothing left to show")
    XCTAssertEqual(marks.status(for: 2), WatchStatus(downloaded: true))
    XCTAssertEqual(marks.status(for: 3), WatchStatus(progress: 0.5, episodesWatched: 5, episodesTotal: 10))
  }
}

@MainActor
final class PosterContextActionsTests: XCTestCase {
  private final class Spy: PosterBookmarking {
    var added: [Int] = []
    func addToBookmarks(_ item: MediaItem) { added.append(item.id) }
  }

  private func item(_ type: String) -> MediaItem {
    .fixture(id: 5, title: "Тайтл", year: 2024, type: type, poster: "", imdb: nil, views: 0)
  }

  private func ids(_ actions: PosterContextActions, _ item: MediaItem) -> [String] {
    TitleActions.make(actions.menu(for: item), navigation: .unset).map(\.id)
  }

  func testWithoutAHandlerThereIsNoBookmarksEntry() {
    XCTAssertEqual(ids(PosterContextActions(), item("serial")), ["openPage", "chooseEpisode", "share"])
    XCTAssertEqual(ids(PosterContextActions(), item("movie")), ["openPage", "share"])
  }

  func testTheHandlerGetsTheItem() {
    let spy = Spy()
    let item = item("movie")
    let actions = TitleActions.make(PosterContextActions(bookmarking: spy).menu(for: item), navigation: .unset)
    XCTAssertEqual(actions.map(\.id), ["openPage", "addToBookmarks", "share"])
    if case .button(let run) = actions[1].kind { run() }
    XCTAssertEqual(spy.added, [item.id])
  }

  func testEqualForTheSameHandlerOnly() {
    let spy = Spy()
    XCTAssertEqual(PosterContextActions(bookmarking: spy), PosterContextActions(bookmarking: spy))
    XCTAssertNotEqual(PosterContextActions(bookmarking: spy), PosterContextActions(bookmarking: Spy()))
    XCTAssertEqual(PosterContextActions(), PosterContextActions())
    XCTAssertNotEqual(PosterContextActions(bookmarking: spy), PosterContextActions())
  }
}
