//
//  MacScreenSnapshotTests.swift
//  KinoPubMacUITests
//
//  Whole Mac windows on offline fixtures compared with SnapshotReferences (docs/specs/snapshot-testing.md,
//  layer B). Read-only. Record: TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all, then scripts/snapshots-pull-mac.sh.
//

import XCTest

@MainActor
final class MacScreenSnapshotTests: XCTestCase {

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-mainRecoKind", "all", "-fixtureImages", "YES",
                           "-fixtureFixedDates", "YES", "-ApplePersistenceIgnoreState", "YES"] + extra
    app.launch()
    return app
  }

  private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[id].firstMatch
  }

  /// Passes the test's own name on: otherwise every reference is named after this helper.
  private func check(_ app: XCUIApplication, _ name: String, testName: String = #function, line: UInt = #line) {
    assertScreen(app, named: name, precision: 0.99, perceptualPrecision: 0.97, testName: testName, line: line)
  }

  private func openHome() -> XCUIApplication {
    let app = launch()
    XCTAssertTrue(element("Продолжить", in: app).waitForExistence(timeout: 15), "Главная пустая")
    return app
  }

  func testHome() {
    check(openHome(), "home")
  }

  func testDiscover() {
    let app = launch(["-fixtureCatalog", "YES"])
    XCTAssertTrue(element("Обзор", in: app).waitForExistence(timeout: 15), "Нет сайдбара")
    element("Обзор", in: app).click()
    XCTAssertTrue(element("discover.filters", in: app).waitForExistence(timeout: 10), "Обзор не открылся")
    check(app, "discover")
  }

  func testBookmarks() {
    let app = openHome()
    element("sidebar.bookmarks", in: app).click()
    // The folder chip's label carries the count («Смотрю, 9»), so it is found by its identifier.
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "bookmarks.folder").firstMatch
      .waitForExistence(timeout: 10), "Закладки не открылись")
    check(app, "bookmarks")
  }

  func testDownloads() {
    let app = openHome()
    element("sidebar.downloads", in: app).click()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "downloads.show").firstMatch
      .waitForExistence(timeout: 10), "Загрузки не открылись")
    check(app, "downloads")
  }

  func testSeries() {
    let app = launch(["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(element("Пацаны", in: app).waitForExistence(timeout: 15), "Страница сериала не открылась")
    check(app, "series")
  }

  func testMovie() {
    let app = launch(["-openURL", "kinopub://item/990002"])
    XCTAssertTrue(element("Одиссея", in: app).waitForExistence(timeout: 15), "Страница фильма не открылась")
    check(app, "movie")
  }

  func testSignIn() {
    let app = launch(["-fixtureActivation", "YES"])
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "auth.code").firstMatch
      .waitForExistence(timeout: 10), "Нет экрана входа")
    sleep(1)
    check(app, "sign-in")
  }
}
