//
//  ScreenSnapshotTests.swift
//  KinoPubAppleClientUITests
//
//  Whole screens on offline fixtures compared with SnapshotReferences (docs/specs/snapshot-testing.md, layer B).
//  Read-only. Record: TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
//

import XCTest

@MainActor
final class ScreenSnapshotTests: KinoPubUITestCase {

  private var seeded: [String] { ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-fixtureImages", "YES"] }

  override func setUp() async throws {
    try await super.setUp()
    if UIDevice.current.userInterfaceIdiom == .phone { XCUIDevice.shared.orientation = .portrait }
  }

  func testHome() {
    let app = launchApp(seeded)
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная не открылась")
    assertScreen(app, named: "home")
  }
}
