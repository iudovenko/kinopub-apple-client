import XCTest
@testable import KinoPubUI

/// The pages of a TV's Home hero (docs/specs/tvos-1.3.md §3).
final class HeroPagesTests: XCTestCase {
  private func resumes(_ pages: [HeroPages.Page<Int, String>]) -> [Int] {
    pages.compactMap { if case .resume(let id) = $0 { id } else { nil } }
  }

  private func hots(_ pages: [HeroPages.Page<Int, String>]) -> [String] {
    pages.compactMap { if case .hot(let title) = $0 { title } else { nil } }
  }

  func testAtMostEightTitlesBeingWatched() {
    let pages = HeroPages.make(resume: Array(1...12), hot: ["a"], hasWideArt: { _ in true }, resumePending: false)
    XCTAssertEqual(resumes(pages), Array(1...8))
    XCTAssertTrue(hots(pages).isEmpty)
  }

  func testWatchingNowOnlyAfterTheFirstLoad() {
    let hot = ["a", "b"]
    XCTAssertTrue(HeroPages.make(resume: [Int](), hot: hot, hasWideArt: { _ in true }, resumePending: true).isEmpty)
    XCTAssertEqual(hots(HeroPages.make(resume: [Int](), hot: hot, hasWideArt: { _ in true }, resumePending: false)), hot)
  }

  func testWatchingNowKeepsTitlesWithWideArt() {
    let hot = (1...12).map { "t\($0)" }
    let pages = HeroPages.make(resume: [Int](), hot: hot, hasWideArt: { $0 != "t1" }, resumePending: false)
    XCTAssertEqual(hots(pages), Array(hot.dropFirst().prefix(8)))
  }

  func testWithoutWideArtOnePage() {
    let pages = HeroPages.make(resume: [Int](), hot: ["a", "b", "c"], hasWideArt: { _ in false }, resumePending: false)
    XCTAssertEqual(hots(pages), ["a"])
  }

  func testNothingAtAll() {
    XCTAssertTrue(HeroPages.make(resume: [Int](), hot: [String](), hasWideArt: { _ in true }, resumePending: false).isEmpty)
  }
}
