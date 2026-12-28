import XCTest
@testable import KinoPubBackend

final class ContinueHiddenTests: XCTestCase {

  private func entry(id: Int = 1, time: Double?, lastSeen: Int?, season: Int? = nil, episode: Int? = nil) -> HistoryEntry {
    let media = episode.map { HistoryEntry.Media(id: nil, number: $0, snumber: season, title: nil, duration: nil, thumbnail: nil) }
    return HistoryEntry(time: time, counter: nil, lastSeen: lastSeen,
                        item: .init(id: id, title: "T", type: season == nil ? "movie" : "serial", year: nil, posters: nil), media: media)
  }

  private func hiddenMarks(_ e: HistoryEntry) -> [Int: ContinueHiddenMark] {
    [e.item.id: ContinueHidden.mark(for: e, now: Date(timeIntervalSince1970: 100))]
  }

  func testSameEntryStaysHidden() {
    let e = entry(time: 139, lastSeen: 1000)
    let result = ContinueHidden.filter([e], marks: hiddenMarks(e))
    XCTAssertTrue(result.visible.isEmpty)
    XCTAssertTrue(result.revived.isEmpty)
  }

  func testAccidentalReopenStaysHidden() {
    let old = entry(time: 139, lastSeen: 1000)
    let reopened = entry(time: 149, lastSeen: 2000)
    XCTAssertTrue(ContinueHidden.filter([reopened], marks: hiddenMarks(old)).visible.isEmpty)
  }

  func testRealWatchingRevives() {
    let old = entry(time: 139, lastSeen: 1000)
    let watched = entry(time: 259, lastSeen: 2000)
    let result = ContinueHidden.filter([watched], marks: hiddenMarks(old))
    XCTAssertEqual(result.visible.count, 1)
    XCTAssertEqual(result.revived, [1])
  }

  func testDifferentEpisodeRevivesEvenWithLowerTime() {
    let old = entry(time: 1000, lastSeen: 1000, season: 1, episode: 2)
    let next = entry(time: 5, lastSeen: 2000, season: 1, episode: 3)
    XCTAssertEqual(ContinueHidden.filter([next], marks: hiddenMarks(old)).visible.count, 1)
  }

  func testSyntheticMovieWithoutLastSeenUsesTimeOnly() {
    let old = entry(time: 100, lastSeen: nil)
    XCTAssertTrue(ContinueHidden.filter([entry(time: 130, lastSeen: nil)], marks: hiddenMarks(old)).visible.isEmpty)
    XCTAssertEqual(ContinueHidden.filter([entry(time: 190, lastSeen: nil)], marks: hiddenMarks(old)).visible.count, 1)
  }

  func testMarkWithoutTimeRevivesOnRealWatching() {
    let old = entry(time: nil, lastSeen: 1000)
    XCTAssertEqual(ContinueHidden.filter([entry(time: 120, lastSeen: 2000)], marks: hiddenMarks(old)).visible.count, 1)
  }

  func testOlderEntryThanMarkStaysHidden() {
    let old = entry(time: 100, lastSeen: 2000)
    XCTAssertTrue(ContinueHidden.filter([entry(time: 900, lastSeen: 1000)], marks: hiddenMarks(old)).visible.isEmpty)
  }

  func testOlderRowOfAnotherEpisodeStaysHidden() {
    let hidden = entry(time: 100, lastSeen: 2000, season: 1, episode: 6)
    let saved = entry(time: 900, lastSeen: 1000, season: 1, episode: 3)
    XCTAssertTrue(ContinueHidden.filter([saved], marks: hiddenMarks(hidden)).visible.isEmpty)
  }

  func testUnknownIdsPassThroughInOrder() {
    let hidden = entry(id: 2, time: 10, lastSeen: 1)
    let list = [entry(id: 1, time: 1, lastSeen: 1), hidden, entry(id: 3, time: 1, lastSeen: 1)]
    XCTAssertEqual(ContinueHidden.filter(list, marks: hiddenMarks(hidden)).visible.map(\.item.id), [1, 3])
  }

  func testStoreRoundTripResetAndCorruptData() throws {
    let suite = "ContinueHiddenTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = UserDefaultsContinueHiddenStore(defaults: defaults)
    let mark = ContinueHidden.mark(for: entry(time: 5, lastSeen: 9, season: 2, episode: 4), now: Date(timeIntervalSince1970: 50))
    store.hide(7, mark)
    XCTAssertEqual(UserDefaultsContinueHiddenStore(defaults: defaults).marks()[7], mark)
    store.unhide([7])
    XCTAssertTrue(store.marks().isEmpty)
    store.hide(8, mark); store.reset()
    XCTAssertTrue(store.marks().isEmpty)
    defaults.set(Data("not json".utf8), forKey: "continueHidden.v1")
    XCTAssertTrue(store.marks().isEmpty)
  }

  func testStoreKeepsAtMostTwoHundredNewestMarks() throws {
    let suite = "ContinueHiddenTests.cap.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = UserDefaultsContinueHiddenStore(defaults: defaults)
    for id in 1...205 {
      store.hide(id, ContinueHiddenMark(lastSeen: nil, time: nil, season: nil, episode: nil, hiddenAt: Date(timeIntervalSince1970: Double(id))))
    }
    let marks = store.marks()
    XCTAssertEqual(marks.count, UserDefaultsContinueHiddenStore.maxMarks)
    XCTAssertNil(marks[1])
    XCTAssertNotNil(marks[205])
  }

  func testInMemoryStoreBehavesTheSame() {
    let store = InMemoryContinueHiddenStore()
    let mark = ContinueHiddenMark(lastSeen: 1, time: 2, season: nil, episode: nil, hiddenAt: .now)
    store.hide(1, mark); store.hide(2, mark)
    store.unhide([1])
    XCTAssertEqual(Set(store.marks().keys), [2])
    store.reset()
    XCTAssertTrue(store.marks().isEmpty)
  }
}
