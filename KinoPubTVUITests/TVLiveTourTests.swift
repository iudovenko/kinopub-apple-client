//
//  TVLiveTourTests.swift
//  KinoPubTVUITests
//
//  A screenshot tour of the real account for a review (TEST_RUNNER_LIVE_TOUR=1; skipped otherwise). Read-only: no
//  playback, no marks; titles open through «О сериале», never through «Продолжить» (that starts the episode).
//

import XCTest

@MainActor
final class TVLiveTourTests: XCTestCase {

  private let remote = XCUIRemote.shared

  override func setUp() async throws {
    continueAfterFailure = true
    try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_TOUR"] == "1", "LIVE_TOUR not set")
  }

  private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES"]
    app.launch()
    return app
  }

  private func shot(_ name: String, wait: UInt32 = 2) {
    sleep(wait)
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func press(_ button: XCUIRemote.Button, _ times: Int = 1) {
    for _ in 0..<times { remote.press(button); usleep(500_000) }
  }

  private func toTabs(_ app: XCUIApplication) {
    let home = app.buttons["Главная"].firstMatch
    _ = home.waitForExistence(timeout: 15)
    for _ in 0..<8 where !(app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch.elementType == .button
                           && ["Поиск", "Главная", "Обзор", "Библиотека", "Настройки"].contains(app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch.label)) {
      press(.up)
    }
  }

  private func openTab(_ app: XCUIApplication, _ title: String) {
    toTabs(app)
    let tab = app.buttons[title].firstMatch
    for _ in 0..<6 where !tab.hasFocus {
      let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
      press(focused.frame.midX < tab.frame.midX ? .right : .left)
    }
    sleep(2)
  }

  func testTour() {
    let app = launch()
    shot("01-home-start", wait: 10)
    press(.down); shot("02-home-down1")
    press(.down); shot("03-home-down2")
    press(.down); shot("04-home-down3")
    press(.down, 2); shot("05-home-down5")

    openTab(app, "Обзор"); shot("06-discover-tab")
    press(.down); shot("07-discover-down1")
    press(.down, 2); shot("08-discover-down3")

    openTab(app, "Библиотека"); shot("09-library-tab")
    press(.down); shot("10-library-down1")

    openTab(app, "Настройки"); shot("11-profile-tab")
    press(.down); shot("12-profile-down1")

    openTab(app, "Поиск"); shot("13-search-tab")
    press(.down); shot("14-search-down1")

    // A title page through the hero's «О сериале» (never «Продолжить»).
    openTab(app, "Главная")
    press(.down)
    let about = app.buttons["main.hero.about"].firstMatch
    if about.waitForExistence(timeout: 5) {
      for _ in 0..<4 where !about.hasFocus { press(.right) }
      if about.hasFocus {
        press(.select)
        shot("15-title-top", wait: 5)
        press(.down); shot("16-title-down1")
        press(.down); shot("17-title-down2")
        press(.down, 2); shot("18-title-down4")
        press(.menu)
      }
    }
    shot("19-back-home")
  }
}
