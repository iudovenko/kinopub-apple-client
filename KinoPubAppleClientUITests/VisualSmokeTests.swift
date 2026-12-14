//
//  VisualSmokeTests.swift
//  KinoPubAppleClientUITests
//
//  "Is something actually on screen" checks, in the light and the dark appearance.
//

import XCTest

@MainActor
final class VisualSmokeTests: KinoPubUITestCase {

  private func setAppearance(_ appearance: XCUIDevice.Appearance) {
    XCUIDevice.shared.appearance = appearance
  }

  override func tearDown() async throws {
    XCUIDevice.shared.appearance = .light
  }

  // MARK: Tabs

  private func checkEveryTabRendersContent(appearance: XCUIDevice.Appearance) throws {
    setAppearance(appearance)
    let app = launchApp()
    for tab in ["Главная", "Поиск", "Закладки", "Загрузки", "Профиль"] {
      openTab(tab, in: app)
      // A navigation bar title is the minimum a rendered tab has; then the whole content must not be flat.
      XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: uiTimeout), "\(tab): нет навигационной панели")
      Thread.sleep(forTimeInterval: 2)
      assertNotBlank(app.windows.firstMatch, name: "Вкладка «\(tab)»")
      attachScreenshot("tab-\(tab)-\(appearance == .dark ? "dark" : "light")", of: app)
    }
  }

  func testEveryTabRendersContentLight() throws { try checkEveryTabRendersContent(appearance: .light) }
  func testEveryTabRendersContentDark() throws { try checkEveryTabRendersContent(appearance: .dark) }

  // MARK: Title page

  func testTitlePagePrimaryButtonsVisible() throws {
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Поиск", in: app)
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: uiTimeout))
    field.tap()
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
    field.typeText("Тед")
    let result = app.buttons.matching(identifier: "search.result").firstMatch
    guard result.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Поиск не ответил (бэкенд?)") }
    result.tap()

    let primary = app.buttons["mediaItem.primary"].firstMatch
    guard primary.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Страница тайтла не загрузилась") }
    _ = waitUntil(timeout: networkTimeout) { primary.isEnabled }
    assertVisibleControl(primary, name: "Смотреть / Продолжить")
    let bookmarks = app.buttons["mediaItem.bookmarks"].firstMatch
    if bookmarks.waitForExistence(timeout: uiTimeout) { assertVisibleControl(bookmarks, name: "Закладки") }
    attachScreenshot("title-page", of: app)
  }

  // MARK: Player

  func testPlayerOverlayButtonsVisible() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    revealControls(player: player, in: app)
    let sleep = element("player.sleepTimer", in: app)
    XCTAssertTrue(sleep.waitForExistence(timeout: uiTimeout), "Нет кнопки таймера сна")
    assertVisibleControl(sleep, minContrast: 25, name: "Таймер сна")
    let back = app.buttons.matching(NSPredicate(format: "identifier == 'player.back' OR label == 'Назад'")).firstMatch
    if back.waitForExistence(timeout: 3) { assertVisibleControl(back, minContrast: 25, name: "Назад") }
    attachScreenshot("player-overlay", of: app)
  }
}
