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

  /// «Все ›»: the segment, «Фильтр» and the posters stay inside the screen (on a 402 pt phone the row was wider and
  /// cut the grid on both sides).
  func testSeeAllListFitsTheScreen() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(["-seedFixtures", "YES", "-readOnlyAccount", "YES"])
    let all = element("main.shelf.hot.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›»")
    all.tap()
    let filter = element("shelfList.filter", in: app)
    XCTAssertTrue(filter.waitForExistence(timeout: uiTimeout), "Нет «Фильтр»")
    Thread.sleep(forTimeInterval: 2)
    let screen = app.windows.firstMatch.frame
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "phone-see-all"
    shot.lifetime = .keepAlways
    add(shot)
    for id in ["shelfList.sort.popular", "shelfList.sort.hot", "shelfList.filter"] {
      let frame = element(id, in: app).frame
      XCTAssertGreaterThanOrEqual(frame.minX, screen.minX, "\(id) уходит за левый край")
      XCTAssertLessThanOrEqual(frame.maxX, screen.maxX, "\(id) уходит за правый край")
    }
    // The poster cards: the big buttons under the header.
    let cards = app.buttons.allElementsBoundByIndex.map(\.frame)
      .filter { $0.width > 60 && $0.height > 100 && $0.minY > filter.frame.maxY && $0.minY < screen.maxY }
    // The list loads from the account (no fixture catalog): with the session expired it ends on the sign-in screen.
    if cards.isEmpty { try skipIfSignedOut(app) }
    XCTAssertFalse(cards.isEmpty, "Нет постеров в списке")
    for frame in cards {
      XCTAssertGreaterThanOrEqual(frame.minX, screen.minX, "Постер обрезан слева: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, screen.maxX, "Постер обрезан справа: \(frame)")
    }
  }

  /// Discover opens with the first shelf's title under the kinds bar, not behind it (on an iPhone Duo the bar
  /// covered «Новинки»).
  func testDiscoverFirstShelfStartsBelowTheKindsBar() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(["-seedFixtures", "YES", "-readOnlyAccount", "YES"])
    openTab("Обзор", in: app)
    let filters = element("discover.filters", in: app)
    // Reads the account (no fixture catalog): with the session expired the sign-in screen comes up instead.
    if !filters.waitForExistence(timeout: uiTimeout) { try skipIfSignedOut(app) }
    XCTAssertTrue(filters.exists, "Нет полосы «Всё / Фильмы / …»")
    let title = app.staticTexts["Новинки"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: uiTimeout), "Нет полки «Новинки»")
    Thread.sleep(forTimeInterval: 1.5)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "phone-discover-start"
    shot.lifetime = .keepAlways; add(shot)
    XCTAssertGreaterThanOrEqual(title.frame.minY, filters.frame.maxY,
                                "«Новинки» под полосой видов: \(title.frame) / \(filters.frame)")
  }

  /// The same on the real account from a cold cache (the shelves arrive late, the bar may settle after them):
  /// checked as soon as «Новинки» shows and again once things settle. Skips on a simulator that is not signed in.
  func testDiscoverFirstShelfStartsBelowTheKindsBarLive() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(["-clearSnapshots", "YES", "-readOnlyAccount", "YES"])
    try skipIfSignedOut(app)
    openTab("Обзор", in: app)
    let filters = element("discover.filters", in: app)
    let title = app.staticTexts["Новинки"].firstMatch
    if !title.waitForExistence(timeout: networkTimeout) {
      // An expired session brings the sign-in screen up only after the first request, later than skipIfSignedOut.
      try skipIfSignedOut(app)
      XCTFail("Нет полки «Новинки»"); return
    }
    for (moment, pause) in [("early", 0.0), ("settled", 3.0)] {
      Thread.sleep(forTimeInterval: pause)
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "discover-live-\(moment)"
      shot.lifetime = .keepAlways; add(shot)
      XCTAssertGreaterThanOrEqual(title.frame.minY, filters.frame.maxY - 1,
                                  "\(moment): «Новинки» под полосой видов: \(title.frame) / \(filters.frame)")
    }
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
