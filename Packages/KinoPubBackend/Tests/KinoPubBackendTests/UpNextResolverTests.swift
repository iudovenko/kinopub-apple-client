import XCTest
@testable import KinoPubBackend

final class UpNextResolverTests: XCTestCase {

  private let watched = UpNextResolver.Mark(isWatched: true, inProgress: false)
  private let started = UpNextResolver.Mark(isWatched: false, inProgress: true)
  private let fresh = UpNextResolver.Mark(isWatched: false, inProgress: false)

  func testEmpty_ReturnsNil() {
    XCTAssertNil(UpNextResolver.resolve([]))
  }

  func testNothingStarted_StartsFromFirst() {
    let result = UpNextResolver.resolve([fresh, fresh, fresh])
    XCTAssertEqual(result?.index, 0)
    XCTAssertEqual(result?.kind, .start)
  }

  func testInProgress_Resumes() {
    let result = UpNextResolver.resolve([watched, started, fresh])
    XCTAssertEqual(result?.index, 1)
    XCTAssertEqual(result?.kind, .resume)
  }

  func testWatched_PointsAtNext() {
    let result = UpNextResolver.resolve([watched, watched, fresh])
    XCTAssertEqual(result?.index, 2)
    XCTAssertEqual(result?.kind, .next)
  }

  /// Ted Lasso case: 9 of 10 watched, E4 skipped, the last one watched.
  func testLastWatchedWithGap_PointsAtGap() {
    let marks = [watched, watched, watched, fresh, watched, watched, watched, watched, watched, watched]
    let result = UpNextResolver.resolve(marks)
    XCTAssertEqual(result?.index, 3)
    XCTAssertEqual(result?.kind, .next)
  }

  func testLastWatchedWithStartedGap_ResumesGap() {
    let result = UpNextResolver.resolve([watched, started, watched])
    XCTAssertEqual(result?.index, 1)
    XCTAssertEqual(result?.kind, .resume)
  }

  /// Succession case: S3 E1–E5 never opened, S4 E8 left at 30 min, the finale watched.
  func testLastWatchedWithEarlierGapAndLaterStarted_ResumesStarted() {
    let result = UpNextResolver.resolve([fresh, fresh, watched, watched, started, watched])
    XCTAssertEqual(result?.index, 4)
    XCTAssertEqual(result?.kind, .resume)
  }

  func testAllWatched_StartsOver() {
    let result = UpNextResolver.resolve([watched, watched])
    XCTAssertEqual(result?.index, 0)
    XCTAssertEqual(result?.kind, .start)
  }
}
