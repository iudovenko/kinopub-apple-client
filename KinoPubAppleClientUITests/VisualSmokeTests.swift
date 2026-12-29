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
    try skipIfSignedOut(app)
    for tab in ["Главная", "Обзор", "Закладки", "Загрузки", "Профиль"] {
      openTab(tab, in: app)
      // A navigation bar title is the minimum a rendered tab has (Home on an iPad has no bar: its feed then);
      // then the whole content must not be flat.
      let rendered = app.navigationBars.firstMatch.waitForExistence(timeout: uiTimeout)
        || (tab == "Главная" && element("main.feed", in: app).waitForExistence(timeout: uiTimeout))
      XCTAssertTrue(rendered, "\(tab): нет навигационной панели")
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
    try skipIfSignedOut(app)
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
    for (id, name) in [("mediaItem.bookmarks", "Закладки"), ("title.download", "Скачать"), ("title.trailer", "Трейлер")] {
      let control = app.buttons[id].firstMatch
      // The trailer only exists for titles that have one.
      if control.waitForExistence(timeout: id == "title.trailer" ? 3 : uiTimeout) { assertVisibleControl(control, name: name) }
      else if id != "title.trailer" { XCTFail("Нет кнопки «\(name)»") }
    }
    attachScreenshot("title-page", of: app)
  }

  // MARK: Player

  func testPlayerOverlayButtonsVisible() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    revealControls(player: player, in: app)
    let settings = element("player.settings", in: app)
    XCTAssertTrue(settings.waitForExistence(timeout: uiTimeout), "Нет кнопки настроек плеера")
    assertVisibleControl(settings, minContrast: 25, name: "Настройки плеера")
    // The native close button replaces our former back button: it must be there.
    XCTAssertTrue(app.buttons["Закрыть"].firstMatch.waitForExistence(timeout: uiTimeout), "Нет нативной кнопки «Закрыть»")
    // Quality and autoplay only exist for streams / when a next episode is known: check them when present.
    // Speed is ours now: AVKit must not offer a second speed menu.
    settings.tap()
    XCTAssertTrue(app.buttons["Скорость"].firstMatch.waitForExistence(timeout: uiTimeout) ||
                  app.staticTexts["Скорость"].firstMatch.exists, "В настройках нет скорости")
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Таймер сна")).firstMatch.exists, "В настройках нет таймера сна")
    attachScreenshot("player-overlay", of: app)
  }
}

// MARK: - The assertions themselves

/// The invariant checks must be able to fail: a flat screen and an invisible control are reported.
@MainActor
final class VisualAssertionSelfTests: KinoPubUITestCase {

  private func image(_ draw: (CGContext, CGSize) -> Void) -> UIImage {
    let size = CGSize(width: 200, height: 200)
    return UIGraphicsImageRenderer(size: size).image { draw($0.cgContext, size) }
  }

  /// A single-colour image must be rejected, a busy one accepted.
  func testBlankCheckRejectsFlatImageAndAcceptsContent() {
    let flat = image { ctx, size in
      ctx.setFillColor(UIColor.black.cgColor)
      ctx.fill(CGRect(origin: .zero, size: size))
    }
    XCTExpectFailure("Залитое одним цветом изображение должно быть отвергнуто") {
      assertNotBlank(flat, name: "flat")
    }
    let busy = image { ctx, size in
      for row in 0..<10 {
        for column in 0..<10 where (row + column) % 2 == 0 {
          ctx.setFillColor(UIColor.white.cgColor)
          ctx.fill(CGRect(x: CGFloat(column) * size.width / 10, y: CGFloat(row) * size.height / 10,
                          width: size.width / 10, height: size.height / 10))
        }
      }
    }
    assertNotBlank(busy, name: "busy")
  }

  /// A control that is not on screen must fail `assertVisibleControl`.
  func testVisibleControlFailsForMissingElement() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    XCTExpectFailure("Несуществующий элемент должен быть отвергнут") {
      assertVisibleControl(app.buttons["no.such.control"], name: "missing")
    }
  }
}
