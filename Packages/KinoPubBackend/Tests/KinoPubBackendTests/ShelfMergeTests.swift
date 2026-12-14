import XCTest
@testable import KinoPubBackend

final class ShelfMergeTests: XCTestCase {
  func testAlternatesBetweenLists() {
    XCTAssertEqual(ShelfMerge.interleave([[1, 2, 3], [10, 20, 30]], id: { $0 }, limit: 10), [1, 10, 2, 20, 3, 30])
  }

  func testUnevenListsKeepTheLongerTail() {
    XCTAssertEqual(ShelfMerge.interleave([[1], [10, 20, 30]], id: { $0 }, limit: 10), [1, 10, 20, 30])
  }

  func testLimitCutsTheResult() {
    XCTAssertEqual(ShelfMerge.interleave([[1, 2, 3], [10, 20, 30]], id: { $0 }, limit: 3), [1, 10, 2])
  }

  func testDuplicatesAreDropped() {
    XCTAssertEqual(ShelfMerge.interleave([[1, 2], [2, 3]], id: { $0 }, limit: 10), [1, 2, 3])
  }

  func testEmptyInput() {
    XCTAssertEqual(ShelfMerge.interleave([[Int]](), id: { $0 }, limit: 5), [])
    XCTAssertEqual(ShelfMerge.interleave([[], []] as [[Int]], id: { $0 }, limit: 5), [])
  }
}
