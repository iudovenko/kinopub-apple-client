//
//  BannerPicksTests.swift
//  KinoPubUITests
//

import XCTest
@testable import KinoPubUI

final class BannerPicksTests: XCTestCase {
  private struct Title { let id: Int; let wide: Bool; let year: Int }

  private func titles(_ count: Int, wide: (Int) -> Bool = { _ in true }, year: (Int) -> Int = { _ in 2026 }) -> [Title] {
    (0..<count).map { Title(id: $0, wide: wide($0), year: year($0)) }
  }

  private func pick(_ items: [Title]) -> [Title] {
    BannerPicks.pick(items, hasWideArt: \.wide, isRecent: { $0.year >= 2025 })
  }

  func testLongListGivesEightBannersAndTheShelfTheRest() {
    let items = titles(20)
    let banners = pick(items)
    XCTAssertEqual(banners.map(\.id), Array(0..<8))
    let rest = BannerPicks.rest(items, without: banners, id: \.id)
    XCTAssertEqual(rest.map(\.id), Array(8..<20))
    XCTAssertTrue(Set(rest.map(\.id)).isDisjoint(with: banners.map(\.id)), "A title on a banner is repeated in the shelf")
  }

  func testShortListKeepsFourInTheShelf() {
    let items = titles(5)
    let banners = pick(items)
    XCTAssertEqual(banners.count, 1)
    XCTAssertEqual(BannerPicks.rest(items, without: banners, id: \.id).count, 4)
    XCTAssertEqual(pick(titles(10)).count, 6)
  }

  func testVeryShortListStillGetsOneBanner() {
    XCTAssertEqual(pick(titles(2)).count, 1)
    XCTAssertTrue(pick([]).isEmpty)
  }

  func testRecentFirstAndOnlyWideArt() {
    let items = titles(20, wide: { $0 != 1 }, year: { $0 < 3 ? 2019 : 2026 })
    let banners = pick(items)
    XCTAssertFalse(banners.contains { $0.id == 1 }, "A title without wide art got a banner")
    XCTAssertEqual(banners.first?.id, 3, "The recent titles go first")
    XCTAssertEqual(banners.count, 8)
  }
}
