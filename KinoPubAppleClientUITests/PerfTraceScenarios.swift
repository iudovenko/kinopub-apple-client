//
//  PerfTraceScenarios.swift
//  KinoPubAppleClientUITests
//
//  Scenarios recorded by scripts/perf-trace.sh with Instruments' SwiftUI template (body-update counts, step 0.5 of
//  docs/specs/swiftui-review-round1.md). Only with TEST_RUNNER_PERF_TRACE=<directory>: the test prepares the screen,
//  writes `ready`, waits for the script to create `go` (the recording is on), runs the scenario and writes `done`.
//

import XCTest

final class PerfTraceScenarios: KinoPubUITestCase {
  private var directory: URL!

  override func setUp() async throws {
    try await super.setUp()
    guard let path = ProcessInfo.processInfo.environment["PERF_TRACE"] else { throw XCTSkip("PERF_TRACE not set") }
    directory = URL(fileURLWithPath: path)
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    launchApp(["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-fixtureCatalog", "YES", "-fixtureImages", "YES",
               "-fixtureScale", "20"] + extra)
  }

  private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[id].firstMatch
  }

  /// `ready` → wait for `go` (up to 2 min) → scenario → `done`.
  private func traced(_ scenario: () -> Void) {
    let go = directory.appendingPathComponent("go")
    try? FileManager.default.removeItem(at: go)
    FileManager.default.createFile(atPath: directory.appendingPathComponent("ready").path, contents: Data())
    let deadline = Date().addingTimeInterval(120)
    while !FileManager.default.fileExists(atPath: go.path), Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
    XCTAssertTrue(FileManager.default.fileExists(atPath: go.path), "Скрипт не начал запись")
    scenario()
    FileManager.default.createFile(atPath: directory.appendingPathComponent("done").path, contents: Data())
  }

  /// Push / pop of a title page ×10 (step B: `ContentItemView`, `AppChrome` closures).
  func testPushPop() {
    let app = launch()
    let shelf = element("main.shelf.hot", app)
    XCTAssertTrue(shelf.waitForExistence(timeout: 20), "Нет полки")
    // The first button is the shelf's «Все» header; the first bar button on the iPad is the sidebar toggle.
    let poster = shelf.buttons.matching(NSPredicate(format: "identifier != %@", "main.shelf.hot.all")).element(boundBy: 0)
    traced {
      for _ in 0..<10 {
        poster.tap()
        _ = element("mediaItem.primary", app).waitForExistence(timeout: 10)
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        _ = shelf.waitForExistence(timeout: 10)
      }
    }
  }

  /// «Главная» ↔ «Обзор» ×10.
  func testTabSwitch() {
    let app = launch()
    XCTAssertTrue(element("main.feed", app).waitForExistence(timeout: 20), "Главная не открылась")
    traced {
      for _ in 0..<10 {
        openTab("Обзор", in: app)
        openTab("Главная", in: app)
      }
    }
  }

  /// Downloads for 15 s with the moving fixture download (step G: `downloads.regroup` per tick).
  func testDownloadsIdle() {
    let app = launch(["-fixtureDownloadProgress", "YES"])
    XCTAssertTrue(element("main.feed", app).waitForExistence(timeout: 20), "Главная не открылась")
    openTab("Загрузки", in: app)
    traced { Thread.sleep(forTimeInterval: 15) }
  }
}
