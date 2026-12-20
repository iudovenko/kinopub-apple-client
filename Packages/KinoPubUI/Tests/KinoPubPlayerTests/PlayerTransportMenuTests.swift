import XCTest
@testable import KinoPubPlayer

final class PlayerTransportMenuTests: XCTestCase {
  private func group(_ kind: PlayerMenuGroup.Kind, _ input: PlayerMenuInput) -> PlayerMenuGroup? {
    PlayerTransportMenu.groups(for: input).first { $0.kind == kind }
  }

  func testQualityHiddenWithoutQualitiesAndChecksTheSelected() {
    XCTAssertNil(group(.quality, PlayerMenuInput()))
    let auto = group(.quality, PlayerMenuInput(qualities: ["1080p", "720p"]))!
    XCTAssertEqual(auto.items.map(\.title), [.qualityAuto, .qualityLabel("1080p"), .qualityLabel("720p")])
    XCTAssertEqual(auto.items.filter(\.isChecked).map(\.title), [.qualityAuto])
    let picked = group(.quality, PlayerMenuInput(qualities: ["1080p", "720p"], selectedQuality: "720p"))!
    XCTAssertEqual(picked.items.filter(\.isChecked).map(\.action), [.quality("720p")])
  }

  func testSpeedOnlyWhenAskedFor() {
    XCTAssertNil(group(.speed, PlayerMenuInput(speeds: [1, 1.5])))
    let speed = group(.speed, PlayerMenuInput(speeds: [1, 1.5], speed: 1.5, includesSpeed: true))!
    XCTAssertEqual(speed.items.filter(\.isChecked).map(\.action), [.speed(1.5)])
  }

  func testSleepTimer() {
    let off = group(.sleepTimer, PlayerMenuInput(isEpisode: true))!
    XCTAssertFalse(off.isActive)
    XCTAssertEqual(off.items.map(\.title), PlayerTransportMenu.sleepMinutes.map { .sleepMinutes($0) } + [.sleepEndEpisode])
    let on = group(.sleepTimer, PlayerMenuInput(sleepTimer: .minutes(20)))!
    XCTAssertTrue(on.isActive)
    XCTAssertEqual(on.items.last?.title, .sleepOff)
    XCTAssertTrue(on.items.last!.isDestructive)
    XCTAssertTrue(on.items.contains { $0.title == .sleepEndMovie })
    XCTAssertEqual(on.items.filter(\.isChecked).map(\.action), [.sleepTimer(.minutes(20))])
  }

  func testEpisodesOnlyForSeries() {
    XCTAssertNil(group(.episodes, PlayerMenuInput()))
    let noNext = group(.episodes, PlayerMenuInput(isEpisode: true, hasEpisodes: true, autoplayNext: false))!
    XCTAssertEqual(noNext.items.map(\.title), [.allEpisodes, .autoplay])
    XCTAssertEqual(noNext.items.last?.action, .autoplay(true))
    XCTAssertFalse(noNext.items.last!.isChecked)
    let next = group(.episodes, PlayerMenuInput(isEpisode: true, hasEpisodes: true, hasNextEpisode: true))!
    XCTAssertEqual(next.items.map(\.title), [.allEpisodes, .nextEpisode, .autoplay])
  }

  func testEqualInputsGiveEqualMenus() {
    let input = PlayerMenuInput(qualities: ["1080p"], sleepTimer: .endOfItem, isEpisode: true, hasEpisodes: true)
    XCTAssertEqual(PlayerTransportMenu.groups(for: input), PlayerTransportMenu.groups(for: input))
  }

  func testPromptPrecedence() {
    XCTAssertNil(PlayerPrompts.current(PlayerPromptInput()))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600)), .startOver)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600, hasNextOffer: true)), .nextEpisode)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(hasNextOffer: true, playbackEnded: true, hasNextEpisode: true)),
                   .endCard(canPlayNext: true))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(playbackEnded: true, isPictureInPictureActive: true)), nil)
  }

  func testResumeOfferPromptRanksBelowTheCardsAndAboveStartOver() {
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumeOffer: 1700)), .resumeOffer(1700))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(resumedFrom: 600, resumeOffer: 1700)), .resumeOffer(1700))
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(hasNextOffer: true, resumeOffer: 1700)), .nextEpisode)
    XCTAssertEqual(PlayerPrompts.current(PlayerPromptInput(playbackEnded: true, resumeOffer: 1700)),
                   .endCard(canPlayNext: false))
    XCTAssertNil(PlayerPrompts.current(PlayerPromptInput(isPictureInPictureActive: true, resumeOffer: 1700)))
  }
}
