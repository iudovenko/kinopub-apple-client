import XCTest
@testable import KinoPubBackend

final class NewEpisodesHiddenTests: XCTestCase {

  private func suite() throws -> (UserDefaults, () -> Void) {
    let name = "NewEpisodesHiddenTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
    return (defaults, { defaults.removePersistentDomain(forName: name) })
  }

  func testStoresAreIndependentOnTheSameDefaults() throws {
    let (defaults, cleanup) = try suite(); defer { cleanup() }
    let episodes = NewEpisodesHidden.store(defaults)
    let continueStore = UserDefaultsContinueHiddenStore(defaults: defaults)
    episodes.hide(1, NewEpisodesHidden.mark(now: .now))
    XCTAssertEqual(Set(episodes.marks().keys), [1])
    XCTAssertTrue(continueStore.marks().isEmpty)
    continueStore.hide(2, NewEpisodesHidden.mark(now: .now))
    XCTAssertEqual(Set(episodes.marks().keys), [1])
  }

  func testMarksSurviveANewInstanceAndResetClearsOnlyItsOwnKey() throws {
    let (defaults, cleanup) = try suite(); defer { cleanup() }
    NewEpisodesHidden.store(defaults).hide(5, NewEpisodesHidden.mark(now: .now))
    UserDefaultsContinueHiddenStore(defaults: defaults).hide(6, NewEpisodesHidden.mark(now: .now))
    XCTAssertEqual(Set(NewEpisodesHidden.store(defaults).marks().keys), [5])
    NewEpisodesHidden.store(defaults).reset()
    XCTAssertTrue(NewEpisodesHidden.store(defaults).marks().isEmpty)
    XCTAssertEqual(Set(UserDefaultsContinueHiddenStore(defaults: defaults).marks().keys), [6])
  }

  func testCandidatesKeepOrderAndDoNotUseUpSlots() {
    let order = Array(1...12)
    XCTAssertEqual(NewEpisodesHidden.candidates(order: order, hidden: [1, 2], max: 10), Array(3...12))
    XCTAssertEqual(NewEpisodesHidden.candidates(order: [5, 3, 9], hidden: [3], max: 10), [5, 9])
    XCTAssertEqual(NewEpisodesHidden.candidates(order: order, hidden: [], max: 3), [1, 2, 3])
  }

  func testHiddenStaysHiddenRegardlessOfNewEpisodeCount() {
    // The filter looks at ids only: a hidden show with more new episodes is still hidden.
    XCTAssertTrue(NewEpisodesHidden.candidates(order: [7], hidden: [7], max: 10).isEmpty)
  }

  func testOnlyShowsReallyWatchedAreOwn() {
    XCTAssertFalse(NewEpisodesResolver.isOwn(watched: 0, inHistory: true))
    XCTAssertTrue(NewEpisodesResolver.isOwn(watched: 1, inHistory: true))
    XCTAssertFalse(NewEpisodesResolver.isOwn(watched: 1, inHistory: false))
    XCTAssertTrue(NewEpisodesResolver.isOwn(watched: 3, inHistory: false))
  }

  func testNewsCameAfterTheLastViewOrLately() {
    let now = Date(timeIntervalSince1970: 100 * 24 * 3600)
    let day = 24 * 3600
    XCTAssertTrue(NewEpisodesResolver.hasNews(updatedAt: 50 * day, lastSeen: 49 * day, now: now))
    XCTAssertFalse(NewEpisodesResolver.hasNews(updatedAt: 99 * day, lastSeen: 99 * day + 1, now: now))
    XCTAssertTrue(NewEpisodesResolver.hasNews(updatedAt: 90 * day, lastSeen: nil, now: now))
    XCTAssertFalse(NewEpisodesResolver.hasNews(updatedAt: 60 * day, lastSeen: nil, now: now))
    XCTAssertFalse(NewEpisodesResolver.hasNews(updatedAt: nil, lastSeen: nil, now: now))
  }
}
