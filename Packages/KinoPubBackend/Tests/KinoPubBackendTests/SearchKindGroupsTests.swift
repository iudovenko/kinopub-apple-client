import XCTest
@testable import KinoPubBackend

final class SearchKindGroupsTests: XCTestCase {
  private func item(_ id: Int, _ type: String) -> MediaItem {
    .fixture(id: id, title: "T\(id)", year: 2020, type: type, poster: "", imdb: nil, views: 0)
  }

  private func page(_ items: [MediaItem], total: Int?) -> ItemsPage {
    var pagination = Pagination(total: 1, current: 1, perpage: 20)
    pagination.totalItems = total
    return ItemsPage(items: items, pagination: pagination)
  }

  /// The best match's kind first, then movies, series, the rest; counts from the kinds' own answers.
  func testOrderAndCounts() {
    let all = [item(1, "serial"), item(2, "movie"), item(3, "concert"), item(4, "docuserial")]
    let groups = SearchKindGroups(all: all, movies: page([item(2, "movie"), item(5, "movie")], total: 12),
                                  series: page([item(1, "serial")], total: 3))
    XCTAssertEqual(groups.groups.map(\.kind), [.serial, .movie, .other])
    XCTAssertEqual(groups.groups.map(\.total), [3, 12, 2])
    XCTAssertEqual(groups.group(.other)?.items.map(\.id), [3, 4])
  }

  func testEmptyKindsAreLeftOut() {
    let groups = SearchKindGroups(all: [item(1, "serial")], movies: page([], total: 0), series: page([item(1, "serial")], total: nil))
    XCTAssertEqual(groups.groups.map(\.kind), [.serial])
    XCTAssertEqual(groups.group(.serial)?.total, 1, "no totalItems: the items there are")
    XCTAssertTrue(SearchKindGroups(all: [], movies: nil, series: nil).isEmpty)
  }

  /// A failed kind request falls back to what the answer about everything has of it.
  func testFailedKindFallsBackToAll() {
    let groups = SearchKindGroups(all: [item(2, "movie"), item(1, "serial")], movies: nil, series: page([item(1, "serial")], total: 7))
    XCTAssertEqual(groups.groups.map(\.kind), [.movie, .serial])
    XCTAssertEqual(groups.group(.movie)?.total, 1)
    XCTAssertEqual(groups.group(.serial)?.total, 7)
  }
}
