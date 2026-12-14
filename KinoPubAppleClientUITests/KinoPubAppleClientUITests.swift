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
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-searchLayout", "list", "-readOnlyAccount", "YES"] + extraArguments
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

  /// Dismisses an open menu without choosing: the system dismiss region if exposed, otherwise a tap on the
  /// navigation bar's empty middle (the open menu's dimming view takes that tap, nothing underneath gets it).
  private func tapNeutralArea(in app: XCUIApplication) {
    let region = app.otherElements["PopoverDismissRegion"].firstMatch
    if region.exists {
      region.tap()
    } else {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.07)).tap()
    }
  }

  /// Opens Main and returns the first fully loaded, on-screen poster of the catalog grid (scrolling past the header shelves).
  private func firstCatalogPoster(in app: XCUIApplication) throws -> XCUIElement {
    openTab("Главная", in: app)
    let posters = app.buttons.matching(identifier: "catalog.poster")
    guard posters.firstMatch.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Каталог «Главной» не загрузился за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    for _ in 0..<6 {
      if let poster = posters.allElementsBoundByIndex.first(where: { $0.isHittable }) {
        return poster
      }
      // The grid sits under "Continue watching" and the recommendations: drag the feed up a little.
      let window = app.windows.firstMatch
      window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.8))
        .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45)))
    }
    throw XCTSkip("Постер каталога так и не появился на экране")
  }

  /// List rows inside a sheet (the screen under the sheet stays in the tree, so only rows within the sheet's width count).
  private func sheetRows(under sheetBar: XCUIElement, in app: XCUIApplication) -> [XCUIElement] {
    let bar = sheetBar.frame
    guard let list = app.collectionViews.allElementsBoundByIndex.first(where: {
      $0.frame.minX >= bar.minX - 1 && $0.frame.maxX <= bar.maxX + 1
    }) else { return [] }
    return list.cells.buttons.matching(NSPredicate(format: "label != ''")).allElementsBoundByIndex
  }

  // MARK: Player helpers

  /// Opens the downloaded "Парки и зоны отдыха" episode from Downloads and returns the player.
  private func openDownloadedParksEpisode(in app: XCUIApplication) throws -> XCUIElement {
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
    return player
  }

  /// Shows the native transport controls if they are hidden.
  private func revealControls(player: XCUIElement, in app: XCUIApplication) {
    let slider = app.sliders["Current position"].firstMatch
    guard !(slider.exists && slider.isHittable) else { return }
    // Off-center: the middle of the video is the play / pause button.
    player.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)).tap()
  }

  /// Elapsed seconds and duration read from the native controls.
  private func readPlayerTimes(player: XCUIElement, in app: XCUIApplication) -> (elapsed: Double, duration: Double)? {
    let slider = app.sliders["Current position"].firstMatch
    let elapsed = app.staticTexts["Elapsed Time"].firstMatch
    let remaining = app.staticTexts["Remaining Time"].firstMatch
    _ = waitUntil(timeout: uiTimeout) {
      revealControls(player: player, in: app)
      return slider.exists && slider.isHittable && self.seconds(in: remaining.label) != nil
    }
    XCTAssertTrue(slider.isHittable, "Нет ползунка перемотки")
    guard let before = seconds(in: elapsed.label), let left = seconds(in: remaining.label), before + left > 0 else {
      return nil
    }
    return (Double(before), Double(before + left))
  }

  /// Drags the native position slider between two fractions of its width.
  private func scrub(player: XCUIElement, in app: XCUIApplication, from: Double, to: Double) {
    let slider = app.sliders["Current position"].firstMatch
    _ = waitUntil(timeout: uiTimeout) {
      revealControls(player: player, in: app)
      return slider.isHittable
    }
    let start = slider.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
    let end = slider.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
    start.press(forDuration: 0.3, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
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
    let player = try openDownloadedParksEpisode(in: app)
    guard let (before, duration) = readPlayerTimes(player: player, in: app) else {
      return XCTFail("Не удалось прочитать время плеера")
    }
    let startFraction = before / duration
    // Stay far from the end: reaching it could mark the episode watched or start the next one.
    let targetFraction = startFraction < 0.3 ? 0.45 : 0.15
    scrub(player: player, in: app, from: startFraction, to: targetFraction)

    let elapsed = app.staticTexts["Elapsed Time"].firstMatch
    let expected = targetFraction * duration
    let moved = waitUntil(timeout: 5) {
      guard let now = self.seconds(in: elapsed.label) else { return false }
      return abs(Double(now) - expected) < duration * 0.1
    }
    XCTAssertTrue(moved, "Время не изменилось после перемотки: было \(Int(before)) с, стало «\(elapsed.label)», ждали ~\(Int(expected)) с")

    // Put the position back so the owner's resume point stays where it was.
    scrub(player: player, in: app, from: targetFraction, to: startFraction)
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

  // MARK: - 8. Poster context menu (never chooses an action; the folder sheet is only looked at)

  func testPosterContextMenuAndBookmarkFolderSheet() throws {
    let app = launchApp()
    let poster = try firstCatalogPoster(in: app)

    let share = app.buttons["Поделиться"].firstMatch
    let open = app.buttons["Открыть"].firstMatch
    let addToBookmarks = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'В закладки'")).firstMatch

    poster.press(forDuration: 1.2)
    XCTAssertTrue(share.waitForExistence(timeout: uiTimeout), "Контекстное меню постера не открылось (нет «Поделиться»)")
    XCTAssertTrue(open.exists, "В меню постера нет «Открыть»")
    XCTAssertTrue(addToBookmarks.exists, "В меню постера нет «В закладки…»")

    // Dismiss without choosing anything.
    tapNeutralArea(in: app)
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !share.exists }, "Меню постера не закрылось")
    XCTAssertTrue(poster.exists, "Постер пропал после закрытия меню")

    // "Add to Bookmarks…": the folder sheet loads the real folders; no folder is tapped.
    poster.press(forDuration: 1.2)
    XCTAssertTrue(addToBookmarks.waitForExistence(timeout: uiTimeout), "Меню постера не открылось повторно")
    addToBookmarks.tap()

    let sheetBar = app.navigationBars["Папки закладок"]
    XCTAssertTrue(sheetBar.waitForExistence(timeout: uiTimeout), "Лист папок закладок не открылся")
    var rows: [XCUIElement] = []
    _ = waitUntil(timeout: networkTimeout) {
      rows = self.sheetRows(under: sheetBar, in: app)
      return !rows.isEmpty || app.staticTexts["Папок закладок пока нет"].exists || app.buttons["Повторить"].exists
    }
    let done = app.buttons["Готово"].firstMatch
    if rows.isEmpty {
      let reason = app.staticTexts["Папок закладок пока нет"].exists ? "у аккаунта нет папок" : "папки не загрузились (бэкенд 502/504?)"
      done.tap()
      throw XCTSkip("Лист папок пуст: \(reason)")
    }
    XCTAssertTrue(rows.allSatisfy { !$0.label.isEmpty }, "Строка папки без названия")
    done.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !sheetBar.exists }, "Лист папок не закрылся по «Готово»")
  }

  // MARK: - 9. Title page: the bookmark folder menu (looked at, never toggled)

  func testTitlePageBookmarkMenuListsFolders() throws {
    let app = launchApp()
    let poster = try firstCatalogPoster(in: app)
    poster.tap()

    let bookmarks = app.buttons["mediaItem.bookmarks"].firstMatch
    guard bookmarks.waitForExistence(timeout: networkTimeout),
          waitUntil(timeout: networkTimeout, { bookmarks.isEnabled }) else {
      throw XCTSkip("Папки закладок тайтла не загрузились за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    bookmarks.tap()

    let header = app.staticTexts["Папки закладок"].firstMatch
    let empty = app.staticTexts["Папок закладок пока нет"].firstMatch
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { header.exists || empty.exists }, "Меню папок не открылось")
    if empty.exists {
      tapNeutralArea(in: app)
      throw XCTSkip("У аккаунта нет папок закладок")
    }
    // Folder toggles are the menu's rows under its "Папки закладок" section header (the sidebar is a collection view too).
    let menu = app.collectionViews.containing(NSPredicate(format: "elementType == %lu AND label == %@",
                                                          XCUIElement.ElementType.staticText.rawValue, "Папки закладок")).firstMatch
    let folderRows = menu.buttons.matching(NSPredicate(format: "label != ''"))
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { folderRows.count > 0 }, "В меню нет ни одной папки")

    tapNeutralArea(in: app)
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !header.exists }, "Меню папок не закрылось")
    XCTAssertTrue(bookmarks.exists, "Страница тайтла пропала после закрытия меню")
  }

  // MARK: - 10. End of playback card

  /// Offline (`-simulateOffline YES`) on purpose: the downloaded file plays from disk, every watch-mark request fails
  /// locally, so reaching the end can neither mark the episode watched nor move the owner's resume point,
  /// and with a single downloaded episode there is no successor, so the end card is deterministic.
  func testEndOfPlaybackShowsEndCard() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    guard let (elapsed, duration) = readPlayerTimes(player: player, in: app) else {
      return XCTFail("Не удалось прочитать время плеера")
    }
    scrub(player: player, in: app, from: elapsed / duration, to: 0.995)

    let endTitle = app.staticTexts["Серия закончилась"].firstMatch
    let nextCancel = app.buttons["Отмена"].firstMatch
    var sawNextEpisodeCard = false
    let ended = waitUntil(timeout: 60) {
      if !sawNextEpisodeCard, nextCancel.exists, nextCancel.isHittable {
        // A successor became playable after all: cancel its card, the end card follows.
        sawNextEpisodeCard = true
        nextCancel.tap()
      }
      return endTitle.exists
    }
    XCTAssertTrue(ended, "Карточка «Серия закончилась» не появилась за 60 с")
    XCTAssertTrue(app.buttons["Смотреть снова"].exists, "На карточке нет «Смотреть снова»")
    let close = app.buttons["Закрыть"].firstMatch
    XCTAssertTrue(close.exists, "На карточке нет «Закрыть»")
    close.tap()

    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !player.exists }, "Плеер не закрылся по «Закрыть»")
    XCTAssertTrue(app.navigationBars["Загрузки"].waitForExistence(timeout: uiTimeout), "После «Закрыть» не вернулись в «Загрузки»")

    // Leave a sane resume state: reopen and put the position at ~15% (offline, so the server is not touched anyway).
    let again = try openDownloadedParksEpisode(in: app)
    if let (now, total) = readPlayerTimes(player: again, in: app) {
      scrub(player: again, in: app, from: now / total, to: 0.15)
    }
  }

  // MARK: - 11. Server-side catalog filters from launch arguments

  func testServerFiltersFromLaunchArguments() throws {
    let app = launchApp(["-searchGenre", "Комедия", "-searchYear", "2020-2029", "-searchCountry", "США"])
    openTab("Поиск", in: app)

    // Genre and country are given by title: they apply only after the facets load, then the catalog reloads.
    let summary = element("search.summary", in: app)
    let applied = waitUntil(timeout: networkTimeout) {
      summary.exists && summary.label.contains("Фильтров: 3") && summary.label.contains("Найдено")
    }
    guard applied else {
      throw XCTSkip("Каталог с тремя фильтрами не загрузился за \(Int(networkTimeout)) с: «\(summary.exists ? summary.label : "нет сводки")» (бэкенд 502/504?)")
    }
    let chip = app.buttons["filter.genre"].firstMatch
    XCTAssertNotEqual(chip.value as? String, "Любой", "Жанр «Комедия» не применился")

    let label = summary.label
    guard let match = label.firstMatch(of: /Найдено: (\d+)/), let count = Int(match.1) else {
      return XCTFail("Нет числа в сводке: «\(label)»")
    }
    XCTAssertGreaterThan(count, 0, "Сводка: «\(label)»")

    let firstResult = app.buttons.matching(identifier: "search.result").firstMatch
    guard firstResult.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Результаты не появились (бэкенд 502/504?)")
    }
    firstResult.tap()
    let primary = app.buttons["mediaItem.primary"].firstMatch
    guard primary.waitForExistence(timeout: networkTimeout), waitUntil(timeout: networkTimeout, { primary.isEnabled }) else {
      throw XCTSkip("Страница тайтла не загрузилась за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    let meta = element("mediaItem.meta", in: app)
    XCTAssertTrue(meta.waitForExistence(timeout: uiTimeout), "Нет строки с годом на странице тайтла")
    guard let yearMatch = meta.label.firstMatch(of: /\b(\d{4})\b/), let year = Int(yearMatch.1) else {
      return XCTFail("Нет года в «\(meta.label)»")
    }
    XCTAssertTrue((2020...2029).contains(year), "Год \(year) вне фильтра 2020–2029: «\(meta.label)»")
  }

  // MARK: - 12. Offline error toast is human readable

  func testOfflineRetryShowsHumanToast() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    openTab("Главная", in: app)

    let retry = app.buttons["Повторить"].firstMatch
    guard retry.waitForExistence(timeout: uiTimeout) else {
      throw XCTSkip("Экран ошибки «Главной» не появился офлайн")
    }
    let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Нет подключения'")).firstMatch
    XCTAssertTrue(message.exists, "Нет сообщения об отсутствии интернета на экране ошибки")

    // The failed screen already explains the problem, so "Retry" must not stack a second toast on it.
    retry.tap()
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "errorToast").firstMatch.waitForExistence(timeout: 2),
                   "Тост дублирует экран ошибки")
    for raw in ["NSURLErrorDomain", "Error Domain", "-1009", "URLError", "Code="] {
      XCTAssertFalse(message.label.contains(raw), "Экран ошибки показывает системный текст: «\(message.label)»")
    }
  }
}
