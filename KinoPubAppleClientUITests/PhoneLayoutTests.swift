//
//  PhoneLayoutTests.swift
//  KinoPubAppleClientUITests
//
//  The iPhone pass (docs/specs/iphone.md): run on an iPhone simulator; on an iPad they are skipped.
//

import XCTest

@MainActor
final class PhoneLayoutTests: KinoPubUITestCase {

  private var seeded: [String] { ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-readOnlyAccount", "YES"] }

  override func setUp() async throws {
    try await super.setUp()
    try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Только iPhone")
  }

  private func openPlayer(_ app: XCUIApplication) {
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let primary = element("mediaItem.primary", in: app)
    XCTAssertTrue(primary.waitForExistence(timeout: uiTimeout), "Нет главной кнопки")
    primary.tap()
    Thread.sleep(forTimeInterval: 2)
  }

  /// Our controls hide a few seconds into playback: a tap on the video brings them back.
  private func tapControl(_ id: String, in app: XCUIApplication) {
    let control = element(id, in: app)
    XCTAssertTrue(control.waitForExistence(timeout: uiTimeout), "Нет \(id)")
    control.tap()
  }

  func testRecommendedChipsHaveLabels() throws {
    let app = launchApp(seeded)
    let chips = element("main.reco.kind", in: app)
    for _ in 0..<4 where !chips.exists { app.swipeUp() }
    XCTAssertTrue(chips.waitForExistence(timeout: uiTimeout), "Нет переключателя «Вам может понравиться»")
    XCTAssertTrue(app.buttons["Фильмы"].exists, "Пустые чипы")
  }

  func testUprightPlayerOpensEpisodesAsASheet() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    openPlayer(app)
    tapControl("player.episodes.open", in: app)
    let panel = element("player.episodes", in: app)
    if !panel.waitForExistence(timeout: uiTimeout) {
      add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
      add(XCTAttachment(string: app.debugDescription))
    }
    XCTAssertTrue(panel.exists, "Серии не открылись")
    XCTAssertGreaterThan(panel.frame.minY, app.windows.firstMatch.frame.height * 0.3, "Серии не шторкой снизу")
  }

  func testRotateButtonTurnsThePlayer() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    openPlayer(app)
    tapControl("player.rotate", in: app)
    Thread.sleep(forTimeInterval: 1.5)
    let window = app.windows.firstMatch.frame
    if window.width <= window.height {
      add(XCTAttachment(screenshot: XCUIScreen.main.screenshot()))
      add(XCTAttachment(string: app.debugDescription))
    }
    XCTAssertGreaterThan(window.width, window.height, "Плеер не повернулся")
  }
}
