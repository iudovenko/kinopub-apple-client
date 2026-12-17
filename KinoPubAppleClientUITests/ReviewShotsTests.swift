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

  /// The player with a real (local) video, so AVKit draws its own controls next to ours: portrait and, on a phone,
  /// on its side; with the controls up and the ⚙ menu open. Runs only with TEST_RUNNER_FIXTURE_VIDEO (a file URL).
  func testPlayerWithVideo() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else {
      throw XCTSkip("FIXTURE_VIDEO not set")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-readOnlyAccount", "YES",
                           "-fixtureVideoURL", video]
    app.launch()
    let card = app.descendants(matching: .any)["continueWatching.card"].firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 15))
    card.tap()
    let episode = app.descendants(matching: .any)["episode.card"].firstMatch
    XCTAssertTrue(episode.waitForExistence(timeout: 15))
    episode.tap()
    let container = app.descendants(matching: .any)["player.container"]
    XCTAssertTrue(container.waitForExistence(timeout: 15))
    Thread.sleep(forTimeInterval: 4)
    func showControls() {
      // A tap in the middle of the video brings up AVKit's controls together with ours.
      container.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
      Thread.sleep(forTimeInterval: 0.6)
      let raw = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      raw.name = "raw-\(Date().timeIntervalSince1970)"; raw.lifetime = .keepAlways; add(raw)
      let tree = XCTAttachment(string: app.debugDescription); tree.lifetime = .keepAlways; add(tree)
    }
    showControls(); shot("20-player-video", app)
    app.descendants(matching: .any)["player.settings"].tap()
    Thread.sleep(forTimeInterval: 1); shot("21-player-menu", app)
    app.tap()  // closes the menu
    let rotate = app.descendants(matching: .any)["player.rotate"]
    if rotate.exists {
      showControls(); rotate.tap(); Thread.sleep(forTimeInterval: 2)
      showControls(); shot("22-player-video-landscape", app)
    }
  }
}
