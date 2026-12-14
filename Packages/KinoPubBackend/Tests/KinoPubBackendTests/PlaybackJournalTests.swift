import XCTest
@testable import KinoPubBackend

final class PlaybackJournalTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let movie = PlaybackKey(id: 10, season: nil, video: 1)
  private let episode = PlaybackKey(id: 10, season: 2, video: 3)

  func testRecordReplacesTheSameKeyAndIsNotSynced() {
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 100, duration: 6000, now: now)
    journal.record(movie, seconds: 250, duration: 6000, now: now.addingTimeInterval(10))
    XCTAssertEqual(journal.entries.count, 1)
    XCTAssertEqual(journal.entry(for: movie)?.seconds, 250)
    XCTAssertEqual(journal.entry(for: movie)?.synced, false)
  }

  func testMovieAndEpisodeKeysDiffer() {
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 1, duration: nil, now: now)
    journal.record(episode, seconds: 2, duration: nil, now: now)
    XCTAssertEqual(journal.entries.count, 2)
  }

  func testTrimKeepsTheNewest() {
    var journal = PlaybackJournal(accountKey: "a")
    for i in 0..<(PlaybackJournal.maxEntries + 5) {
      journal.record(PlaybackKey(id: i, season: nil, video: 1), seconds: 100, duration: nil, now: now.addingTimeInterval(Double(i)))
    }
    XCTAssertEqual(journal.entries.count, PlaybackJournal.maxEntries)
    XCTAssertNil(journal.entry(for: PlaybackKey(id: 0, season: nil, video: 1)))
    XCTAssertNotNil(journal.entry(for: PlaybackKey(id: PlaybackJournal.maxEntries + 4, season: nil, video: 1)))
  }

  func testStartOverStoresZeroAndTheMoment() {
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 900, duration: 6000, now: now)
    journal.startOver(movie, now: now.addingTimeInterval(5))
    XCTAssertEqual(journal.entry(for: movie)?.seconds, 0)
    XCTAssertEqual(journal.entry(for: movie)?.startedOverAt, now.addingTimeInterval(5))
  }

  func testFinishedAndUnsyncedList() {
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 100, duration: 6000, now: now)
    journal.record(episode, seconds: 200, duration: 3000, now: now.addingTimeInterval(1))
    journal.markSynced(movie, ifSavedAt: now)
    XCTAssertEqual(journal.unsynced().count, 1)
    journal.markFinished(episode, duration: 3000, now: now.addingTimeInterval(2))
    XCTAssertEqual(journal.entry(for: episode)?.finished, true)
  }

  func testMarkSyncedIgnoresANewerRecord() {
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 100, duration: nil, now: now)
    journal.record(movie, seconds: 300, duration: nil, now: now.addingTimeInterval(10)) // written while the request ran
    journal.markSynced(movie, ifSavedAt: now)
    XCTAssertEqual(journal.entry(for: movie)?.synced, false)
  }

  func testFileRoundTripOtherAccountAndVersion() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("journal.json")
    let file = PlaybackJournalFile(url: url)
    var journal = PlaybackJournal(accountKey: "a")
    journal.record(movie, seconds: 100, duration: 6000, now: now)
    file.save(journal)
    XCTAssertEqual(file.load(accountKey: "a").entry(for: movie)?.seconds, 100)
    XCTAssertTrue(file.load(accountKey: "b").entries.isEmpty, "another account must read an empty journal")
    file.wipe()
    XCTAssertTrue(file.load(accountKey: "a").entries.isEmpty)
  }
}

final class ResumeReconcilerTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private func local(_ seconds: TimeInterval, synced: Bool = true, startedOver: Date? = nil, finished: Bool = false, saved: Date? = nil) -> JournalEntry {
    JournalEntry(seconds: seconds, duration: 6000, savedAt: saved ?? now, startedOverAt: startedOver, finished: finished, synced: synced)
  }
  private func decide(_ local: JournalEntry?, server: TimeInterval?, finished: Bool = false, seen: Date? = nil,
                      played: TimeInterval = 3, scrubbed: Bool = false) -> ResumeDecision {
    ResumeReconciler.decide(local: local, server: server, serverFinished: finished, serverLastSeen: seen,
                            duration: 6000, playedSinceStart: played, userScrubbed: scrubbed)
  }

  func testNoServerAnswerKeepsLocal() { XCTAssertEqual(decide(local(1000), server: nil), .keep) }
  func testSmallDifferenceKeeps() { XCTAssertEqual(decide(local(1000), server: 1040), .keep) }
  func testServerFarAheadAsks() { XCTAssertEqual(decide(local(1000), server: 3000), .ask(server: 3000)) }
  func testServerBehindAndUnsyncedKeepsLocal() { XCTAssertEqual(decide(local(3000, synced: false), server: 500), .keep) }
  func testServerBehindSyncedAndNotNewerKeeps() { XCTAssertEqual(decide(local(3000), server: 500), .keep) }
  func testServerBehindButSeenAfterOurSaveAsks() {
    XCTAssertEqual(decide(local(3000), server: 500, seen: now.addingTimeInterval(100)), .ask(server: 500))
  }
  func testStartedOverIgnoresAnOlderServerPosition() {
    XCTAssertEqual(decide(local(0, startedOver: now), server: 3000, seen: now.addingTimeInterval(-50)), .keep)
    XCTAssertEqual(decide(local(0, startedOver: now), server: 3000), .keep, "no timestamp: stay")
  }
  func testStartedOverAndServerSeenLaterAsks() {
    XCTAssertEqual(decide(local(0, startedOver: now), server: 3000, seen: now.addingTimeInterval(60)), .ask(server: 3000))
  }
  func testUserScrubbedOrWatchedAWhileNeverChanges() {
    XCTAssertEqual(decide(local(1000), server: 3000, scrubbed: true), .keep)
    XCTAssertEqual(decide(local(1000), server: 3000, played: 20), .keep)
  }
  func testServerFinishedAsksUnlessLocalAlsoFinished() {
    XCTAssertEqual(decide(local(1000), server: 5900, finished: true), .ask(server: 5900))
    XCTAssertEqual(decide(local(6000, finished: true), server: 5900, finished: true), .keep)
  }
  func testNoLocalEntryFarServerAsks() { XCTAssertEqual(decide(nil, server: 3000), .ask(server: 3000)) }

  func testStartPositionFollowsTheResumeRules() {
    let rule: (TimeInterval?, TimeInterval?) -> TimeInterval? = { saved, _ in (saved ?? 0) >= 10 ? saved : nil }
    XCTAssertEqual(ResumeReconciler.startPosition(local: local(900), duration: 6000, resumeTime: rule), 900)
    XCTAssertNil(ResumeReconciler.startPosition(local: local(5), duration: 6000, resumeTime: rule))
    XCTAssertNil(ResumeReconciler.startPosition(local: local(900, finished: true), duration: 6000, resumeTime: rule))
    XCTAssertNil(ResumeReconciler.startPosition(local: nil, duration: 6000, resumeTime: rule))
  }
}
