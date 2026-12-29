//
//  ApiFeatureTests.swift
//  KinoPubAppleClientUITests
//
//  TV tab, "Буду смотреть" and readable audio labels. Always read-only: `launchApp` passes `-readOnlyAccount YES`.
//

import XCTest

@MainActor
final class ApiFeatureTests: KinoPubUITestCase {

  private func openSeriesPage(in app: XCUIApplication, query: String = "Парки и зона") throws {
    try skipIfSignedOut(app)
    openTab("Поиск", in: app)
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: uiTimeout))
    field.tap()
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
    field.typeText(query)
    let result = app.buttons.matching(identifier: "search.result").firstMatch
    guard result.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Поиск не ответил (бэкенд?)") }
    result.tap()
  }

  // MARK: TV

  func testTVTabFiltersAndOpensLivePlayer() throws {
    let app = launchApp(["-showTVTab", "YES"])
    try skipIfSignedOut(app)
    openTab("ТВ", in: app)
    let channels = app.buttons.matching(identifier: "tv.channel")
    guard channels.firstMatch.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Каналы не загрузились (бэкенд?)") }
    attachScreenshot("tv-grid", of: app)

    let first = channels.firstMatch.label
    let word = String(first.split(separator: " ").first ?? Substring(first))
    let search = app.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: uiTimeout))
    search.tap()
    search.typeText(word)
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { channels.count > 0 }, "Поиск «\(word)» ничего не нашёл")
    for index in 0..<min(channels.count, 6) {
      XCTAssertTrue(channels.element(boundBy: index).label.localizedCaseInsensitiveContains(word), "Лишний канал в выдаче «\(word)»")
    }

    channels.firstMatch.tap()
    let player = element("tv.player", in: app)
    XCTAssertTrue(player.waitForExistence(timeout: uiTimeout), "Плеер ТВ не открылся")
    Thread.sleep(forTimeInterval: 4)
    // The native controls fade out: a tap on the video brings back the close button.
    let close = app.buttons["Закрыть"].firstMatch
    if !close.exists { player.tap() }
    XCTAssertTrue(close.waitForExistence(timeout: uiTimeout), "Нет нативной кнопки «Закрыть» в плеере ТВ")
    attachScreenshot("tv-live-player", of: app)
    close.tap()
    XCTAssertTrue(waitUntil(timeout: 15) { !player.exists }, "Плеер ТВ не закрылся нативным крестиком")
    XCTAssertTrue(channels.firstMatch.waitForExistence(timeout: uiTimeout), "После закрытия плеера нет списка каналов")
  }

  func testTVTabOfflineShowsErrorState() throws {
    let app = launchApp(["-simulateOffline", "YES", "-showTVTab", "YES"])
    try skipIfSignedOut(app)
    openTab("ТВ", in: app)
    XCTAssertTrue(element("tv.error", in: app).waitForExistence(timeout: uiTimeout), "Нет экрана ошибки на вкладке ТВ")
    XCTAssertEqual(app.buttons.matching(identifier: "tv.channel").count, 0)
  }

  // MARK: Watchlist

  func testTitlePageWatchlistTogglesLocally() throws {
    let app = launchApp()
    try openSeriesPage(in: app)
    // «Буду смотреть» is a checkmark item of the «···» menu; the menu closes after a pick.
    let more = app.buttons["title.more"].firstMatch
    guard more.waitForExistence(timeout: networkTimeout), waitUntil(timeout: networkTimeout, { more.isEnabled }) else {
      throw XCTSkip("Нет кнопки «···» (бэкенд?)")
    }
    func state() -> String? {
      more.tap()
      let item = app.buttons["Буду смотреть"].firstMatch
      guard item.waitForExistence(timeout: uiTimeout) else { return nil }
      return "\(item.isSelected)/\(item.value as? String ?? "")"
    }
    guard let original = state() else { throw XCTSkip("Нет «Буду смотреть» (не сериал?)") }
    attachScreenshot("title-watchlist", of: app)
    app.buttons["Буду смотреть"].firstMatch.tap()
    var changed: String?
    _ = waitUntil(timeout: uiTimeout) {
      changed = state()
      if changed == original { app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap() }
      return changed != original
    }
    XCTAssertNotEqual(changed, original, "Состояние «Буду смотреть» не изменилось")
    app.buttons["Буду смотреть"].firstMatch.tap()
    XCTAssertEqual(state(), original, "Состояние не вернулось")
    app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
  }

  // MARK: Audio labels

  func testDownloadSheetShowsReadableAudioLabels() throws {
    let app = launchApp()
    try openSeriesPage(in: app)
    let download = app.buttons["title.download"].firstMatch
    guard download.waitForExistence(timeout: networkTimeout), waitUntil(timeout: networkTimeout, { download.isEnabled }) else {
      throw XCTSkip("Страница тайтла не загрузилась")
    }
    download.tap()
    let rows = app.buttons.matching(identifier: "download.audioRow")
    guard rows.firstMatch.waitForExistence(timeout: networkTimeout) else {
      tapNeutralArea(in: app)
      throw XCTSkip("Лист загрузки не показал дорожки (поток не открылся?)")
    }
    attachScreenshot("download-audio-labels", of: app)
    let labels = (0..<rows.count).map { rows.element(boundBy: $0).label }
    XCTAssertTrue(labels.contains { $0.contains(" · ") || $0.contains("(") }, "Подписи дорожек не расшифрованы: \(labels)")
    tapNeutralArea(in: app)
  }
}
