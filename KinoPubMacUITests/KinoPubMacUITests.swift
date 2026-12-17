//
//  KinoPubMacUITests.swift
//  KinoPubMacUITests
//
//  Mac smoke (docs/specs/mac-architecture.md step 2): the app on fixtures shows its sidebar. Read-only on the
//  account. Needs Screen Recording and Accessibility for the test runner (it moves the mouse).
//

import XCTest

@MainActor
final class KinoPubMacUITests: XCTestCase {

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testSidebarShowsSections() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"]
    app.launch()
    for title in ["Главная", "Обзор", "Закладки", "Загрузки"] {
      XCTAssertTrue(app.descendants(matching: .any)[title].firstMatch.waitForExistence(timeout: 15),
                    "Нет пункта «\(title)» в сайдбаре")
    }
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = "main"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
