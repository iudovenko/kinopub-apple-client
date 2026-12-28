//
//  UpNextProposalTests.swift
//  KinoPubPlayerTests
//

import XCTest
@testable import KinoPubPlayer

final class UpNextProposalTests: XCTestCase {
  private func input(isEpisode: Bool = true, hasNext: Bool = true, duration: TimeInterval? = 2_880,
                     pip: Bool = false, sleep: Bool = false) -> UpNextProposalInput {
    UpNextProposalInput(isEpisode: isEpisode, hasNextEpisode: hasNext, duration: duration, leadTime: 25,
                        isPictureInPictureActive: pip, sleepTimerBlocksAutoplay: sleep)
  }

  /// An episode with a next one: the card comes with the countdown, `leadTime` before the end.
  func testEpisodeWithNextGetsTheCardAtTheCountdown() {
    XCTAssertEqual(UpNextProposalPolicy.plan(input()), UpNextProposalPlan(transitionTime: 2_855))
  }

  func testNoCardWithoutANextEpisodeOrForAMovie() {
    XCTAssertNil(UpNextProposalPolicy.plan(input(hasNext: false)))
    XCTAssertNil(UpNextProposalPolicy.plan(input(isEpisode: false)))
  }

  /// No duration yet, a clip shorter than three lead times, a broken duration: nothing (as the countdown).
  func testNoCardWithoutAUsableDuration() {
    XCTAssertNil(UpNextProposalPolicy.plan(input(duration: nil)))
    XCTAssertNil(UpNextProposalPolicy.plan(input(duration: 60)))
    XCTAssertNil(UpNextProposalPolicy.plan(input(duration: .infinity)))
    XCTAssertEqual(UpNextProposalPolicy.plan(input(duration: 75))?.transitionTime, 50)
  }

  func testNoCardInPictureInPictureOrWhenTheSleepTimerStopsAtTheEnd() {
    XCTAssertNil(UpNextProposalPolicy.plan(input(pip: true)))
    XCTAssertNil(UpNextProposalPolicy.plan(input(sleep: true)))
  }

  func testTitleTexts() {
    XCTAssertEqual(UpNextProposalPolicy.title(episodeLabel: "С2 · Э5", name: "Шторм", fallback: "Серия 5"), "С2 · Э5 · Шторм")
    XCTAssertEqual(UpNextProposalPolicy.title(episodeLabel: "С2 · Э5", name: "  ", fallback: "Серия 5"), "С2 · Э5")
    XCTAssertEqual(UpNextProposalPolicy.title(episodeLabel: nil, name: "Шторм", fallback: "Серия 5"), "Шторм")
    XCTAssertEqual(UpNextProposalPolicy.title(episodeLabel: nil, name: "", fallback: "Серия 5"), "Серия 5")
  }
}
