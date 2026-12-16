//
//  RandomEpisodePickerTests.swift
//

import Foundation
import XCTest
@testable import KinoPubKit

final class RandomEpisodePickerTests: XCTestCase {

  private func makePicker() -> RandomEpisodePicker {
    RandomEpisodePicker(defaults: UserDefaults(suiteName: "RandomEpisodePickerTests-\(UUID().uuidString)")!)
  }

  func testNoCandidatesGivesNothing() {
    XCTAssertNil(makePicker().pick(from: [Int](), showId: 1))
  }

  func testTenPicksInARowAreAllDifferent() {
    let picker = makePicker()
    let picks = (0..<10).compactMap { _ in picker.pick(from: Array(1...40), showId: 7) }
    XCTAssertEqual(picks.count, 10)
    XCTAssertEqual(Set(picks).count, 10, "Повторилась одна из последних 10 серий: \(picks)")
  }

  func testShortShowCyclesThroughEveryEpisode() {
    let picker = makePicker()
    let picks = (0..<3).compactMap { _ in picker.pick(from: [1, 2, 3], showId: 7) }
    XCTAssertEqual(Set(picks), [1, 2, 3])
    // Still picks something after every episode was shown.
    XCTAssertNotNil(picker.pick(from: [1, 2, 3], showId: 7))
  }

  func testShowsAreRememberedSeparately() {
    let picker = makePicker()
    _ = picker.pick(from: [1, 2], showId: 1)
    // Another show is not limited by the first one's picks.
    let picks = (0..<20).compactMap { _ in picker.pick(from: [1], showId: 2) }
    XCTAssertEqual(picks, Array(repeating: 1, count: 20))
  }
}
