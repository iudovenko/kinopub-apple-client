import XCTest
@testable import KinoPubKit

final class DeepLinkTests: XCTestCase {
  private func link(_ string: String) -> DeepLink? { DeepLink(url: URL(string: string)!) }

  func testRoundTrip() {
    for value in [DeepLink.item(id: 7), .item(id: 7, focusEpisodes: true), .play(id: 52759, season: nil, episode: nil),
                  .play(id: 52759, season: 2, episode: 4)] {
      XCTAssertEqual(DeepLink(url: value.url), value, value.url.absoluteString)
    }
  }

  func testParses() {
    XCTAssertEqual(link("kinopub://item/123"), .item(id: 123))
    XCTAssertEqual(link("kinopub://item/123?episodes=1"), .item(id: 123, focusEpisodes: true))
    XCTAssertEqual(link("kinopub://play/9"), .play(id: 9, season: nil, episode: nil))
    XCTAssertEqual(link("kinopub://play/9?season=2&episode=5"), .play(id: 9, season: 2, episode: 5))
    XCTAssertEqual(link("KINOPUB://ITEM/5/"), .item(id: 5))
    XCTAssertEqual(link("kinopub:///item/5"), .item(id: 5))
  }

  func testRejects() {
    XCTAssertNil(link("https://kino.pub/item/1"))
    XCTAssertNil(link("kinopub://item/abc"))
    XCTAssertNil(link("kinopub://item/-1"))
    XCTAssertNil(link("kinopub://item/0"))
    XCTAssertNil(link("kinopub://watch/1"))
    XCTAssertNil(link("kinopub://item"))
    XCTAssertEqual(link("kinopub://play/1?season=2"), .play(id: 1, season: nil, episode: nil))
  }
}

final class TopShelfSnapshotTests: XCTestCase {
  private var directory: URL!

  override func setUp() {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
  }

  private func sample() -> TopShelfSnapshot {
    TopShelfSnapshot(savedAt: Date(timeIntervalSince1970: 1_800_000_000), continueItems: [
      .init(id: 52759, title: "Пацаны", subtitle: "С2 · Э4", imageURL: URL(string: "https://cdn/x.jpg"), progress: 0.4,
            season: 2, episode: 4),
      .init(id: 128776, title: "Одиссея", progress: 1.7)
    ])
  }

  func testSaveLoadClear() {
    let store = FileTopShelfSnapshotStore(directory: directory)
    XCTAssertNil(store.load())
    store.save(sample())
    XCTAssertEqual(store.load(), sample())
    store.clear()
    XCTAssertNil(store.load())
  }

  /// A real Apple TV lets an app write only into caches, the App Group container's included.
  func testSnapshotLivesInTheContainersCaches() {
    let container = URL(fileURLWithPath: "/group", isDirectory: true)
    XCTAssertEqual(FileTopShelfSnapshotStore.directory(inContainer: container)?.path, "/group/Library/Caches")
    XCTAssertNil(FileTopShelfSnapshotStore.directory(inContainer: nil))
  }

  func testNoDirectoryKeepsNothing() {
    let store = FileTopShelfSnapshotStore(directory: nil)
    store.save(sample())
    XCTAssertNil(store.load())
    XCTAssertNil(NoopTopShelfSnapshotStore().load())
  }

  func testCorruptOrOtherVersionIsDropped() throws {
    let store = FileTopShelfSnapshotStore(directory: directory)
    store.save(sample())
    let file = directory.appendingPathComponent("TopShelf/snapshot.json")
    try Data("{".utf8).write(to: file)
    XCTAssertNil(store.load())
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    var other = sample()
    other.version = 99
    store.save(other)
    XCTAssertNil(store.load())
  }

  func testLinksAndLimits() {
    let items = sample().continueItems
    XCTAssertEqual(DeepLink(url: items[0].playURL), .play(id: 52759, season: 2, episode: 4))
    XCTAssertEqual(DeepLink(url: items[0].displayURL), .item(id: 52759))
    XCTAssertEqual(DeepLink(url: items[1].playURL), .play(id: 128776, season: nil, episode: nil))
    XCTAssertEqual(items[1].progress, 1)
    let many = TopShelfSnapshot(continueItems: (1...15).map { .init(id: $0, title: "\($0)") })
    XCTAssertEqual(many.continueItems.count, TopShelfSnapshot.maxItems)
  }
}
