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

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"] + extra
    app.launch()
    return app
  }

  private func shot(_ name: String, _ app: XCUIApplication) {
    Thread.sleep(forTimeInterval: 1.5)
    let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// Each sidebar section opens and shows content; one screenshot each for the review.
  func testSidebarSectionsOpen() {
    let app = launch()
    let home = app.descendants(matching: .any)["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет сайдбара")
    XCTAssertTrue(app.descendants(matching: .any)["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная пустая")
    shot("mac-01-home", app)
    for (index, title) in ["Обзор", "Закладки", "Загрузки"].enumerated() {
      app.descendants(matching: .any)[title].firstMatch.click()
      shot("mac-0\(index + 2)-\(title)", app)
    }
  }

  /// A title page opened by link (the DEBUG -openURL launch argument), series and movie.
  func testTitlePagesOpen() {
    var app = launch(["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(app.descendants(matching: .any)["Пацаны"].firstMatch.waitForExistence(timeout: 15), "Страница сериала не открылась")
    shot("mac-05-series", app)
    app.terminate()
    app = launch(["-openURL", "kinopub://item/990002"])
    XCTAssertTrue(app.descendants(matching: .any)["Одиссея"].firstMatch.waitForExistence(timeout: 15), "Страница фильма не открылась")
    shot("mac-06-movie", app)
  }
}
