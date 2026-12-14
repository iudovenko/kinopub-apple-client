import XCTest
@testable import KinoPubBackend

final class RecommendationsCacheTests: XCTestCase {

  private struct Shelf: Codable, Equatable { var id: String; var titles: [String] }

  private func make() -> (RecommendationsCache<Shelf>, InMemoryRecommendationsCacheStorage) {
    let storage = InMemoryRecommendationsCacheStorage()
    return (RecommendationsCache<Shelf>(storage: storage), storage)
  }

  private let t0 = Date(timeIntervalSince1970: 1_000_000)

  func testRoundTrip() {
    let (cache, _) = make()
    let shelves = [Shelf(id: "taste", titles: ["A", "Б"]), Shelf(id: "similar-1", titles: ["C"])]
    cache.save(shelves, accountKey: "k", now: t0)
    let loaded = cache.load(accountKey: "k", now: t0.addingTimeInterval(60))
    XCTAssertEqual(loaded?.shelves, shelves)
    XCTAssertEqual(loaded?.savedAt, t0)
  }

  func testNoFileGivesNil() {
    XCTAssertNil(make().0.load(accountKey: "k", now: t0))
  }

  func testOtherVersionIsIgnoredAndRemoved() throws {
    let (cache, storage) = make()
    let old = RecommendationsSnapshot<Shelf>(version: 99, accountKey: "k", savedAt: t0, shelves: [])
    storage.data = try JSONEncoder().encode(old)
    XCTAssertNil(cache.load(accountKey: "k", now: t0))
    XCTAssertNil(storage.data)
  }

  func testCorruptAndTruncatedDataIsIgnoredAndRemoved() {
    let (cache, storage) = make()
    storage.data = Data("not json".utf8)
    XCTAssertNil(cache.load(accountKey: "k", now: t0))
    XCTAssertNil(storage.data)
    cache.save([Shelf(id: "a", titles: ["x"])], accountKey: "k", now: t0)
    storage.data = storage.data.map { $0.prefix($0.count / 2) }.map(Data.init)
    XCTAssertNil(cache.load(accountKey: "k", now: t0))
  }

  func testOtherAccountKeyIsIgnoredButKept() {
    let (cache, storage) = make()
    cache.save([Shelf(id: "a", titles: [])], accountKey: "old", now: t0)
    XCTAssertNil(cache.load(accountKey: "new", now: t0))
    XCTAssertNotNil(storage.data)
  }

  func testAgeLimitIsSevenDays() {
    let (cache, _) = make()
    cache.save([Shelf(id: "a", titles: [])], accountKey: "k", now: t0)
    XCTAssertNotNil(cache.load(accountKey: "k", now: t0.addingTimeInterval(7 * 24 * 3600)))
    XCTAssertNil(cache.load(accountKey: "k", now: t0.addingTimeInterval(8 * 24 * 3600)))
  }

  func testClearAndLastWriteWins() {
    let (cache, _) = make()
    cache.save([Shelf(id: "a", titles: [])], accountKey: "k", now: t0)
    cache.save([Shelf(id: "b", titles: [])], accountKey: "k", now: t0)
    XCTAssertEqual(cache.load(accountKey: "k", now: t0)?.shelves.map(\.id), ["b"])
    cache.clear()
    XCTAssertNil(cache.load(accountKey: "k", now: t0))
  }

  func testRecomputePolicyBoundaries() {
    XCTAssertFalse(RecommendationsCachePolicy.needsRecompute(savedAt: t0, now: t0.addingTimeInterval(3599)))
    XCTAssertFalse(RecommendationsCachePolicy.needsRecompute(savedAt: t0, now: t0.addingTimeInterval(2 * 3600 - 1)))
    XCTAssertTrue(RecommendationsCachePolicy.needsRecompute(savedAt: t0, now: t0.addingTimeInterval(2 * 3600)))
    XCTAssertTrue(RecommendationsCachePolicy.needsRecompute(savedAt: t0, now: t0.addingTimeInterval(3 * 3600)))
  }

  func testFileStorageWritesAndRemoves() throws {
    let url = URL.temporaryDirectory.appending(path: "reco-\(UUID().uuidString)").appending(path: "snapshot.json")
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let cache = RecommendationsCache<Shelf>(storage: FileRecommendationsCacheStorage(url: url))
    cache.save([Shelf(id: "a", titles: ["x"])], accountKey: "k", now: t0)
    XCTAssertEqual(cache.load(accountKey: "k", now: t0)?.shelves.first?.titles, ["x"])
    cache.clear()
    XCTAssertNil(cache.load(accountKey: "k", now: t0))
  }
}
