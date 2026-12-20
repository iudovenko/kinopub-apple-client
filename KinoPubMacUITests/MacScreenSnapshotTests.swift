//
//  MacScreenSnapshotTests.swift
//  KinoPubMacUITests
//
//  Whole Mac windows on offline fixtures compared with SnapshotReferences (docs/specs/snapshot-testing.md,
//  layer B). Read-only. Record: TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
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
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-fixtureImages", "YES",
                           "-ApplePersistenceIgnoreState", "YES"]
      + extra
    app.launch()
    return app
  }

  func testHome() {
    let app = launch()
    XCTAssertTrue(app.descendants(matching: .any)["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная пустая")
    assertScreen(app, named: "home", precision: 0.99, perceptualPrecision: 0.97)
  }
}
