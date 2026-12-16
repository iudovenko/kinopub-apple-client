//
//  KinoPubAppleClientUITests.swift
//  KinoPubAppleClientUITests
//
//  End-to-end checks with real gestures on an iPad simulator that is already signed in.
//  Every test is read-only: it never logs out, deletes downloads, marks items watched or toggles bookmarks.
//

import XCTest

@MainActor
final class KinoPubAppleClientUITests: KinoPubUITestCase {

  // MARK: - 1. Launch smoke

  func testLaunchShowsEveryTab() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    // An iPad's Home has no bar (its first line is «Продолжить»); the dice is there either way.
    XCTAssertTrue(app.buttons["main.tonight"].waitForExistence(timeout: uiTimeout), "Главная не открылась")

    for title in ["Обзор", "Профиль", "Закладки", "Загрузки"] {
      openTab(title, in: app)
      try skipIfSignedOut(app) // signed out, the account tabs show the sign-in screen instead
      XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: uiTimeout), "\(title): нет заголовка")
    }
  }

  /// TV is hidden by default (Profile has a switch); Discover is a regular tab with the search field in it.
  func testTVTabHiddenAndDiscoverTabPresent() throws {
    let app = launchApp(["-searchSort", "relevance"]) // a clean filter: the tab remembers the last one
    openTab("Обзор", in: app)
    // Landscape shows the field; portrait folds it into a magnifier button at the top right.
    let search = app.searchFields.firstMatch
    let loupe = app.buttons.matching(NSPredicate(format: "label == 'Поиск' OR label == 'Search'")).firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: uiTimeout) || loupe.waitForExistence(timeout: 3), "В «Обзоре» нет поиска")
    XCTAssertFalse(app.buttons["ТВ"].exists || app.cells["ТВ"].exists, "Вкладка «ТВ» видна по умолчанию")
  }

  /// «New episodes» can be switched off in Profile (and back on): off means the shelf is not on Home at all.
  /// Only an app setting changes, nothing in the account.
  func testNewEpisodesShelfCanBeSwitchedOffInProfile() throws {
    let app = launchApp()
    openTab("Профиль", in: app)
    let toggle = app.switches["profile.showNewEpisodes"]
    if !toggle.waitForExistence(timeout: uiTimeout) { scrollMainUntilExists(toggle, in: app) }
    XCTAssertTrue(toggle.exists, "В Профиле нет переключателя «Новые серии»")
    defer {
      // Leave the setting on, its default (the switch lives in Profile, the test may be on Home by now). Restoring
      // "what it was" kept a shelf switched off by an earlier failed run off for good.
      openTab("Профиль", in: app)
      if toggle.waitForExistence(timeout: uiTimeout), (toggle.value as? String) != "1" { flip(toggle) }
    }
    if (toggle.value as? String) == "1" { flip(toggle) }
    XCTAssertEqual(toggle.value as? String, "0")
    openTab("Главная", in: app)
    Thread.sleep(forTimeInterval: 3)
    XCTAssertFalse(element("main.newEpisodes", in: app).exists, "Полка «Новые серии» видна при выключенном переключателе")
      }

  /// The long-press menu of a card offers hiding the series and hiding the whole shelf.
  func testNewEpisodesLongPressMenuOffersHideActions() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let card = element("main.newEpisodes.card", in: app)
    guard card.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Нет карточек «Новые серии» (бэкенд или нет новых серий)") }
    card.press(forDuration: 1.2)
    XCTAssertTrue(element("newEpisodes.hide", in: app).waitForExistence(timeout: uiTimeout), "В меню карточки нет «Больше не показывать»")
    XCTAssertTrue(element("newEpisodes.hideShelf", in: app).exists, "В меню карточки нет «Скрыть «Новые серии»»")
    app.tap() // closes the menu without choosing anything
  }

  /// A tap in the middle of a Form row hits the label; the switch itself is at the trailing edge.
  private func flip(_ toggle: XCUIElement) {
    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
  }

  @discardableResult
  private func scrollMainUntilExists(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) -> Bool {
    var swipes = 0
    while !element.exists && swipes < maxSwipes { app.swipeUp(); swipes += 1 }
    return element.exists
  }

  /// «All ›» in a shelf header opens the full paged list of that shelf, with a Movies / Series switch.
  func testShelfSeeAllOpensTheFullList() throws {
    let app = launchApp(["-searchSort", "relevance"])
    let all = element("main.shelf.hot.all", in: app)
    guard all.waitForExistence(timeout: networkTimeout) || scrollMainUntilExists(all, in: app, maxSwipes: 12) else {
      throw XCTSkip("Полка «Сейчас смотрят» не загрузилась (бэкенд или вход)")
    }
    all.tap()
    XCTAssertTrue(element("shelfList.hot", in: app).waitForExistence(timeout: uiTimeout), "«Все ›» не открыл список")
    XCTAssertTrue(element("shelfList.type", in: app).exists, "В списке нет переключателя Фильмы / Сериалы")
  }

  /// Discover opens at «Всё»; a type segment opens that catalog and «Всё» brings the feed back.
  func testDiscoverCollectionsAndTypeTiles() throws {
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Обзор", in: app)
    // The segments are the first thing on the screen and need no network.
    let all = element("discover.type.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Всё» на первом экране «Обзора»")
    XCTAssertTrue(all.isSelected, "«Обзор» открылся не на «Всё»")
    let series = element("discover.type.serial", in: app)
    series.tap()
    let catalog = [element("search.result", in: app), element("search.error", in: app), element("search.summary", in: app)]
    XCTAssertTrue(waitUntil(timeout: networkTimeout) { catalog.contains { $0.exists } }, "«Сериалы» не открыли каталог")
    XCTAssertTrue(series.isSelected)
    all.tap()
    let feed = [element("discover.collections", in: app), element("discover.shelf.fresh", in: app),
                element("discover.shelf.fresh.loading", in: app), element("discover.shelf.fresh.error", in: app)]
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { feed.contains { $0.exists } }, "«Всё» не вернуло ленту")
  }

  /// «Новинки» / «Популярное» / «Сейчас смотрят» ask the API per type (it answers 400 without one): they must show.
  func testDiscoverItemShelvesLoad() throws {
    let app = launchApp(["-searchSort", "relevance"]) // a clean filter: the tab remembers the last one
    openTab("Обзор", in: app)
    var seen = 0
    for id in ["discover.shelf.fresh", "discover.shelf.popular"] {
      let shelf = element(id, in: app)
      if shelf.waitForExistence(timeout: 20) || scrollMainUntil(shelf, in: app, maxSwipes: 12) { seen += 1 }
    }
    // On 2026-12-14 the server answered these lists (and genres) with 401 for the simulator's token: no shelf at all
    // is the server, one of the two missing is a bug.
    if seen == 0 { throw XCTSkip("Сервер не отдал полки «Новинки»/«Популярное» (401 или недоступен)") }
    XCTAssertEqual(seen, 2, "Показалась только одна из полок «Новинки» / «Популярное»")
  }

  /// The Discover shelves are saved: after one online run the collections are there again within seconds on the
  /// next launch, before the slow server could have answered.
  func testDiscoverCollectionsShownFromSnapshotOnRelaunch() throws {
    var app = launchApp(["-clearSnapshots", "YES", "-searchSort", "relevance"])
    openTab("Обзор", in: app)
    var shelf = element("discover.collections", in: app)
    guard shelf.waitForExistence(timeout: networkTimeout) || scrollMainUntil(shelf, in: app) else {
      throw XCTSkip("Подборки не загрузились (бэкенд недоступен)")
    }
    Thread.sleep(forTimeInterval: 3)

    app.terminate()
    app = launchApp(["-searchSort", "relevance"])
    openTab("Обзор", in: app)
    shelf = element("discover.collections", in: app)
    XCTAssertTrue(shelf.waitForExistence(timeout: 4) || scrollMainUntil(shelf, in: app, maxSwipes: 4), "Подборки не показались из снимка в первые секунды")
  }

  // MARK: - 2. Search with real typing

  func testSearchTypingOpensTitlePage() throws {
    // `-searchSort relevance`: a default filter that is not persisted, so a remembered filter cannot narrow the results.
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Обзор", in: app)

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
    openTab("Обзор", in: app)

    // The criteria are in the «Фильтры» sheet; on «Всё» a criterion picked there opens Movies.
    let filters = element("discover.filters", in: app)
    XCTAssertTrue(filters.waitForExistence(timeout: uiTimeout), "Нет кнопки «Фильтры»")
    filters.tap()
    let chip = app.buttons["filter.genre"].firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: uiTimeout), "Нет строки «Жанр» в фильтрах")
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
      sheetBar.buttons["Готово"].firstMatch.tap()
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
    // The genre list covers the «Жанр» row while it is open, so its value is checked after «Готово».

    sheetBar.buttons["Готово"].firstMatch.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !sheetBar.exists }, "Список жанров не закрылся по «Готово»")

    // "Comedy +1": the first of the two in the catalog's genre order, plus one more.
    let expected = ["\(firstTitle) +1", "\(secondTitle) +1"]
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { expected.contains(chip.value as? String ?? "") },
                  "Чип не показывает оба жанра «\(firstTitle)», «\(secondTitle)»: \(String(describing: chip.value))")
    XCTAssertTrue(element("discover.type.movie", in: app).isSelected, "Фильтр из «Всё» не открыл «Фильмы»")
    app.buttons["filter.done"].firstMatch.tap()

    let summary = element("search.summary", in: app)
    guard summary.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Каталог по жанру не загрузился за \(Int(networkTimeout)) с (бэкенд 502/504?)")
    }
    XCTAssertNotNil(Self.catalogCount(summary.label), "Сводка: \(summary.label)")
  }

  /// «32 670 фильмов» / «5 тайтлов» in the catalog, «Найдено: 12» in search results.
  static func catalogCount(_ label: String) -> Int? {
    if let match = label.firstMatch(of: /Найдено: ([\d\s\u{00A0}\u{202F}]+)/) {
      return Int(match.1.filter(\.isNumber))
    }
    if let match = label.firstMatch(of: /([\d\u{00A0}\u{202F} ]+) (фильм|сериал|тайтл)/) {
      return Int(match.1.filter(\.isNumber))
    }
    return nil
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

    // Under the clear iOS 26 bar an element scrolled off the top still reads as hittable: check where it is.
    let top = app.windows.firstMatch.frame.minY + 100
    XCTAssertTrue(waitUntil(timeout: 5) { !stripTitle.exists || !stripTitle.isHittable || stripTitle.frame.maxY < top },
                  "«Продолжить просмотр» осталось на экране после прокрутки")
  }

  /// A "Continue watching" card starts the episode itself instead of opening the title page.
  func testContinueCardStartsPlayback() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let card = app.descendants(matching: .any).matching(identifier: "continueWatching.card").firstMatch
    guard card.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("«Продолжить просмотр» не загрузилось (бэкенд 502/504 или пустая история)")
    }
    card.tap()
    let player = element("player.container", in: app)
    XCTAssertTrue(player.waitForExistence(timeout: networkTimeout), "Плеер не открылся с карточки «Продолжить»")
  }

  /// Movies merged in from `/watching/movies` must not duplicate history cards, and the strip stays capped.
  /// Read-only: only GET requests; the account's started movie «Одиссея» is also in history, so it must show once.
  func testContinueStripHasNoDuplicateTitles() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    guard cards.firstMatch.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("«Продолжить просмотр» не загрузилось (бэкенд 502/504 или пустая история)")
    }
    // The movie merge arrives after the history row: give its extra requests time to land.
    Thread.sleep(forTimeInterval: 8)
    let labels = (0..<cards.count).map { cards.element(boundBy: $0).label }
    XCTAssertFalse(labels.isEmpty)
    XCTAssertEqual(labels.count, Set(labels).count, "Дубликаты в «Продолжить»: \(labels)")
    XCTAssertLessThanOrEqual(labels.count, 18)
    XCTAssertLessThanOrEqual(labels.filter { $0.contains("Одиссея") }.count, 1)
  }

  /// A card can be hidden from «Продолжить» (local only, the server history is untouched); the choice survives a
  /// relaunch, and the Profile row brings the card back.
  func testHideContinueCardPersistsAndCanBeReset() throws {
    var app = launchApp(["-resetContinueHidden", "YES"])
    openTab("Главная", in: app)
    var cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    guard cards.firstMatch.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("«Продолжить просмотр» не загрузилось (бэкенд 502/504 или пустая история)")
    }
    let label = cards.firstMatch.label
    cards.firstMatch.press(forDuration: 1.2)
    let hide = element("continueWatching.hide", in: app)
    XCTAssertTrue(hide.waitForExistence(timeout: uiTimeout), "Нет пункта «Скрыть» в меню карточки")
    hide.tap()
    XCTAssertTrue(waitUntil(timeout: 5) { !cards.matching(NSPredicate(format: "label == %@", label)).firstMatch.exists },
                  "Карточка «\(label)» осталась после скрытия")

    // Persistence: a fresh launch without the reset flag keeps it hidden.
    app.terminate()
    app = launchApp()
    openTab("Главная", in: app)
    cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    guard cards.firstMatch.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("«Продолжить» не загрузилось после перезапуска") }
    Thread.sleep(forTimeInterval: 6)
    XCTAssertFalse(cards.matching(NSPredicate(format: "label == %@", label)).firstMatch.exists, "Скрытая карточка вернулась после перезапуска")

    // Reset from Profile brings it back.
    openTab("Профиль", in: app)
    let reset = element("profile.resetContinueHidden", in: app)
    XCTAssertTrue(reset.waitForExistence(timeout: uiTimeout), "Нет строки «Показать скрытые»")
    XCTAssertTrue(reset.isEnabled, "Строка сброса неактивна, хотя есть скрытая карточка")
    reset.tap()
    openTab("Главная", in: app)
    XCTAssertTrue(cards.matching(NSPredicate(format: "label == %@", label)).firstMatch.waitForExistence(timeout: networkTimeout),
                  "Карточка не вернулась после сброса")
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
    if UIDevice.current.userInterfaceIdiom == .pad {
      throw XCTSkip("На iPad готовые загрузки в две колонки: удаление по долгому нажатию и в «Выбрать», без свайпа")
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
    // Home says it in a banner under the title with a way to Downloads; the other tabs keep the floating one.
    XCTAssertTrue(element("main.offline", in: app).waitForExistence(timeout: uiTimeout), "На Главной нет баннера офлайна")
    XCTAssertTrue(element("main.offline.downloads", in: app).exists, "В баннере нет «К загрузкам»")
    XCTAssertFalse(element("offlineBanner", in: app).exists, "На Главной две плашки офлайна")
    openTab("Обзор", in: app)
    let banner = element("offlineBanner", in: app)
    XCTAssertTrue(banner.waitForExistence(timeout: uiTimeout), "Нет плашки «нет интернета»")
    XCTAssertTrue(banner.label.hasPrefix("Нет интернета"), "Плашка: \(banner.label)")
  }

  // MARK: - 8. Poster context menu (never chooses an action; the folder sheet is only looked at)

  func testPosterContextMenuAndBookmarkFolderSheet() throws {
    let app = launchApp(["-searchLayout", "grid"]) // grid posters carry the context menu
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
    let app = launchApp(["-searchLayout", "grid"])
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

    XCTAssertTrue(waitUntil(timeout: 20) { !player.exists }, "Плеер не закрылся по «Закрыть»")
    XCTAssertTrue(app.navigationBars["Загрузки"].waitForExistence(timeout: uiTimeout), "После «Закрыть» не вернулись в «Загрузки»")

    // Leave a sane resume state: reopen and put the position at ~15% (offline, so the server is not touched anyway).
    let again = try openDownloadedParksEpisode(in: app)
    if let (now, total) = readPlayerTimes(player: again, in: app) {
      scrub(player: again, in: app, from: now / total, to: 0.15)
    }
  }

  // MARK: - 13. Player features (downloaded episode, offline, read-only)

  /// "Skip intro" jumps ahead by at least 80 s and goes away.
  func testSkipIntroJumpsAhead() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    let skip = element("player.skipIntro", in: app)
    guard skip.waitForExistence(timeout: uiTimeout) else {
      throw XCTSkip("Кнопка пропуска заставки не показана (серия возобновлена дальше окна или слишком короткая)")
    }
    guard let (before, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    skip.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !skip.exists }, "Кнопка осталась после нажатия")
    guard let (after, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    XCTAssertGreaterThanOrEqual(after - before, 70, "Перемотка меньше 70 с: \(before) → \(after)")
  }

  /// Double tap on the right third seeks forward, on the left third back.
  func testDoubleTapSeeksBothWays() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    guard let (start, duration) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    // Move away from the start so a backward seek is visible, then give the controls time to hide.
    scrub(player: player, in: app, from: start / duration, to: 0.4)
    guard let (middle, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }

    player.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)).doubleTap()
    Thread.sleep(forTimeInterval: 1.5)
    guard let (forward, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    XCTAssertGreaterThanOrEqual(forward - middle, 8, "Двойной тап справа не перемотал вперёд: \(middle) → \(forward)")

    player.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.7)).doubleTap()
    Thread.sleep(forTimeInterval: 1.5)
    guard let (back, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    XCTAssertLessThan(back, forward - 5, "Двойной тап слева не перемотал назад: \(forward) → \(back)")
  }

  /// The native AVKit close button (top left) closes the player and returns to the screen it was opened from.
  func testNativeCloseButtonClosesPlayer() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    revealControls(player: player, in: app)
    let close = app.buttons["Закрыть"].firstMatch
    XCTAssertTrue(close.waitForExistence(timeout: uiTimeout), "Нет нативной кнопки «Закрыть»")
    close.tap()
    XCTAssertTrue(waitUntil(timeout: 20) { !player.exists }, "Плеер не закрылся нативным крестиком")
    XCTAssertTrue(app.navigationBars["Загрузки"].waitForExistence(timeout: uiTimeout), "После закрытия не вернулись в «Загрузки»")
  }

  /// A swipe down on the video closes the player, like the native close button.
  func testSwipeDownClosesPlayer() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    let start = player.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
    let end = player.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
    start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    XCTAssertTrue(waitUntil(timeout: 20) { !player.exists }, "Плеер не закрылся свайпом вниз")
    XCTAssertTrue(app.navigationBars["Загрузки"].waitForExistence(timeout: uiTimeout), "После закрытия не вернулись в «Загрузки»")
  }

  /// The sleep timer (scaled to 1 s per minute) pauses playback.
  func testSleepTimerPausesPlayback() throws {
    let app = launchApp(["-simulateOffline", "YES", "-sleepTimerSecondsPerMinute", "1"])
    let player = try openDownloadedParksEpisode(in: app)
    revealControls(player: player, in: app)
    let settings = element("player.settings", in: app)
    XCTAssertTrue(settings.waitForExistence(timeout: uiTimeout), "Нет кнопки настроек плеера")
    settings.tap()
    let menu = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Таймер сна")).firstMatch
    XCTAssertTrue(menu.waitForExistence(timeout: uiTimeout), "В настройках нет таймера сна")
    menu.tap()
    for minutes in [10, 15, 20, 30, 60] {
      XCTAssertTrue(app.buttons["\(minutes) мин"].firstMatch.waitForExistence(timeout: uiTimeout), "Нет пункта «\(minutes) мин» в таймере сна")
    }
    let option = app.buttons["15 мин"].firstMatch
    XCTAssertTrue(option.waitForExistence(timeout: uiTimeout), "Нет пункта «15 мин»")
    option.tap()

    // 15 "minutes" = 15 s; wait past it, then the position must stand still.
    Thread.sleep(forTimeInterval: 20)
    guard let (first, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    Thread.sleep(forTimeInterval: 3)
    guard let (second, _) = readPlayerTimes(player: player, in: app) else { return XCTFail("Нет времени плеера") }
    XCTAssertEqual(first, second, accuracy: 1, "Воспроизведение продолжается после таймера сна")
  }

  /// A long press must leave the player intact (that 2x is not saved as the user's speed is covered by `SpeedBoostGuard` unit tests).
  func testLongPressDoesNotChangeSavedSpeed() throws {
    let app = launchApp(["-simulateOffline", "YES"])
    let player = try openDownloadedParksEpisode(in: app)
    player.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.7)).press(forDuration: 1.5)
    Thread.sleep(forTimeInterval: 1)
    XCTAssertTrue(player.exists, "Плеер пропал после долгого нажатия")
  }

  // MARK: - 14. People

  /// A cast / director pill on the title page opens that person's titles.
  func testPersonPillOpensFilmography() throws {
    let app = launchApp(["-searchSort", "relevance"])
    openTab("Обзор", in: app)
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: uiTimeout), "Нет поля поиска")
    field.tap()
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
    field.typeText("Тед")
    let firstResult = app.buttons.matching(identifier: "search.result").firstMatch
    guard firstResult.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Результаты поиска не загрузились (бэкенд 502/504?)")
    }
    firstResult.tap()

    let pill = app.buttons.matching(identifier: "title.person").firstMatch
    // The info card sits below the fold: scroll until a pill is there.
    var tries = 0
    while !pill.waitForExistence(timeout: 3) && tries < 6 {
      app.swipeUp()
      tries += 1
    }
    guard pill.exists else { throw XCTSkip("На странице тайтла нет имён актёров / режиссёра") }
    let name = pill.label
    pill.tap()

    XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: uiTimeout), "Нет экрана с именем «\(name)»")
    let poster = app.descendants(matching: .any).matching(identifier: "person.grid").firstMatch
    XCTAssertTrue(poster.waitForExistence(timeout: networkTimeout), "Нет сетки фильмографии")
  }

  // MARK: - 15. Main shelves

  private func scrollMainUntil(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) -> Bool {
    var swipes = 0
    while !element.exists && swipes < maxSwipes {
      app.swipeUp()
      swipes += 1
    }
    return element.exists
  }

  /// The "You might like" switch narrows the shelf; the shelf never ends up neither filled nor explained.
  func testRecommendationsKindSwitch() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let picker = app.descendants(matching: .any).matching(identifier: "main.reco.kind").firstMatch
    guard picker.waitForExistence(timeout: networkTimeout) || scrollMainUntil(picker, in: app) else {
      throw XCTSkip("Нет рекомендаций (пустая история или бэкенд недоступен)")
    }
    let series = picker.buttons["Сериалы"].firstMatch
    XCTAssertTrue(series.waitForExistence(timeout: uiTimeout), "Нет сегмента «Сериалы»")
    series.tap()
    let shelf = app.descendants(matching: .any).matching(identifier: "main.reco.shelf").firstMatch
    let empty = app.staticTexts["main.reco.empty"].firstMatch
    XCTAssertTrue(waitUntil(timeout: networkTimeout) { shelf.exists || empty.exists },
                  "После переключения на «Сериалы» нет ни полки, ни сообщения «пусто»")
  }

  /// Scrolling the Main feed down and back up must not replace a loaded «Вам может понравиться» shelf with skeletons.
  func testRecommendationsSurviveScrollingAway() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let shelf = app.descendants(matching: .any).matching(identifier: "main.reco.shelf").firstMatch
    let picker = app.descendants(matching: .any).matching(identifier: "main.reco.kind").firstMatch
    guard picker.waitForExistence(timeout: networkTimeout) || scrollMainUntil(picker, in: app) else {
      throw XCTSkip("Нет рекомендаций (пустая история или бэкенд недоступен)")
    }
    XCTAssertTrue(shelf.waitForExistence(timeout: uiTimeout), "Полка не показана до прокрутки")
    for _ in 0..<6 { app.swipeUp() }
    for _ in 0..<10 { app.swipeDown() }
    // The shelf is below the strip: scroll a little until it is on screen again.
    XCTAssertTrue(picker.exists || scrollMainUntil(picker, in: app), "Переключатель рекомендаций пропал после прокрутки")
    XCTAssertTrue(shelf.waitForExistence(timeout: 3), "После прокрутки вниз-вверх полка заменилась скелетами")
  }

  /// The recommendations computation takes a minute or more; after one successful launch the shelf must show up
  /// from the saved snapshot within seconds of the next launch.
  func testRecommendationsShownFromCacheOnRelaunch() throws {
    var app = launchApp(["-clearRecoCache", "YES"])
    openTab("Главная", in: app)
    var picker = app.descendants(matching: .any).matching(identifier: "main.reco.kind").firstMatch
    guard picker.waitForExistence(timeout: 150) || scrollMainUntil(picker, in: app) else {
      throw XCTSkip("Рекомендации не посчитались (пустая история или бэкенд недоступен)")
    }
    Thread.sleep(forTimeInterval: 3) // the snapshot is written right after publishing

    app.terminate()
    app = launchApp()
    openTab("Главная", in: app)
    picker = app.descendants(matching: .any).matching(identifier: "main.reco.kind").firstMatch
    XCTAssertTrue(picker.waitForExistence(timeout: 10) || scrollMainUntil(picker, in: app),
                  "Рекомендации не показались из сохранённого снимка при втором запуске")

    // The flag clears the snapshot: the shelf is then not there at once (it has to be computed again).
    app.terminate()
    app = launchApp(["-clearRecoCache", "YES"])
    openTab("Главная", in: app)
    picker = app.descendants(matching: .any).matching(identifier: "main.reco.kind").firstMatch
    // Right when Home appears: from a snapshot the shelf would already be there; computed again it is not yet
    // (on a fast server it may arrive within seconds, so no waiting here).
    _ = element("main.tonight", in: app).waitForExistence(timeout: uiTimeout)
    XCTAssertFalse(picker.exists, "-clearRecoCache не очистил снимок")
  }

  /// «Продолжить» is saved on disk: the next launch shows the cards in the first seconds, long before the slow
  /// history request answers (it takes ~10 s on a bad day, and the shelf header only exists while the catalog
  /// has not failed, so this cannot be checked offline).
  func testContinueShownFromSnapshotOnRelaunch() throws {
    var app = launchApp(["-clearSnapshots", "YES"])
    openTab("Главная", in: app)
    var card = app.descendants(matching: .any).matching(identifier: "continueWatching.card").firstMatch
    guard card.waitForExistence(timeout: networkTimeout) || scrollMainUntil(card, in: app) else {
      throw XCTSkip("«Продолжить» не загрузилось (пустая история или бэкенд недоступен)")
    }
    Thread.sleep(forTimeInterval: 30) // the snapshot is written when the whole load (series checks, movies) is done

    app.terminate()
    app = launchApp()
    openTab("Главная", in: app)
    card = app.descendants(matching: .any).matching(identifier: "continueWatching.card").firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 5),
                  "Карточки «Продолжить» не показались из снимка в первые секунды")
  }

  /// A show can be removed from «Новые серии» (local only); it stays removed after a relaunch and returns after the
  /// reset in Profile.
  func testHideNewEpisodesCardPersistsAndCanBeReset() throws {
    var app = launchApp(["-resetContinueHidden", "YES"])
    openTab("Главная", in: app)
    var cards = app.descendants(matching: .any).matching(identifier: "main.newEpisodes.card")
    guard cards.firstMatch.waitForExistence(timeout: networkTimeout) || scrollMainUntil(cards.firstMatch, in: app) else {
      throw XCTSkip("«Новые серии» не загрузились (нет начатых сериалов или бэкенд недоступен)")
    }
    // The label ends with a changing "+N" counter: match by the title before the first comma.
    let title = cards.firstMatch.label.components(separatedBy: ",")[0]
    func card() -> XCUIElement { cards.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch }
    card().press(forDuration: 1.2)
    let hide = element("newEpisodes.hide", in: app)
    XCTAssertTrue(hide.waitForExistence(timeout: uiTimeout), "Нет пункта «Больше не показывать»")
    hide.tap()
    XCTAssertTrue(waitUntil(timeout: 5) { !card().exists }, "Карточка «\(title)» осталась после скрытия")

    app.terminate()
    app = launchApp()
    openTab("Главная", in: app)
    cards = app.descendants(matching: .any).matching(identifier: "main.newEpisodes.card")
    // The shelf loads after a short delay and then makes several requests: give it time.
    _ = cards.firstMatch.waitForExistence(timeout: networkTimeout)
    Thread.sleep(forTimeInterval: 6)
    XCTAssertFalse(card().exists, "Скрытый сериал вернулся после перезапуска")

    openTab("Профиль", in: app)
    let reset = element("profile.resetContinueHidden", in: app)
    XCTAssertTrue(reset.waitForExistence(timeout: uiTimeout), "Нет строки «Показать скрытые»")
    XCTAssertTrue(reset.isEnabled, "Сброс неактивен, хотя есть скрытый сериал")
    reset.tap()
    openTab("Главная", in: app)
    XCTAssertTrue(waitUntil(timeout: networkTimeout) { card().exists || self.scrollMainUntil(card(), in: app) },
                  "Сериал не вернулся после сброса")
  }

  /// "What to watch tonight" opens a sheet with a title; "Another one" changes it when the folder has several.
  func testTonightSheetPicksTitle() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let card = app.buttons["main.tonight"].firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: networkTimeout), "Нет карточки «Что посмотреть сегодня?»")
    card.tap()
    let title = app.staticTexts["tonight.title"].firstMatch
    guard title.waitForExistence(timeout: networkTimeout) else {
      throw XCTSkip("Папка закладок пуста или не загрузилась")
    }
    XCTAssertFalse(title.label.isEmpty, "Пустое название")
    let another = app.buttons["tonight.another"].firstMatch
    guard another.isEnabled else { throw XCTSkip("В папке один тайтл") }
    let before = title.label
    another.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { title.label != before }, "«Другой» не сменил тайтл")
  }

  /// The new-episodes shelf is either absent or has cards with a "+N" badge.
  func testNewEpisodesShelfHasCards() throws {
    let app = launchApp()
    openTab("Главная", in: app)
    let card = app.descendants(matching: .any).matching(identifier: "main.newEpisodes.card").firstMatch
    guard card.waitForExistence(timeout: networkTimeout) || scrollMainUntil(card, in: app, maxSwipes: 2) else {
      throw XCTSkip("Нет сериалов с непросмотренными сериями")
    }
    // The card is one accessibility element: the badge text is part of its label.
    XCTAssertTrue(card.label.contains("+"), "У карточки нет бейджа «+N»: \(card.label)")
  }

  // MARK: - 11. Server-side catalog filters from launch arguments

  func testServerFiltersFromLaunchArguments() throws {
    let app = launchApp(["-searchGenre", "Комедия", "-searchYear", "2020-2029", "-searchCountry", "США"])
    openTab("Обзор", in: app)

    // Genre and country are given by title: they apply only after the facets load, then the catalog reloads.
    let summary = element("search.summary", in: app)
    let applied = waitUntil(timeout: networkTimeout) {
      summary.exists && Self.catalogCount(summary.label) != nil
        && app.descendants(matching: .any).matching(identifier: "discover.activeFilter").count == 3
    }
    guard applied else {
      throw XCTSkip("Каталог с тремя фильтрами не загрузился за \(Int(networkTimeout)) с: «\(summary.exists ? summary.label : "нет сводки")» (бэкенд 502/504?)")
    }
    element("discover.filters", in: app).tap()
    let chip = app.buttons["filter.genre"].firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: uiTimeout), "Фильтры не открылись")
    XCTAssertNotEqual(chip.value as? String, "Любой", "Жанр «Комедия» не применился")
    app.buttons["filter.done"].firstMatch.tap()

    let label = summary.label
    guard let count = Self.catalogCount(label) else {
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
