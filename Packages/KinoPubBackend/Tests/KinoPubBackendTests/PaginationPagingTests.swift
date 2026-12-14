import XCTest
@testable import KinoPubBackend

final class PaginationPagingTests: XCTestCase {

  func testHasNextPage_BeforeLastPage() {
    XCTAssertTrue(Pagination(total: 3, current: 1, perpage: 20).hasNextPage)
    XCTAssertTrue(Pagination(total: 3, current: 2, perpage: 20).hasNextPage)
  }

  func testHasNextPage_OnLastPage_IsFalse() {
    XCTAssertFalse(Pagination(total: 3, current: 3, perpage: 20).hasNextPage)
  }

  func testHasNextPage_SinglePageOrEmpty_IsFalse() {
    XCTAssertFalse(Pagination(total: 1, current: 1, perpage: 20).hasNextPage)
    XCTAssertFalse(Pagination(total: 0, current: 1, perpage: 20).hasNextPage)
  }

  func testAppendingUnique_SkipsKnownIds() {
    let merged = [1, 2, 3].appendingUnique([3, 4, 2, 5], by: { $0 })
    XCTAssertEqual(merged, [1, 2, 3, 4, 5])
  }

  func testAppendingUnique_DeduplicatesWithinPage() {
    XCTAssertEqual([Int]().appendingUnique([7, 7, 8], by: { $0 }), [7, 8])
  }

  func testAppendingUnique_UsesKeyNotWholeValue() {
    struct Row: Equatable { let id: Int; let title: String }
    let merged = [Row(id: 1, title: "old")].appendingUnique([Row(id: 1, title: "new"), Row(id: 2, title: "b")], by: \.id)
    XCTAssertEqual(merged, [Row(id: 1, title: "old"), Row(id: 2, title: "b")])
  }
}
