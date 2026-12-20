//
//  PerformanceTests.swift
//  KinoPubAppleClientUITests
//
//  The performance baseline of docs/specs/swiftui-review-round1.md (step 0.5): XCTest metrics on fixtures, offline.
//  Only with TEST_RUNNER_PERF_RUN=1 (scripts/perf-run.sh): a full UI run must not spend minutes here. They never
//  fail on numbers (no baselines); the numbers go to docs/perf/round1/.
//

import XCTest

final class PerformanceTests: KinoPubUITestCase {
  static let subsystem = "com.iudovenko.kinopub"
  static let category = "perf"

  /// Offline, scaled: N × 12 titles in the catalog, folder «Смотрю» and Downloads.
  private var perfArguments: [String] {
    ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-fixtureCatalog", "YES", "-fixtureImages", "YES",
     "-fixtureScale", "20"]
  }

  private var options: XCTMeasureOptions {
    let options = XCTMeasureOptions()
    options.iterationCount = 5
    return options
  }

  override func setUp() async throws {
    try await super.setUp()
    guard ProcessInfo.processInfo.environment["PERF_RUN"] != nil else { throw XCTSkip("PERF_RUN not set") }
  }

  private func configured(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-searchLayout", "list",
                           "-readOnlyAccount", "YES"] + perfArguments + extra
    return app
  }

  private func signpost(_ name: String) -> XCTOSSignpostMetric {
    XCTOSSignpostMetric(subsystem: Self.subsystem, category: Self.category, name: name)
  }

  private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[id].firstMatch
  }

  /// Launch → the first Home shelf (`home.firstShelves`), memory of the app.
  func testLaunch() {
    let app = configured()
    measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true), signpost("home.firstShelves"),
                      XCTMemoryMetric(application: app)], options: options) {
      app.launch()
      XCTAssertTrue(element("main.shelf.hot", app).waitForExistence(timeout: 20), "Нет первой полки")
      app.terminate()
    }
  }

  /// A fast swipe through Home: scrolling and deceleration.
  func testHomeScroll() {
    let app = configured()
    app.launch()
    let feed = element("main.feed", app)
    XCTAssertTrue(feed.waitForExistence(timeout: 20), "Главная не открылась")
    let measureOptions = options
    measureOptions.invocationOptions = [.manuallyStop]
    measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: measureOptions) {
      feed.swipeUp(velocity: .fast)
      stopMeasuring()
      feed.swipeDown(velocity: .fast)
      feed.swipeDown(velocity: .fast)
    }
  }

  /// A title page pushed and popped (`title.open`); the push / pop count is traced by scripts/perf-trace.sh.
  func testTitleOpen() {
    let app = configured()
    app.launch()
    let shelf = element("main.shelf.hot", app)
    XCTAssertTrue(shelf.waitForExistence(timeout: 20), "Нет полки")
    // The shelf's first button is its «Все» header (it opens the list), so the first poster is the first other one.
    let poster = shelf.buttons.matching(NSPredicate(format: "identifier != %@", "main.shelf.hot.all")).element(boundBy: 0)
    measure(metrics: [signpost("title.open"), XCTCPUMetric(application: app)], options: options) {
      poster.tap()
      XCTAssertTrue(element("mediaItem.primary", app).waitForExistence(timeout: 10), "Тайтл не открылся")
      app.navigationBars.buttons["BackButton"].firstMatch.tap()
      XCTAssertTrue(shelf.waitForExistence(timeout: 10))
    }
  }

  /// Downloads with the moving fixture download, 15 s idle: CPU and memory (step G's case).
  func testDownloadsIdle() {
    let app = configured(["-fixtureDownloadProgress", "YES"])
    app.launch()
    XCTAssertTrue(element("main.feed", app).waitForExistence(timeout: 20), "Главная не открылась")
    openTab("Загрузки", in: app)
    measure(metrics: [XCTCPUMetric(application: app), XCTMemoryMetric(application: app)], options: options) {
      Thread.sleep(forTimeInterval: 15)
    }
  }
}
