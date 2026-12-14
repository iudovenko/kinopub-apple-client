import XCTest
@testable import KinoPubBackend

final class EmptyResultPolicyTests: XCTestCase {
  private func query(genres: [Int] = [], year: String? = nil) -> DiscoverQuery {
    DiscoverQuery(type: .serial, genreIds: genres, countryIds: [], year: year, sort: nil, descending: true)
  }

  func testTypeAndSortOnlyEmptyFirstPageIsSuspicious() {
    XCTAssertTrue(EmptyResultPolicy.isSuspicious(itemsEmpty: true, page: nil, query: query(), searchText: ""))
  }

  func testGenreOrYearMakeEmptyPlausible() {
    XCTAssertFalse(EmptyResultPolicy.isSuspicious(itemsEmpty: true, page: nil, query: query(genres: [1]), searchText: nil))
    XCTAssertFalse(EmptyResultPolicy.isSuspicious(itemsEmpty: true, page: nil, query: query(year: "2010-2019"), searchText: nil))
  }

  func testLaterPagesTextSearchAndNonEmptyAreNotSuspicious() {
    XCTAssertFalse(EmptyResultPolicy.isSuspicious(itemsEmpty: true, page: 2, query: query(), searchText: nil))
    XCTAssertFalse(EmptyResultPolicy.isSuspicious(itemsEmpty: true, page: nil, query: query(), searchText: "матрица"))
    XCTAssertFalse(EmptyResultPolicy.isSuspicious(itemsEmpty: false, page: nil, query: query(), searchText: nil))
  }

  func testCollections() {
    XCTAssertTrue(EmptyResultPolicy.isSuspiciousCollections(itemsEmpty: true, page: nil, title: nil))
    XCTAssertFalse(EmptyResultPolicy.isSuspiciousCollections(itemsEmpty: true, page: nil, title: "новогод"))
    XCTAssertFalse(EmptyResultPolicy.isSuspiciousCollections(itemsEmpty: true, page: 2, title: nil))
  }
}
