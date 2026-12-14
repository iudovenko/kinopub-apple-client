import XCTest
@testable import KinoPubBackend

final class SnapshotCacheTests: XCTestCase {
  private var dir: URL!
  override func setUp() { dir = FileManager.default.temporaryDirectory.appending(path: "snap-\(UUID().uuidString)") }
  override func tearDown() { try? FileManager.default.removeItem(at: dir) }

  private func cache(_ name: String = "a", version: Int = 1, maxAge: TimeInterval = 100) -> SnapshotCache<[String]> {
    SnapshotCache(name: name, version: version, maxAge: maxAge, directory: dir)
  }

  func testRoundTrip() {
    let now = Date(timeIntervalSince1970: 5000)
    cache().save(["x", "y"], accountKey: "k", now: now)
    let loaded = cache().load(accountKey: "k", now: now.addingTimeInterval(10))
    XCTAssertEqual(loaded?.value, ["x", "y"])
    XCTAssertEqual(loaded?.savedAt, now)
  }

  func testAnotherLoginSeesNothing() {
    cache().save(["x"], accountKey: "k")
    XCTAssertNil(cache().load(accountKey: "other"))
  }

  func testTooOldIsIgnored() {
    let now = Date(timeIntervalSince1970: 5000)
    cache().save(["x"], accountKey: "k", now: now)
    XCTAssertNotNil(cache().load(accountKey: "k", now: now.addingTimeInterval(100)))
    XCTAssertNil(cache().load(accountKey: "k", now: now.addingTimeInterval(101)))
  }

  func testOtherVersionIsRemoved() {
    cache(version: 1).save(["x"], accountKey: "k")
    XCTAssertNil(cache(version: 2).load(accountKey: "k"))
    XCTAssertNil(cache(version: 1).load(accountKey: "k"))
  }

  func testDamagedFileIsRemoved() throws {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appending(path: "a.json")
    try Data("nope".utf8).write(to: file)
    XCTAssertNil(cache().load(accountKey: "k"))
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
  }

  func testNamesAreIndependentAndClearAllWipesEverything() {
    cache("a").save(["1"], accountKey: "k")
    cache("b").save(["2"], accountKey: "k")
    XCTAssertEqual(cache("b").load(accountKey: "k")?.value, ["2"])
    SnapshotCache<[String]>.clearAll(directory: dir)
    XCTAssertNil(cache("a").load(accountKey: "k"))
    XCTAssertNil(cache("b").load(accountKey: "k"))
  }
}
