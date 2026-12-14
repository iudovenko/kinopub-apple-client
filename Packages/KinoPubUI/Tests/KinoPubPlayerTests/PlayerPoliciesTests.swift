import XCTest
@testable import KinoPubPlayer

final class IntroSkipTests: XCTestCase {
  let policy = IntroSkipPolicy()

  func testOfferedOnlyInsideWindowForEpisodes() {
    XCTAssertTrue(policy.isOffered(position: 10, duration: 2400, isEpisode: true, alreadySkipped: false, resumedFrom: nil))
    XCTAssertFalse(policy.isOffered(position: 2, duration: 2400, isEpisode: true, alreadySkipped: false, resumedFrom: nil))
    XCTAssertFalse(policy.isOffered(position: 200, duration: 2400, isEpisode: true, alreadySkipped: false, resumedFrom: nil))
    XCTAssertFalse(policy.isOffered(position: 10, duration: 7200, isEpisode: false, alreadySkipped: false, resumedFrom: nil))
    XCTAssertFalse(policy.isOffered(position: 10, duration: 2400, isEpisode: true, alreadySkipped: true, resumedFrom: nil))
  }

  func testNotOfferedWhenResumedPastWindowOrShortVideo() {
    XCTAssertFalse(policy.isOffered(position: 10, duration: 2400, isEpisode: true, alreadySkipped: false, resumedFrom: 900))
    XCTAssertFalse(policy.isOffered(position: 10, duration: 120, isEpisode: true, alreadySkipped: false, resumedFrom: nil))
  }

  func testTargetJumpsRemembersAndClamps() {
    XCTAssertEqual(policy.target(from: 10, duration: 2400, remembered: nil), 95)
    XCTAssertEqual(policy.target(from: 10, duration: 2400, remembered: 120), 120)
    XCTAssertEqual(policy.target(from: 10, duration: 2400, remembered: 40), 95)
    XCTAssertEqual(policy.target(from: 100, duration: 150, remembered: nil), 120)
  }

  func testMemoryRoundTrip() {
    let defaults = UserDefaults(suiteName: "IntroSkipTests-\(UUID().uuidString)")!
    let memory = IntroSkipMemory(defaults: defaults)
    XCTAssertNil(memory.rememberedTarget(forShow: 7))
    memory.remember(target: 95, forShow: 7)
    XCTAssertEqual(memory.rememberedTarget(forShow: 7), 95)
    XCTAssertNil(memory.rememberedTarget(forShow: 8))
  }
}

final class SleepTimerTests: XCTestCase {
  let t0 = Date(timeIntervalSince1970: 1_000_000)

  func testMinutesDeadlineRemainingAndFire() {
    var state = SleepTimerState()
    state.set(.minutes(15), now: t0)
    XCTAssertEqual(state.remaining(now: t0), 900)
    XCTAssertFalse(state.shouldFire(now: t0.addingTimeInterval(899)))
    XCTAssertTrue(state.shouldFire(now: t0.addingTimeInterval(900)))
    XCTAssertEqual(state.remaining(now: t0.addingTimeInterval(5000)), 0)
  }

  func testFadeOverLastTenSeconds() {
    var state = SleepTimerState()
    state.set(.minutes(1), now: t0)
    XCTAssertEqual(state.fadeVolume(now: t0), 1)
    XCTAssertEqual(state.fadeVolume(now: t0.addingTimeInterval(55)), 0.5, accuracy: 0.001)
    XCTAssertEqual(state.fadeVolume(now: t0.addingTimeInterval(61)), 0)
  }

  func testEndOfItemBlocksAutoplayWithoutDeadline() {
    var state = SleepTimerState()
    state.set(.endOfItem, now: t0)
    XCTAssertTrue(state.blocksAutoplay)
    XCTAssertNil(state.remaining(now: t0))
    XCTAssertFalse(state.shouldFire(now: t0.addingTimeInterval(9999)))
    state.clear()
    XCTAssertFalse(state.isActive)
    XCTAssertFalse(state.blocksAutoplay)
  }

  func testScaledMinutesForTests() {
    var state = SleepTimerState()
    state.secondsPerMinute = 1
    state.set(.minutes(15), now: t0)
    XCTAssertEqual(state.remaining(now: t0), 15)
  }
}

final class PlayerGestureTests: XCTestCase {
  func testZones() {
    XCTAssertEqual(PlayerGestureLayout.zone(x: 10, width: 300), .back)
    XCTAssertEqual(PlayerGestureLayout.zone(x: 150, width: 300), .center)
    XCTAssertEqual(PlayerGestureLayout.zone(x: 290, width: 300), .forward)
    XCTAssertEqual(PlayerGestureLayout.zone(x: 1, width: 0), .center)
  }

  func testAccumulatorBuildsUpAndResets() {
    var acc = SeekAccumulator()
    let t = Date(timeIntervalSince1970: 100)
    XCTAssertEqual(acc.register(.forward, now: t), 10)
    XCTAssertEqual(acc.register(.forward, now: t.addingTimeInterval(0.5)), 20)
    XCTAssertEqual(acc.register(.back, now: t.addingTimeInterval(0.8)), -10)
    XCTAssertEqual(acc.register(.back, now: t.addingTimeInterval(3)), -10)
    XCTAssertEqual(acc.register(.center, now: t.addingTimeInterval(3.1)), 0)
  }

  func testSeekClamp() {
    XCTAssertEqual(SeekClamp.target(5, delta: -10, duration: 100), 0)
    XCTAssertEqual(SeekClamp.target(95, delta: 10, duration: 100), 100)
    XCTAssertEqual(SeekClamp.target(50, delta: 10, duration: nil), 60)
  }

  func testSpeedBoostIsNotPersisted() {
    var guardState = SpeedBoostGuard()
    XCTAssertTrue(guardState.shouldPersist(rate: 1.5))
    guardState.begin(currentRate: 1.5)
    XCTAssertFalse(guardState.shouldPersist(rate: 2))
    XCTAssertEqual(guardState.end(), 1.5)
    XCTAssertTrue(guardState.shouldPersist(rate: 1.5))
  }
}
