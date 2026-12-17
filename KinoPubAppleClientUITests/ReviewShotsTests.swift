//
//  ReviewShotsTests.swift
//  KinoPubAppleClientUITests
//
//  Not assertions: one screenshot per main screen on offline fixtures (read-only), for a design review on any
//  iPhone / iPad / foldable simulator. Run with -only-testing:KinoPubAppleClientUITests/ReviewShotsTests.
//

import XCTest

@MainActor
final class ReviewShotsTests: KinoPubUITestCase {

  private var seeded: [String] { ["-seedFixtures", "YES", "-simulateHTTPStatus", "500"] }

  private func shot(_ name: String, _ app: XCUIApplication) {
    Thread.sleep(forTimeInterval: 1.5)
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testScreens() {
    let app = launchApp(seeded)
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная не открылась")
    shot("01-home", app)
    app.swipeUp()
    shot("02-home-shelves", app)
    openTab("Обзор", in: app)
    shot("03-discover", app)
    openTab("Закладки", in: app)
    shot("04-library", app)
    openTab("Профиль", in: app)
    shot("05-profile", app)
  }

  func testTitles() {
    var app = launchApp(seeded + ["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(app.staticTexts["Пацаны"].firstMatch.waitForExistence(timeout: 15), "Страница сериала не открылась")
    shot("06-title-series", app)
    app.swipeUp()
    shot("07-title-series-lower", app)
    app.terminate()
    app = launchApp(seeded + ["-openURL", "kinopub://item/990002"])
    XCTAssertTrue(app.staticTexts["Одиссея"].firstMatch.waitForExistence(timeout: 15), "Страница фильма не открылась")
    shot("08-title-movie", app)
  }

  func testSearchAndSignIn() {
    var app = launchApp(seeded + ["-searchQuery", "пац"])
    openTab("Поиск", in: app)
    shot("09-search", app)
    app.terminate()
    app = launchApp(seeded + ["-fixtureActivation", "YES"])
    shot("10-sign-in", app)
  }
}
