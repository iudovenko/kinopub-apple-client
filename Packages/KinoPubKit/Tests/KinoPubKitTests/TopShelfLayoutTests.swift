//
//  TopShelfLayoutTests.swift
//  KinoPubKitTests
//

import XCTest
@testable import KinoPubKit

final class TopShelfSnapshotMigrationTests: XCTestCase {
  private var directory: URL!

  override func setUp() {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
  }

  private var file: URL { directory.appendingPathComponent("TopShelf/snapshot.json") }

  private func write(_ json: String) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(json.utf8).write(to: file)
  }

  /// A file the 1.2 app wrote: «Продолжить» only. It still shows, as the one row it was.
  func testVersionOneStillLoads() throws {
    try write("""
    {"version":1,"savedAt":1800000000,"continueItems":[{"id":52759,"title":"Пацаны","subtitle":"С2 · Э4",\
    "imageURL":"https://cdn/x.jpg","progress":0.4,"season":2,"episode":4}]}
    """)
    let snapshot = try XCTUnwrap(FileTopShelfSnapshotStore(directory: directory).load())
    XCTAssertEqual(snapshot.version, 1)
    XCTAssertEqual(snapshot.continueItems.map(\.id), [52759])
    XCTAssertEqual(snapshot.newEpisodes, [])
    XCTAssertNil(snapshot.bookmarks)
    XCTAssertEqual(TopShelfLayout.rows(for: snapshot, language: "ru").map(\.kind), [.continueWatching])
  }

  func testVersionTwoRoundTrips() {
    let store = FileTopShelfSnapshotStore(directory: directory)
    let snapshot = TopShelfSnapshot(savedAt: Date(timeIntervalSince1970: 1_800_000_000),
                                    continueItems: [.init(id: 1, title: "A", progress: 0.5)],
                                    newEpisodes: [.init(id: 2, title: "B", subtitle: "С3 · Э8", season: 3, episode: 8)],
                                    bookmarks: .init(title: "Смотрю", items: [.init(id: 3, title: "C")]))
    store.save(snapshot)
    XCTAssertEqual(store.load(), snapshot)
    XCTAssertEqual(store.load()?.version, 2)
  }

  /// A newer app's file (or a broken one) is dropped, not half-read.
  func testNewerVersionIsDropped() throws {
    try write(#"{"version":3,"savedAt":1800000000,"continueItems":[]}"#)
    XCTAssertNil(FileTopShelfSnapshotStore(directory: directory).load())
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
  }

  /// Ten per row keeps the file small (the shelf shows fewer anyway).
  func testRowsAreCappedWhenSaved() {
    let many = (1...15).map { TopShelfSnapshot.Item(id: $0, title: "\($0)") }
    let snapshot = TopShelfSnapshot(continueItems: many, newEpisodes: many, bookmarks: .init(title: "F", items: many))
    XCTAssertEqual(snapshot.continueItems.count, 10)
    XCTAssertEqual(snapshot.newEpisodes.count, 10)
    XCTAssertEqual(snapshot.bookmarks?.items.count, 10)
  }
}

final class TopShelfLayoutTests: XCTestCase {
  private func item(_ id: Int, _ title: String, subtitle: String? = nil, progress: Double? = nil,
                    season: Int? = nil, episode: Int? = nil) -> TopShelfSnapshot.Item {
    .init(id: id, title: title, subtitle: subtitle, imageURL: URL(string: "https://cdn/\(id).jpg"), progress: progress,
          season: season, episode: episode)
  }

  func testRowsInOrderWithShapesAndTitles() {
    let snapshot = TopShelfSnapshot(continueItems: [item(1, "Пацаны", subtitle: "С2 · Э4", progress: 0.5, season: 2, episode: 4)],
                                    newEpisodes: [item(2, "Офис", subtitle: "С3 · Э8", season: 3, episode: 8)],
                                    bookmarks: .init(title: "Смотрю", items: [item(3, "Дюна")]))
    let rows = TopShelfLayout.rows(for: snapshot, language: "ru-RU")
    XCTAssertEqual(rows.map(\.kind), [.continueWatching, .newEpisodes, .bookmarks])
    XCTAssertEqual(rows.map(\.title), ["Продолжить", "Новые серии", "Смотрю"])
    XCTAssertEqual(rows.map(\.shape), [.wide, .poster, .poster])
    XCTAssertEqual(rows[0].entries[0].label, "Пацаны · С2 · Э4")
    XCTAssertEqual(rows[0].entries[0].progress, 0.5)
    XCTAssertEqual(DeepLink(url: rows[1].entries[0].displayURL), .item(id: 2))
    // Play on «Новые серии»: the next episode to watch.
    XCTAssertEqual(DeepLink(url: rows[1].entries[0].playURL), .play(id: 2, season: 3, episode: 8))
    XCTAssertEqual(DeepLink(url: rows[2].entries[0].playURL), .play(id: 3, season: nil, episode: nil))
    XCTAssertEqual(TopShelfLayout.rows(for: snapshot, language: "en").map(\.title), ["Continue", "New episodes", "Смотрю"])
    XCTAssertEqual(TopShelfLayout.rows(for: snapshot, language: "lt").map(\.title), ["Tęsti", "Naujos serijos", "Смотрю"])
  }

  /// A title shows once: in «Продолжить» if it is there, else in «Новые серии», else in the folder.
  func testTitleShowsOnceInTheFirstRow() {
    let snapshot = TopShelfSnapshot(continueItems: [item(1, "A", progress: 0.3)],
                                    newEpisodes: [item(1, "A"), item(2, "B")],
                                    bookmarks: .init(title: "F", items: [item(2, "B"), item(1, "A"), item(3, "C")]))
    let rows = TopShelfLayout.rows(for: snapshot, language: "ru")
    XCTAssertEqual(rows.map { $0.entries.map(\.id) }, [[1], [2], [3]])
  }

  /// Empty rows are left out; nothing at all gives no rows (the static image shows).
  func testEmptyRowsAreLeftOut() {
    let onlyFolder = TopShelfSnapshot(continueItems: [], newEpisodes: [], bookmarks: .init(title: "F", items: [item(3, "C")]))
    XCTAssertEqual(TopShelfLayout.rows(for: onlyFolder, language: "ru").map(\.kind), [.bookmarks])
    let emptyFolder = TopShelfSnapshot(continueItems: [item(1, "A")], bookmarks: .init(title: "F", items: []))
    XCTAssertEqual(TopShelfLayout.rows(for: emptyFolder, language: "ru").map(\.kind), [.continueWatching])
    XCTAssertEqual(TopShelfLayout.rows(for: TopShelfSnapshot(continueItems: []), language: "ru"), [])
  }

  /// Progress is drawn only on «Продолжить»; an unnamed folder gets the generic title.
  func testProgressOnlyOnContinueAndFolderFallbackTitle() {
    let snapshot = TopShelfSnapshot(continueItems: [], newEpisodes: [item(2, "B", progress: 0.7)],
                                    bookmarks: .init(title: "  ", items: [item(3, "C")]))
    let rows = TopShelfLayout.rows(for: snapshot, language: "ru")
    XCTAssertNil(rows[0].entries[0].progress)
    XCTAssertEqual(rows[1].title, "Закладки")
  }
}
