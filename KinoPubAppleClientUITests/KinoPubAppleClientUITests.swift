//
//  KinoPubAppleClientUITests.swift
//  KinoPubAppleClientUITests
//
//  End-to-end checks with real gestures on an iPad simulator that is already signed in.
//  Every test is read-only: it never logs out, deletes downloads, marks items watched or toggles bookmarks.
//

import XCTest

@MainActor
final class KinoPubAppleClientUITests: XCTestCase {

  /// How long to wait for content that comes from the (sometimes flaky) kino.pub backend.
  private let networkTimeout: TimeInterval = 30
  private let uiTimeout: TimeInterval = 10

  override func setUp() async throws {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .landscapeLeft
  }

  // MARK: - Helpers

  private func launchApp(_ extraArguments: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-searchLayout", "list"] + extraArguments
    app.launch()
    return app
  }

  /// Sidebar cell on a landscape iPad, tab bar button otherwise.
  private func openTab(_ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let cell = app.cells[title].firstMatch
    if cell.waitForExistence(timeout: uiTimeout) {
      cell.tap()
      return
    }
    let button = app.buttons[title].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: uiTimeout), "Нет вкладки «\(title)»", file: file, line: line)
    button.tap()
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[identifier].firstMatch
  }

  private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if condition() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
    return condition()
  }

  /// "Прошло 03:17" / "Осталось: −18:15" -> seconds.
  private func seconds(in label: String) -> Int? {
    let groups = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    guard !groups.isEmpty else { return nil }
    return groups.reduce(0) { $0 * 60 + $1 }
  }

  // MARK: - 1. Launch smoke

  func testLaunchShowsEveryTab() throws {
    let app = launchApp()
    // The Main title is the selected content type ("Фильмы", ...), so any titled navigation bar will do.
    openTab("Главная", in: app)
    let titledBar = app.navigationBars.matching(NSPredicate(format: "identifier != ''")).firstMatch
    XCTAssertTrue(titledBar.waitForExistence(timeout: uiTimeout), "Главная: нет заголовка")

    for title in ["Поиск", "Профиль", "Закладки", "Загрузки"] {
      openTab(title, in: app)
      XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: uiTimeout), "\(title): нет заголовка")
    }
  }

  // MARK: - 2. Search with real typing

  func testSearchTypingOpensTitlePage() throws {
    // `-searchSort relevance`: a default filter that is not persisted, so a remembered filter cannot narrow the results.
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Поиск", in: app)

    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: uiTimeout), "Нет поля поиска")
    field.tap()
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
    field.typeText("Тед")

    let firstResult = app.buttons.matching(identifier: "search.result").firstMatch
    guard firstResult.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Результаты поиска не загрузились за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    XCTAssertTrue(element("search.summary", in: app).label.hasPrefix("Найдено"))

    firstResult.tap()
    let primary = app.buttons["mediaItem.primary"].firstMatch
    guard primary.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Страница тайтла не загрузилась за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    // While the title loads the button is a disabled placeholder with the same label.
    _ = waitUntil(timeout: networkTimeout) { primary.isEnabled }
    XCTAssertTrue(primary.label.hasPrefix("Смотреть") || primary.label.hasPrefix("Продолжить"),
                  "Неожиданная подпись основной кнопки: \(primary.label)")
  }

  // MARK: - 3. Search filter chip

  func testGenreChipFiltersCatalog() throws {
    // `-searchSort relevance` keeps the default filter but turns off its persistence,
    // so the genre picked here is not remembered for the owner or for the next test.
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Поиск", in: app)

    let chip = app.buttons["filter.genre"].firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: uiTimeout), "Нет чипа «Жанр»")
    XCTAssertEqual(chip.value as? String, "Любой", "Фильтр по жанру уже выбран до начала теста")
    chip.tap()

    let sheetBar = app.navigationBars["Жанры"]
    XCTAssertTrue(sheetBar.waitForExistence(timeout: uiTimeout), "Список жанров не открылся")
    // Genres come from the backend; the sheet shows a spinner until they arrive.
    // The screen under the sheet stays in the tree, so only rows inside the sheet's width count.
    func unselectedRow(excluding taken: [String]) -> XCUIElement? {
      let bar = sheetBar.frame
      guard let list = app.collectionViews.allElementsBoundByIndex.first(where: {
        $0.frame.minX >= bar.minX - 1 && $0.frame.maxX <= bar.maxX + 1
      }) else { return nil }
      let row = list.cells.buttons.matching(NSPredicate(format: "selected == NO AND label != '' AND NOT (label IN %@)", taken)).firstMatch
      return row.exists ? row : nil
    }
    var first: XCUIElement?
    _ = waitUntil(timeout: networkTimeout) {
      first = unselectedRow(excluding: [])
      return first != nil
    }
    guard let first else {
      app.buttons["Готово"].firstMatch.tap()
      throw XCTSkip("Жанры не загрузились за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    let firstTitle = first.label
    first.tap()

    // Multi-select: the sheet stays open after the first pick, the row gets its checkmark.
    XCTAssertTrue(sheetBar.waitForExistence(timeout: 2), "Список жанров закрылся после первого выбора")
    var second: XCUIElement?
    _ = waitUntil(timeout: uiTimeout) {
      second = unselectedRow(excluding: [firstTitle])
      return second != nil
    }
    guard let second else { return XCTFail("Нет второго жанра для выбора") }
    let secondTitle = second.label
    second.tap()
    XCTAssertTrue(sheetBar.exists, "Список жанров закрылся после второго выбора")
    XCTAssertEqual(chip.value as? String, "Любой", "Выбор применился до «Готово»")

    app.buttons["Готово"].firstMatch.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !sheetBar.exists }, "Список жанров не закрылся по «Готово»")

    // "Comedy +1": the first of the two in the catalog's genre order, plus one more.
    let expected = ["\(firstTitle) +1", "\(secondTitle) +1"]
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { expected.contains(chip.value as? String ?? "") },
                  "Чип не показывает оба жанра «\(firstTitle)», «\(secondTitle)»: \(String(describing: chip.value))")

    let summary = element("search.summary", in: app)
    guard summary.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Каталог по жанру не загрузился за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    XCTAssertTrue(summary.label.hasPrefix("Найдено"), "Сводка: \(summary.label)")
  }

  // MARK: - 4. Main: the "Continue watching" strip scrolls away

  func testContinueWatchingScrollsAway() throws {
    let app = launchApp()
    openTab("Главная", in: app)

    let stripTitle = app.staticTexts["continueWatching.title"].firstMatch
    guard stripTitle.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("«Продолжить просмотр» не загрузилось за \(Int(networkTimeout)) с (бэкенд 502/504 или пустая история)")
    }
    XCTAssertTrue(stripTitle.isHittable)

    let scroll = app.scrollViews.containing(.staticText, identifier: "continueWatching.title").firstMatch
    // Drag below the horizontal strip so the vertical feed scrolls, not the cards.
    let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.85))
    let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.2))
    start.press(forDuration: 0.05, thenDragTo: end)

    XCTAssertTrue(waitUntil(timeout: 5) { !stripTitle.exists || !stripTitle.isHittable },
                  "«Продолжить просмотр» осталось на экране после прокрутки")
  }

  // MARK: - 5. Downloads: play a local file and scrub

  func testDownloadedEpisodePlaysAndScrubs() throws {
    let app = launchApp()
    openTab("Загрузки", in: app)

    let row = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label CONTAINS %@",
                                               ["downloads.single", "downloads.episode"], "Парки и зоны отдыха")).firstMatch
    if !row.waitForExistence(timeout: uiTimeout) {
      // An episode can also be grouped under its show: expand the group first.
      let show = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'downloads.show' AND label CONTAINS %@",
                                                                      "Парки и зоны отдыха")).firstMatch
      guard show.waitForExistence(timeout: 3) else {
        throw XCTSkip("Нет загрузки «Парки и зоны отдыха»")
      }
      show.tap()
      XCTAssertTrue(row.waitForExistence(timeout: uiTimeout), "Серия не появилась в раскрытой группе")
    }
    row.tap()

    let player = element("player.container", in: app)
    XCTAssertTrue(player.waitForExistence(timeout: uiTimeout), "Плеер не открылся")

    let slider = app.sliders["Current position"].firstMatch
    let elapsed = app.staticTexts["Elapsed Time"].firstMatch
    let remaining = app.staticTexts["Remaining Time"].firstMatch
    func revealControls() {
      guard !(slider.exists && slider.isHittable) else { return }
      // Off-center: the middle of the video is the play / pause button.
      player.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)).tap()
    }
    _ = waitUntil(timeout: uiTimeout) {
      revealControls()
      return slider.exists && slider.isHittable && self.seconds(in: remaining.label) != nil
    }
    XCTAssertTrue(slider.isHittable, "Нет ползунка перемотки")

    guard let before = seconds(in: elapsed.label), let left = seconds(in: remaining.label), before + left > 0 else {
      return XCTFail("Не удалось прочитать время: «\(elapsed.label)» / «\(remaining.label)»")
    }
    let duration = Double(before + left)
    let startFraction = Double(before) / duration
    // Stay far from the end: reaching it could mark the episode watched or start the next one.
    let targetFraction = startFraction < 0.3 ? 0.45 : 0.15

    func drag(from: Double, to: Double) {
      revealControls()
      let start = slider.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
      let end = slider.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
      start.press(forDuration: 0.3, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }
    drag(from: startFraction, to: targetFraction)

    let expected = targetFraction * duration
    let moved = waitUntil(timeout: 5) {
      guard let now = self.seconds(in: elapsed.label) else { return false }
      return abs(Double(now) - expected) < duration * 0.1
    }
    XCTAssertTrue(moved, "Время не изменилось после перемотки: было \(before) с, стало «\(elapsed.label)», ждали ~\(Int(expected)) с")

    // Put the position back so the owner's resume point stays where it was.
    drag(from: targetFraction, to: startFraction)
  }

  // MARK: - 6. Downloads: swipe reveals "Удалить" (never confirmed)

  func testSwipeRevealsDeleteActionOnly() throws {
    let app = launchApp()
    openTab("Загрузки", in: app)

    let rowButton = app.buttons.matching(NSPredicate(format: "identifier IN %@",
                                                     ["downloads.single", "downloads.episode"])).firstMatch
    guard rowButton.waitForExistence(timeout: uiTimeout) else {
      throw XCTSkip("Нет ни одной готовой загрузки (группы сериалов не трогаем: их действие удаляет все серии)")
    }
    let rowLabel = rowButton.label
    let deleteAction = app.buttons["Удалить"].firstMatch
    let confirmTitle = app.staticTexts["Удалить загрузку?"].firstMatch

    // A short drag, not swipeLeft(): a full swipe would fire the action straight away.
    let start = rowButton.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    let end = rowButton.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)

    XCTAssertTrue(deleteAction.waitForExistence(timeout: uiTimeout), "Действие «Удалить» не появилось")
    XCTAssertFalse(confirmTitle.exists, "Свайп сразу открыл подтверждение удаления")

    // Swipe back to close the action without touching it.
    let back = rowButton.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
    back.press(forDuration: 0.05, thenDragTo: rowButton.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))

    XCTAssertTrue(waitUntil(timeout: 5) { !deleteAction.exists || !deleteAction.isHittable }, "«Удалить» не скрылось")
    XCTAssertFalse(confirmTitle.exists)
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", rowLabel)).firstMatch.exists, "Строка загрузки пропала")
  }

  // MARK: - 7. Offline launch

  func testOfflineLaunchShowsBanner() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let banner = element("offlineBanner", in: app)
    XCTAssertTrue(banner.waitForExistence(timeout: uiTimeout), "Нет плашки «нет интернета»")
    XCTAssertTrue(banner.label.hasPrefix("Нет интернета"), "Плашка: \(banner.label)")
  }
}
