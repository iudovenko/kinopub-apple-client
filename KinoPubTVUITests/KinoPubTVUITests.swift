//
//  KinoPubTVUITests.swift
//  KinoPubTVUITests
//
//  Apple TV smoke (docs/specs/tvos.md §7): the app on fixtures, driven by the Siri Remote. Read-only on the account.
//

import XCTest

@MainActor
final class KinoPubTVUITests: XCTestCase {

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"] + extra
    app.launch()
    return app
  }

  private func focused(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
  }

  private func waitForFocus(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasFocus == true"), object: element)
    return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
  }

  /// The tabs are at the top and the remote walks across them.
  func testTabsAreOnTopAndTakeFocus() {
    let app = launch()
    for title in ["Главная", "Обзор", "Библиотека", "Профиль"] {
      XCTAssertTrue(app.buttons[title].firstMatch.waitForExistence(timeout: 15), "Нет вкладки «\(title)»")
    }
    let remote = XCUIRemote.shared
    // Up into the tab bar (from the hero once it has taken the focus), then one step right.
    let home = app.buttons["Главная"].firstMatch
    for _ in 0..<3 where !waitForFocus(home, timeout: 2) { remote.press(.up) }
    XCTAssertTrue(waitForFocus(home), "Фокус не на вкладке «Главная»")
    remote.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Обзор"].firstMatch), "Фокус не перешёл на «Обзор»")
    attach(app, "tabs")
  }

  /// Home shows its shelves and the remote moves the focus onto a card, not onto a «Все ›»; the hero hides every
  /// «Все ›».
  func testHomeShelvesTakeFocus() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Нет полки «Продолжить»")
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch), "Фокус не в герое")
    XCTAssertFalse(app.buttons["main.continue.all"].exists, "«Все ›» видно, пока фокус в герое")
    XCUIRemote.shared.press(.down)
    let element = focused(app)
    XCTAssertTrue(element.waitForExistence(timeout: 5), "Ни один элемент не в фокусе")
    XCTAssertNotEqual(element.identifier, "main.continue.all", "Вниз из героя попал на «Все ›»")
    XCTAssertTrue(app.buttons["main.continue.all"].waitForExistence(timeout: 3), "Нет «Все ›» у полки в фокусе")
    attach(app, "home")
  }

  /// «Все ›» follows the focus: Down from «Продолжить» lands on a «Сейчас смотрят» card, whose «Все ›» shows while
  /// those of «Продолжить» and the shelves below are hidden; Up from the card reaches that «Все ›», white in focus.
  func testSeeAllFollowsFocus() {
    let app = launch()
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let remote = XCUIRemote.shared
    remote.press(.down)
    sleep(1)
    remote.press(.down)
    let hotAll = app.buttons["main.shelf.hot.all"].firstMatch
    XCTAssertTrue(hotAll.waitForExistence(timeout: 5), "Нет «Все ›» у «Сейчас смотрят»")
    let card = focused(app)
    XCTAssertTrue(card.waitForExistence(timeout: 5), "Ни один элемент не в фокусе")
    XCTAssertGreaterThan(card.frame.minY, hotAll.frame.maxY, "Фокус не на карточке «Сейчас смотрят»: \(card.label)")
    XCTAssertNotEqual(card.identifier, "main.shelf.hot.all", "Вниз попал на «Все ›», а не на карточку")
    XCTAssertFalse(app.buttons["main.continue.all"].exists, "«Все ›» у «Продолжить» видно")
    let others = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.all' AND identifier != 'main.shelf.hot.all'"))
    XCTAssertEqual(others.count, 0, "«Все ›» у других полок: \(others.allElementsBoundByIndex.map(\.identifier))")
    attach(app, "see-all-hidden")
    // Right along the row to the cards under «Все ›», then Up (from the left cards of a long row Up goes on to the
    // shelf above, as the system's).
    for _ in 0..<16 where !hotAll.hasFocus {
      remote.press(focused(app).frame.maxX < hotAll.frame.midX ? .right : .up)
      usleep(500_000)
    }
    XCTAssertTrue(waitForFocus(hotAll), "«Все ›» «Сейчас смотрят» не в фокусе (фокус: \(focused(app).label))")
    attach(app, "see-all-focused")
    // Back sends the focus up to the tab bar: off the page, no shelf keeps its «Все ›».
    remote.press(.down)
    usleep(500_000)
    remote.press(.menu)
    XCTAssertTrue(waitForFocus(app.buttons["Главная"].firstMatch), "Фокус не ушёл на вкладки")
    sleep(1)
    let shown = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.all'"))
    XCTAssertEqual(shown.count, 0, "«Все ›» осталось при фокусе на вкладках: \(shown.allElementsBoundByIndex.map(\.identifier))")
    attach(app, "see-all-tabs")
  }

  /// Home opens on the hero with «Продолжить» in focus; Down goes to the «Продолжить» row and Up comes back.
  func testHeroHasDefaultFocus() {
    let app = launch()
    let play = app.buttons["main.hero.continue"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 15), "Нет героя на Главной")
    XCTAssertTrue(waitForFocus(play), "«Продолжить» в герое не в фокусе при открытии")
    XCTAssertTrue(play.label.contains("Продолжить"), "Подпись кнопки: \(play.label)")
    attach(app, "home-hero")
    XCUIRemote.shared.press(.down)
    let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasFocus == false"), object: play)
    XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 5), .completed, "Фокус не ушёл из героя вниз")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(waitForFocus(play), "Фокус не вернулся в героя")
  }

  /// The hero turns its pages with the remote (docs/specs/tvos-1.3.md §3): Right to «О сериале», Right again to the
  /// next banner's main button («2 из N»); Down lands on a «Продолжить» card that is whole on the screen.
  func testHeroPagesTurnWithRemote() {
    let app = launch()
    let play = app.buttons["main.hero.continue"].firstMatch
    XCTAssertTrue(waitForFocus(play, timeout: 15), "Фокус не в герое")
    let dots = app.descendants(matching: .any).matching(identifier: "main.hero.page").firstMatch
    XCTAssertTrue(dots.waitForExistence(timeout: 5), "Нет точек страниц")
    XCTAssertTrue((dots.value as? String)?.hasPrefix("1 из ") == true, "Страница: \(String(describing: dots.value))")
    let remote = XCUIRemote.shared
    remote.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.about"].firstMatch), "«О сериале» не в фокусе")
    remote.press(.right)
    let second = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH '2 из '"), object: dots)
    XCTAssertEqual(XCTWaiter().wait(for: [second], timeout: 5), .completed,
                   "Баннер не перелистнулся: \(String(describing: dots.value)), фокус: \(focused(app).identifier)")
    sleep(1)
    let main = focused(app)
    XCTAssertEqual(main.identifier, "main.hero.continue", "Фокус не на главной кнопке второго баннера")
    XCTAssertTrue(main.frame.minX >= 0 && main.frame.maxX <= 1920, "Кнопка второго баннера не на экране: \(main.frame)")
    attach(app, "hero-page-2")
    remote.press(.down)
    sleep(1)
    let card = focused(app)
    XCTAssertTrue(card.waitForExistence(timeout: 5), "Ни один элемент не в фокусе")
    XCTAssertFalse(card.identifier.hasPrefix("main.hero"), "Фокус остался в герое: \(card.identifier)")
    XCTAssertGreaterThan(card.frame.minY, dots.frame.maxY, "Фокус не под героем: \(card.frame)")
    XCTAssertLessThanOrEqual(card.frame.maxY, 1080, "Карточка «Продолжить» не целиком на экране: \(card.frame)")
    attach(app, "hero-down-card")
  }

  /// Under Home's own shelves the bookmark folders (docs/specs/tvos-1.3.md §5): the last one («На выходные», two
  /// titles) has posters, Up from them reaches its «Все ›», which opens «Библиотека» on that folder.
  func testHomeShowsLibraryShelves() {
    let app = launch()
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let shelves = app.descendants(matching: .any).matching(identifier: "main.library.shelf")
    func inLastShelf() -> Bool {
      guard shelves.count > 0 else { return false }
      let shelf = shelves.element(boundBy: shelves.count - 1)
      return shelf.exists && shelf.frame.contains(CGPoint(x: focused(app).frame.midX, y: focused(app).frame.midY))
    }
    for _ in 0..<14 where !inLastShelf() { XCUIRemote.shared.press(.down); usleep(600_000) }
    XCTAssertTrue(inLastShelf(), "Фокус не дошёл до полки папки (фокус: \(focused(app).label))")
    XCTAssertGreaterThanOrEqual(shelves.count, 3, "Папок на Главной: \(shelves.count)")
    let last = shelves.element(boundBy: shelves.count - 1)
    XCTAssertGreaterThanOrEqual(last.buttons.count, 2, "В полке папки нет постеров")
    attach(app, "home-library-shelf")
    XCUIRemote.shared.press(.up)
    let all = last.buttons["main.library.shelf.all"].firstMatch
    XCTAssertTrue(waitForFocus(all), "«Все ›» папки не в фокусе (фокус: \(focused(app).label))")
    XCUIRemote.shared.press(.select)
    let picked = app.buttons.matching(identifier: "bookmarks.folder").matching(NSPredicate(format: "selected == true")).firstMatch
    XCTAssertTrue(picked.waitForExistence(timeout: 8), "Библиотека не открылась")
    let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'На выходные'"), object: picked)
    XCTAssertEqual(XCTWaiter().wait(for: [chosen], timeout: 5), .completed, "Выбрана папка «\(picked.label)»")
    attach(app, "library-from-home")
    // Библиотека remembers the folder: put the first one back for the tests that follow.
    let folders = app.buttons.matching(identifier: "bookmarks.folder")
    for _ in 0..<4 where focused(app).identifier != "bookmarks.folder" { XCUIRemote.shared.press(.up); usleep(500_000) }
    for _ in 0..<folders.count { XCUIRemote.shared.press(.left); usleep(400_000) }
    XCUIRemote.shared.press(.select)
    let first = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: folders.firstMatch)
    XCTAssertEqual(XCTWaiter().wait(for: [first], timeout: 5), .completed, "Первая папка не вернулась")
  }

  /// «Продолжить» in the hero goes through `NavigationState.play` (player, or the page); Back returns to the hero.
  func testHeroContinuePlays() {
    let app = launch()
    let play = app.buttons["main.hero.continue"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 15), "Нет героя на Главной")
    XCTAssertTrue(waitForFocus(play), "«Продолжить» в герое не в фокусе")
    XCUIRemote.shared.press(.select)
    // The player, or the title page when the fixtures' details cannot be had (NavigationState.play falls back).
    let player = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    let page = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    let opened = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in player.exists || page.exists }, object: nil)
    XCTAssertEqual(XCTWaiter().wait(for: [opened], timeout: 40), .completed, "«Продолжить» не открыл ни плеер, ни страницу")
    attach(app, "hero-player")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(waitForFocus(play, timeout: 10), "После «Назад» фокус не вернулся в героя")
  }

  /// Nothing to continue: the hero shows the first «Сейчас смотрят» title with «Смотреть» in focus.
  func testHeroFallsBackToWatchingNow() {
    let app = launch(["-fixtureNoHistory", "YES"])
    let watch = app.buttons["main.hero.watch"].firstMatch
    XCTAssertTrue(watch.waitForExistence(timeout: 15), "Нет героя из «Сейчас смотрят»")
    XCTAssertFalse(app.buttons["main.hero.continue"].exists, "Герой «Продолжить» без истории")
    XCTAssertTrue(waitForFocus(watch), "«Смотреть» не в фокусе")
    attach(app, "home-hero-hot")
  }

  /// A poster opens its title and Back closes it: the focus is on the same poster again (docs/specs/tvos-1.3.md §14;
  /// the zoom itself is off, see `ChromeMetrics.zoomsTitleOpen`).
  func testPosterOpensTitleAndBackReturnsFocus() {
    let app = launch()
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let remote = XCUIRemote.shared
    remote.press(.down)
    sleep(1)
    remote.press(.down)
    sleep(1)
    remote.press(.right)
    sleep(1)
    let poster = focused(app)
    XCTAssertTrue(poster.waitForExistence(timeout: 5), "Ни один элемент не в фокусе")
    let label = poster.label
    XCTAssertFalse(label.isEmpty, "У постера в фокусе нет подписи")
    let name = label.components(separatedBy: ",").first ?? label
    remote.press(.select)
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 10), "Постер не открыл тайтл")
    XCTAssertTrue(title.label.contains(name), "Открылся не тот тайтл: \(title.label), постер «\(label)»")
    sleep(2)
    remote.press(.menu)
    XCTAssertTrue(title.waitForNonExistence(timeout: 5), "«Назад» не закрыл тайтл")
    sleep(1)
    XCTAssertEqual(focused(app).label, label, "Фокус не вернулся на тот же постер")
    attach(app, "poster-back")
  }

  /// «О сериале» opens the TV title page: art header with the title, meta, ratings, and «Продолжить» in focus.
  func testHeroAboutOpensTitle() {
    let app = openTitleFromHero()
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» на странице тайтла не в фокусе")
    XCTAssertTrue(primary.label.contains("Продолжить"), "Подпись: \(primary.label)")
    for id in ["mediaItem.title", "mediaItem.meta"] {  // ratings are hidden from VoiceOver (the meta reads them)
      XCTAssertTrue(app.descendants(matching: .any).matching(identifier: id).firstMatch.exists, "Нет \(id)")
    }
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "title.download").firstMatch.exists,
                   "Загрузки на ТВ не нужны")
    attach(app, "title-header")
    XCUIRemote.shared.press(.menu)
  }

  /// The header in one column at the bottom left (docs/specs/tvos-title-header-redo.md): the original title «The Boys»
  /// under the name, the plot under the facts in the name's column and right above the buttons. «Пацаны»'s plot fits
  /// its three lines: plain text that takes no focus, so Up from «Продолжить» goes past it to the tabs.
  func testTitleHeaderOneColumn() {
    let app = openTitleFromHero()
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
    let original = app.staticTexts["title.originalTitle"].firstMatch
    XCTAssertTrue(original.exists, "Нет оригинального названия")
    XCTAssertEqual(original.label, "The Boys")
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    let meta = app.descendants(matching: .any).matching(identifier: "mediaItem.meta").firstMatch
    let plot = app.staticTexts["title.plot"].firstMatch
    XCTAssertTrue(plot.exists && title.exists && meta.exists, "Нет сюжета, названия или фактов")
    XCTAssertFalse(app.buttons["title.plot.more"].exists, "Сюжет целиком в трёх строках, а берёт фокус")
    XCTAssertEqual(plot.frame.minX, title.frame.minX, accuracy: 12, "Сюжет не в колонке названия: \(plot.frame) / \(title.frame)")
    XCTAssertGreaterThan(plot.frame.minY, meta.frame.maxY, "Сюжет не под фактами: \(plot.frame) / \(meta.frame)")
    XCTAssertLessThan(plot.frame.maxY, primary.frame.minY, "Сюжет не над кнопками: \(plot.frame) / \(primary.frame)")
    XCTAssertLessThan(plot.frame.width, 1100, "Сюжет шире колонки: \(plot.frame)")
    XCUIRemote.shared.press(.up)
    sleep(1)
    let tabs = ["Поиск", "Главная", "Обзор", "Библиотека", "Профиль"]
    XCTAssertTrue(tabs.contains(focusedLabel(app)), "«Вверх» с «Продолжить» не ушёл во вкладки (фокус: \(focusedLabel(app)))")
    attach(app, "title-header-plot")
  }

  /// A plot longer than its three lines («Офис») takes the focus: Up from the buttons lands on it, select opens the
  /// full text, Back closes it.
  func testTitlePlotOpensFullText() {
    let app = launch(["-openURL", "kinopub://item/990003"])
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 15), "Страница «Офиса» не открылась")
    let plot = app.buttons["title.plot.more"].firstMatch
    XCTAssertTrue(plot.waitForExistence(timeout: 8), "Длинный сюжет не берёт фокус")
    XCTAssertFalse(app.staticTexts["title.plot"].exists, "Длинный сюжет показан простым текстом")
    // The focus starts on a header button (the primary one, or the bookmarks without anything to play).
    func onButtons() -> Bool { let frame = focused(app).frame; return frame.minY > plot.frame.maxY && frame.maxY < 1000 }
    for _ in 0..<8 where !onButtons() { sleep(1) }
    XCTAssertTrue(onButtons(), "Кнопки шапки не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(waitForFocus(plot), "Сюжет не взял фокус")
    XCUIRemote.shared.press(.select)
    let sheet = app.descendants(matching: .any).matching(identifier: "title.plot.sheet").firstMatch
    XCTAssertTrue(sheet.waitForExistence(timeout: 5), "Полный текст не открылся")
    let info = app.descendants(matching: .any).matching(identifier: "mediaItem.info").firstMatch
    XCTAssertTrue(info.exists, "Нет карточки фактов в окне сюжета")
    XCTAssertGreaterThanOrEqual(info.frame.height, 300, "Карточка фактов мелкая: \(info.frame)")
    attach(app, "title-plot")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(waitForFocus(plot), "Фокус не вернулся на сюжет")
  }

  /// The player on a TV is the system one: none of the iPhone / iPad buttons over the video, and Back closes it
  /// (the fixture stream does not load; the player still opens and closes). Read-only: nothing is sent.
  func testPlayerOpensWithSystemUIAndBackCloses() {
    let app = openTitleFromHero()
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
    XCUIRemote.shared.press(.select)
    let container = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    XCTAssertTrue(container.waitForExistence(timeout: 10), "Плеер не открылся")
    for id in ["player.settings", "player.episodes.open", "player.rotate"] {
      XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).firstMatch.exists, "\(id) на ТВ не нужен")
    }
    attach(app, "player")
    for _ in 0..<3 where container.exists {
      XCUIRemote.shared.press(.menu)
      _ = container.waitForNonExistence(timeout: 3)
    }
    XCTAssertFalse(container.exists, "«Назад» не закрыл плеер")
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "Фокус не вернулся на «Продолжить»")
  }

  /// Re-watching on a TV: the half-watched episode's card starts from 0:00 and the transport bar offers «Продолжить с
  /// 28:20» (a contextual action, like «Пропустить заставку»); selecting it takes the offer away. Read-only.
  /// Needs TEST_RUNNER_FIXTURE_VIDEO (a local video longer than 29 min): without playback the offer never goes.
  func testEpisodeCardOffersToContinueInTheTransportBar() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else {
      throw XCTSkip("FIXTURE_VIDEO not set")
    }
    let app = launch(["-fixtureVideoURL", video])
    let about = app.buttons["main.hero.about"].firstMatch
    XCTAssertTrue(about.waitForExistence(timeout: 15), "Нет кнопки «О сериале»")
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch), "Фокус не в герое")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(about), "Фокус не на «О сериале»")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    var card = focused(app)
    for _ in 0..<8 where card.identifier != "episode.card" {
      XCUIRemote.shared.press(.down)
      sleep(1)
      card = focused(app)
    }
    XCTAssertEqual(card.identifier, "episode.card", "Фокус не дошёл до серий")
    for _ in 0..<8 where !card.value.debugDescription.lowercased().contains("осталось") {
      XCUIRemote.shared.press(.right)
      sleep(1)
      card = focused(app)
    }
    XCTAssertTrue(card.value.debugDescription.lowercased().contains("осталось"), "Фокус не на начатой серии")
    XCUIRemote.shared.press(.select)
    let container = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    XCTAssertTrue(container.waitForExistence(timeout: 10), "Плеер не открылся")
    // AVKit's contextual action is out of the UI tests' reach: a DEBUG marker tells the offer is up.
    let offer = app.descendants(matching: .any).matching(identifier: "player.resumeOffer.state").firstMatch
    XCTAssertTrue(offer.waitForExistence(timeout: 8), "Нет «Продолжить с …» в панели")
    sleep(1)
    attach(app, "player-resume-offer")
    XCTAssertEqual(offer.label, "28:20", "Не то время")
    // The contextual action shows (and takes the focus) while the transport bar is hidden; selecting it jumps there
    // and the offer goes.
    for _ in 0..<3 where offer.exists {
      sleep(6)
      XCUIRemote.shared.press(.select)
      _ = offer.waitForNonExistence(timeout: 3)
    }
    XCTAssertFalse(offer.exists, "«Продолжить с …» не ушла")
  }

  /// The last seconds of an episode with a next one bring AVKit's own «Следующая серия» button (a contextual action
  /// over the video, no card of ours: the end credits stay in view); selecting it plays С2·Э5 in the same player, once.
  /// Needs TEST_RUNNER_FIXTURE_VIDEO (a local video; `-fixtureStartBeforeEnd` starts it 40 s before its end).
  /// Read-only (fixtures).
  func testNextEpisodeButtonInTheLastSeconds() throws {
    let app = try openEpisodeNearItsEnd()
    // AVKit's contextual action is out of the UI tests' reach: a DEBUG marker tells the offer is up.
    let offer = app.descendants(matching: .any).matching(identifier: "player.nextOffer.state").firstMatch
    XCTAssertTrue(offer.waitForExistence(timeout: 40), "Нет «Следующая серия» в последние секунды")
    XCTAssertLessThanOrEqual(Int(offer.label) ?? .max, 25, "Кнопка пришла раньше последних секунд: \(offer.label) с")
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "player.upNext").firstMatch.exists,
                   "Своя карточка «Up Next» поверх видео")
    sleep(2)
    attach(app, "player-next-episode-button")
    // The contextual action takes the focus while the transport bar is hidden: select plays the next episode.
    let episode = app.descendants(matching: .any).matching(identifier: "player.episode.state").firstMatch
    for _ in 0..<3 where episode.label == "2-4" && offer.exists {
      XCUIRemote.shared.press(.select)
      sleep(3)
      if episode.label == "2-4" { sleep(3) }
    }
    let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '2-5'"), object: episode)
    XCTAssertEqual(XCTWaiter().wait(for: [next], timeout: 10), .completed, "Не включилась С2·Э5: \(episode.label)")
    sleep(3)
    XCTAssertEqual(episode.label, "2-5", "Серия перескочила дальше")
  }

  /// Autoplay on, nothing pressed: at the end С2·Э5 plays once (not С2·Э6, not С2·Э4 from 0:00).
  func testNextEpisodeAutoplaysAtTheEnd() throws {
    let app = try openEpisodeNearItsEnd()
    let episode = app.descendants(matching: .any).matching(identifier: "player.episode.state").firstMatch
    let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '2-5'"), object: episode)
    XCTAssertEqual(XCTWaiter().wait(for: [next], timeout: 60), .completed, "Не включилась С2·Э5: \(episode.label)")
    sleep(5)
    XCTAssertEqual(episode.label, "2-5", "Серия перескочила дальше")
    XCTAssertEqual(episode.value as? String, "playing", "С2·Э5 не играет")
  }

  /// The title page's «Продолжить» (С2·Э4 of the hero's show) with the fixture video, started 40 s before its end.
  private func openEpisodeNearItsEnd(_ extra: [String] = []) throws -> XCUIApplication {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else { throw XCTSkip("FIXTURE_VIDEO not set") }
    let app = openTitleFromHero(["-fixtureVideoURL", video, "-fixtureStartBeforeEnd", "40"] + extra)
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
      .waitForExistence(timeout: 10), "Плеер не открылся")
    let episode = app.descendants(matching: .any).matching(identifier: "player.episode.state").firstMatch
    XCTAssertTrue(episode.waitForExistence(timeout: 10), "Нет отметки серии")
    XCTAssertEqual(episode.label, "2-4", "Играет не С2·Э4")
    return app
  }

  /// The transport bar carries the player's own menus: Качество (Авто first), Таймер сна, Серии; «Серии» opens
  /// the episodes list over the video and Back closes it. Nothing is picked (read-only).
  func testPlayerTransportMenus() {
    let app = openTitleFromHero()
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
      .waitForExistence(timeout: 10), "Плеер не открылся")
    for label in ["Качество", "Таймер сна", "Серии"] {
      XCTAssertTrue(app.cells[label].firstMatch.waitForExistence(timeout: 8), "Нет меню «\(label)» на панели")
    }
    // Show the bar and walk to «Серии» (the bar hides after a while: show it again if needed).
    let episodes = app.cells["Серии"].firstMatch
    let barShown = { episodes.exists && episodes.frame.height > 0 }
    let barFocused = { app.cells.matching(NSPredicate(format: "hasFocus == true")).firstMatch.exists }
    for _ in 0..<12 where !(barShown() && episodes.hasFocus) {
      if !barShown() || !barFocused() {
        XCUIRemote.shared.press(.select); usleep(500_000); XCUIRemote.shared.press(.up)
      } else {
        XCUIRemote.shared.press(.right)
      }
      usleep(500_000)
    }
    XCTAssertTrue(barShown() && episodes.hasFocus, "«Серии» на панели не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    let next = app.cells["Автопереход"].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: 5), "Меню «Серии» не открылось")
    attach(app, "player-menu")
    XCUIRemote.shared.press(.select)   // «Серии»: the list
    let list = app.descendants(matching: .any).matching(identifier: "player.episodes").firstMatch
    XCTAssertTrue(list.waitForExistence(timeout: 6), "Список серий не открылся")
    attach(app, "player-episodes")
    // One-line header: the show's name and «Страница сериала» side by side, no «Готово» (Back closes).
    let title = app.descendants(matching: .any).matching(identifier: "player.episodes.title").firstMatch
    let showPage = app.buttons["player.episodes.showPage"].firstMatch
    XCTAssertTrue(title.exists && showPage.exists, "Нет заголовка списка серий")
    XCTAssertFalse(title.frame.intersects(showPage.frame), "«Страница сериала» перекрывает название")
    XCTAssertFalse(app.buttons["player.episodes.done"].exists, "«Готово» на ТВ не нужна")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(list.waitForNonExistence(timeout: 5), "«Назад» не закрыл список")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "player.container").firstMatch.exists,
                  "Плеер закрылся вместе со списком")
  }

  /// «Озвучка» on the transport bar names the dubs by studio (the system's own audio menu stays beside it). Needs
  /// TEST_RUNNER_FIXTURE_AUDIO_HLS: a master with three audio renditions (see DesignFixtures). Nothing is picked.
  func testPlayerTransportAudioMenu() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_AUDIO_HLS"] else { throw XCTSkip("FIXTURE_AUDIO_HLS not set") }
    let app = openTitleFromHero(["-fixtureVideoURL", video])
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
      .waitForExistence(timeout: 10), "Плеер не открылся")
    let audio = app.cells["Озвучка"].firstMatch
    XCTAssertTrue(audio.waitForExistence(timeout: 20), "Нет меню «Озвучка» на панели")
    let barShown = { audio.exists && audio.frame.height > 0 }
    let barFocused = { app.cells.matching(NSPredicate(format: "hasFocus == true")).firstMatch.exists }
    for _ in 0..<14 where !(barShown() && audio.hasFocus) {
      if !barShown() || !barFocused() {
        XCUIRemote.shared.press(.select); usleep(500_000); XCUIRemote.shared.press(.up)
      } else {
        let current = app.cells.matching(NSPredicate(format: "hasFocus == true")).firstMatch.frame
        XCUIRemote.shared.press(current.minX < audio.frame.minX ? .right : .left)
      }
      usleep(500_000)
    }
    XCTAssertTrue(barShown() && audio.hasFocus, "«Озвучка» на панели не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    for name in ["Невафильм · Дубляж", "LostFilm · Многоголосый", "Оригинал"] {
      XCTAssertTrue(app.cells[name].firstMatch.waitForExistence(timeout: 5), "В «Озвучке» нет «\(name)»")
    }
    sleep(1)
    attach(app, "player-audio-menu")
    XCUIRemote.shared.press(.menu)
  }

  /// Profile → «Устройство»: what the server sends to this device, read-only rows (fixture device: HEVC on, 4K and
  /// HDR off). Walks down to the rows and shows one in focus.
  func testProfileDeviceRows() {
    let app = launch(["-deviceFixture", "YES"])
    let remote = XCUIRemote.shared
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { remote.press(.up); usleep(400_000) }
    let profileTab = app.buttons["Профиль"].firstMatch
    for _ in 0..<6 where !waitForFocus(profileTab, timeout: 1) { remote.press(.right) }
    XCTAssertTrue(app.staticTexts["kinofan"].firstMatch.waitForExistence(timeout: 8), "Профиль не открылся")
    let codecs = app.descendants(matching: .any).matching(identifier: "profile.device.codecs").firstMatch
    XCTAssertTrue(codecs.waitForExistence(timeout: 8), "Нет строк «Устройство»")
    XCTAssertTrue(codecs.label.contains("H.264 · HEVC"), codecs.label)
    let uhd = app.descendants(matching: .any).matching(identifier: "profile.device.uhd").firstMatch
    for _ in 0..<10 where !(uhd.hasFocus || focused(app).frame == uhd.frame) { remote.press(.down); usleep(400_000) }
    XCTAssertTrue(uhd.hasFocus || focused(app).frame == uhd.frame, "Строка 4K не берёт фокус (фокус: \(focused(app).identifier))")
    sleep(1)
    attach(app, "profile-device")
  }

  /// Under the video (docs/specs/tvos-1.3.md §15): Down opens the system info card with our «Серии» tab beside it; in
  /// the tab the focus is on the episode playing (С2 · Э4). Nothing is picked (read-only).
  /// Needs TEST_RUNNER_FIXTURE_VIDEO (a local video): AVKit shows no info panel without playback.
  func testPlayerInfoHasEpisodesTab() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else {
      throw XCTSkip("FIXTURE_VIDEO not set")
    }
    let app = launch(["-fixtureVideoURL", video])
    let about = app.buttons["main.hero.about"].firstMatch
    XCTAssertTrue(about.waitForExistence(timeout: 15), "Нет кнопки «О сериале»")
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch), "Фокус не в герое")
    XCUIRemote.shared.press(.select)
    // The hero opens the title page when the fixture's details are not at hand yet: «Продолжить» there.
    let container = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    if !container.waitForExistence(timeout: 6), primary.exists {
      XCTAssertTrue(waitForFocus(primary, timeout: 8), "«Продолжить» не в фокусе")
      XCUIRemote.shared.press(.select)
    }
    XCTAssertTrue(container.waitForExistence(timeout: 10), "Плеер не открылся")
    sleep(4)
    let tab = app.descendants(matching: .any).matching(identifier: "player.episodesTab").firstMatch
    var sawInfoCard = false
    for _ in 0..<3 where !tab.exists {
      XCUIRemote.shared.press(.down)
      sleep(2)
      // The system card first: the plot and our two buttons.
      if !sawInfoCard, app.buttons["С начала"].firstMatch.exists {
        sawInfoCard = true
        XCTAssertTrue(app.buttons["Следующая серия"].firstMatch.exists, "Нет «Следующая серия» в карточке «Инфо»")
        attach(app, "player-info-card")
      }
      if !tab.exists { XCUIRemote.shared.press(.right); sleep(2) }
    }
    XCTAssertTrue(sawInfoCard, "Нет «С начала» в карточке «Инфо»")
    attach(app, "player-info")
    XCTAssertTrue(tab.exists, "Нет вкладки «Серии» под видео (фокус: \(focusedLabel(app)))")
    let cards = app.descendants(matching: .any).matching(identifier: "player.episodesTab.card")
    let focusedCard = cards.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    for step in 0..<3 where !focusedCard.exists {
      XCUIRemote.shared.press(.down)
      sleep(1)
      attach(app, "player-down-\(step)")
    }
    XCTAssertTrue(focusedCard.exists, "Фокус не на карточке серии")
    // The episode playing: С2 · Э4, half-watched.
    XCTAssertTrue(focusedCard.label.contains("Серия 4") && "\(focusedCard.value ?? "")".contains("осталось"),
                  "Фокус не на текущей серии: \(focusedCard.label) \(focusedCard.value ?? "")")
    attach(app, "player-episodes-tab")
  }

  private func focusedLabel(_ app: XCUIApplication) -> String {
    let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    guard focused.exists else { return "" }
    // Menu rows carry their text in a child, not in their own label.
    if !focused.label.isEmpty { return focused.label }
    return focused.descendants(matching: .any).allElementsBoundByIndex.prefix(12)
      .map { $0.label.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// Typing on the system keyboard finds titles: «пац» → «Пацаны» (seeded search, offline).
  func testSearchTypingShowsResults() {
    let app = launch()
    openSearch(app)
    attach(app, "search-start")
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 8), "Нет поля поиска")
    field.typeText("пац")
    let result = app.descendants(matching: .any).matching(identifier: "search.result")
      .matching(NSPredicate(format: "label CONTAINS 'Пацаны'")).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 8), "«Пацаны» не нашлись")
    attach(app, "search-results")
  }

  /// Before typing: recent queries in big chips and «Популярное» (no small genre tiles on a TV).
  func testSearchStartShowsRecentAndPopular() {
    let app = launch(["-recentSearches", "(\"Пацаны\", \"Офис\")"])
    openSearch(app)
    XCTAssertTrue(app.buttons["Пацаны"].firstMatch.waitForExistence(timeout: 8), "Нет недавнего запроса")
    let popular = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'search.shelf'"))
      .firstMatch
    XCTAssertTrue(popular.waitForExistence(timeout: 8), "Нет «Популярного»")
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "discover.genres.all").firstMatch.exists,
                   "Жанры на ТВ не нужны в поиске")
    attach(app, "search-start-recent")
  }

  /// Down from the keyboard to a result (no kinds / filters / layout toggle in between), select opens the title,
  /// Back returns to it.
  func testSearchResultFocusAndOpen() {
    let app = launch(["-searchQuery", "пац"])
    openSearch(app)
    let result = app.descendants(matching: .any).matching(identifier: "search.result")
      .matching(NSPredicate(format: "label CONTAINS 'Пацаны'")).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 8), "Нет результата")
    for id in ["discover.filters", "discover.layout"] {
      XCTAssertFalse(app.descendants(matching: .any).matching(identifier: id).firstMatch.exists, "\(id) на ТВ не нужен")
    }
    for _ in 0..<4 where !result.hasFocus { XCUIRemote.shared.press(.down); usleep(500_000) }
    XCTAssertTrue(waitForFocus(result), "Результат не взял фокус")
    attach(app, "search-result-focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
      .waitForExistence(timeout: 8), "Страница тайтла не открылась")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(waitForFocus(result, timeout: 8), "Фокус не вернулся на результат")
  }

  /// Search by kind (docs/specs/tvos-1.3.md §11): «пац» finds one series and no movie, so there are no chips (they
  /// would say the same twice, docs/specs/tvos-1.3-ux.md) and the results stand in a «Сериалы» section.
  func testSearchGroupsKinds() {
    let app = launch(["-searchQuery", "пац"])
    openSearch(app)
    // One kind only («пац»: a series): no chips (docs/specs/tvos-1.3-ux.md), the section names the kind.
    let section = app.descendants(matching: .any).matching(identifier: "search.section.serial").firstMatch
    XCTAssertTrue(section.waitForExistence(timeout: 8), "Нет секции «Сериалы»")
    XCTAssertFalse(app.buttons["search.kind.serial"].firstMatch.exists, "Чип одного типа показан")
    XCTAssertFalse(app.buttons["search.kind.all"].firstMatch.exists, "Чип «Всё» при одном типе показан")
  }

  /// Both kinds («де»: two series, a movie), the series first as the best match; a kind chip lists that kind alone.
  func testSearchKindChipShowsOneKind() {
    let app = launch(["-searchQuery", "де"])
    openSearch(app)
    let all = app.buttons["search.kind.all"].firstMatch
    XCTAssertTrue(all.waitForExistence(timeout: 8), "Нет чипа «Всё»")
    let serial = app.buttons["search.kind.serial"].firstMatch
    let movie = app.buttons["search.kind.movie"].firstMatch
    XCTAssertTrue(serial.exists && movie.exists, "Не оба типа")
    XCTAssertLessThan(serial.frame.minX, movie.frame.minX, "Лучшее совпадение (сериал) не первым")
    XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'search.section.'")).count, 2)
    // Down from the keyboard lands on the chip under the key in focus; then left to «Всё».
    for _ in 0..<4 where !focused(app).identifier.hasPrefix("search.kind") { XCUIRemote.shared.press(.down); sleep(1) }
    XCTAssertTrue(focused(app).identifier.hasPrefix("search.kind"), "Вниз с клавиатуры не на чипы: \(focused(app).identifier)")
    for _ in 0..<3 where !all.hasFocus { XCUIRemote.shared.press(.left); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "Фокус не на чипе «Всё»")
    attach(app, "search-kinds-all")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(serial), "Фокус не на «Сериалы»")
    // docs/specs/tvos-1.3-ux.md: resting on a kind shows it, no press.
    let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: serial)
    XCTAssertEqual(XCTWaiter().wait(for: [picked], timeout: 4), .completed, "«Сериалы» не выбран фокусом")
    sleep(2)
    XCTAssertTrue(serial.hasFocus, "После смены типа фокус ушёл с «Сериалы»")
    XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'search.section.'")).count, 0,
                   "Чип типа оставил секции")
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "search.result").count, 2, "Не два сериала")
    attach(app, "search-kinds-serial")
    XCUIRemote.shared.press(.down)
    sleep(1)
    attach(app, "search-kinds-serial-selected")
  }

  /// Обзор (docs/specs/tvos-1.3.md §6): «Фильмы | Сериалы» (no «Всё»), «Фильтры» and «Что посмотреть?» on the
  /// banners; Down from the tab lands on the kinds, not on a banner; «Фильтры» opens the filter sheet, Back closes it.
  func testDiscoverBaseline() {
    let app = launch()
    openDiscover(app)
    attach(app, "discover-feed")
    let filters = app.buttons["discover.filters"].firstMatch
    XCTAssertTrue(filters.waitForExistence(timeout: 8), "Нет «Фильтры»")
    XCTAssertFalse(app.buttons["discover.type.all"].exists, "«Всё» на ТВ не нужно")
    let kind = focused(app)
    XCTAssertTrue(kind.identifier.hasPrefix("discover.type."), "Вниз с вкладки попал не на тип (фокус: \(kind.identifier))")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "discover.hero").firstMatch.exists, "Нет баннеров")
    // 10-foot sizes: chips and genre tiles readable from the sofa.
    XCTAssertGreaterThanOrEqual(app.buttons["discover.type.movie"].firstMatch.frame.height, 50, "Чипы мелкие")
    XCTAssertGreaterThanOrEqual(filters.frame.height, 50, "«Фильтры» мелкие")
    // «Что посмотреть?» (a random title) beside «Фильтры», whole; no grey «Обзор» title above the bar (the tab bar names it).
    let random = app.buttons["discover.random"].firstMatch
    XCTAssertTrue(random.exists, "Нет «Случайный»")
    XCTAssertEqual(random.frame.midY, filters.frame.midY, accuracy: 10, "«Случайный» не рядом с «Фильтры»")
    XCTAssertTrue(random.label.contains("Что посмотреть"), "Подпись кнопки: \(random.label)")
    XCTAssertGreaterThanOrEqual(random.frame.width, 180, "«Случайный» обрезан: \(random.frame)")
    let title = app.staticTexts.matching(NSPredicate(format: "label == 'Обзор'")).allElementsBoundByIndex
      .filter { $0.frame.minY > 120 || $0.frame.height > 50 }
    XCTAssertTrue(title.isEmpty, "Серый заголовок «Обзор» на месте")
    attach(app, "discover-bar")
    walkFocus(app, to: filters)
    XCTAssertTrue(waitForFocus(filters), "«Фильтры» не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "filter.genre").firstMatch
      .waitForExistence(timeout: 8), "Шторка фильтров не открылась")
    attach(app, "discover-filters-sheet")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(waitForFocus(filters, timeout: 8), "Фокус не вернулся на «Фильтры»")
    // Down from the kinds: the banner, then «Новинки» of the kind.
    XCUIRemote.shared.press(.down)
    let banner = app.descendants(matching: .any).matching(identifier: "discover.hero.banner").firstMatch
    XCTAssertTrue(waitForFocus(banner), "Баннер не в фокусе (фокус: \(focusedLabel(app)))")
    attach(app, "discover-banner")
    XCUIRemote.shared.press(.down)
    let fresh = app.descendants(matching: .any).matching(identifier: "discover.shelf.fresh").firstMatch
    XCTAssertTrue(fresh.waitForExistence(timeout: 5), "Нет «Новинок»")
    sleep(1)
    let card = focused(app).frame
    XCTAssertTrue(fresh.frame.contains(CGPoint(x: card.midX, y: card.midY)), "Вниз с баннера не на «Новинки»: \(focusedLabel(app))")
    // Down the feed to the genre tiles: big enough to read from the sofa.
    let genre = app.descendants(matching: .any).matching(identifier: "discover.genre").firstMatch
    for _ in 0..<14 where !genre.exists || !genre.isHittable { XCUIRemote.shared.press(.down); usleep(500_000) }
    attach(app, "discover-genres")
    XCTAssertTrue(genre.exists, "Нет жанров")
    XCTAssertGreaterThanOrEqual(genre.frame.height, 70, "Жанры мелкие")
  }

  /// «Сериалы» shows the series' feed: another first banner. (A seeded launch starts on «Фильмы» again.)
  func testDiscoverSeriesChangeBanner() {
    let app = launch()
    openDiscover(app)
    let banner = app.descendants(matching: .any).matching(identifier: "discover.hero.banner").firstMatch
    XCTAssertTrue(banner.waitForExistence(timeout: 8), "Нет баннера")
    let movies = banner.label
    let series = app.buttons["discover.type.serial"].firstMatch
    walkFocus(app, to: series)
    XCTAssertTrue(series.hasFocus, "«Сериалы» не в фокусе (фокус: \(focusedLabel(app)))")
    // docs/specs/tvos-1.3-ux.md: resting on a kind switches the feed, no press; the focus stays on the kind.
    let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", movies), object: banner)
    XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 8), .completed, "Баннер не сменился: \(banner.label)")
    XCTAssertTrue(series.isSelected, "«Сериалы» не выбран")
    XCTAssertTrue(banner.label.contains("О сериале"), "На баннере не сериал: \(banner.label)")
    sleep(1)
    XCTAssertTrue(series.hasFocus, "После смены ленты фокус ушёл с «Сериалы» (фокус: \(focusedLabel(app)))")
    attach(app, "discover-series")
  }

  /// Обзор (docs/specs/tvos-1.3-ux.md): a title on the banners is not repeated in «Новинки» right under them.
  func testDiscoverBannersNotRepeatedBelow() {
    let app = launch(["-fixtureCatalog", "YES"])
    openDiscover(app)
    let banners = app.descendants(matching: .any).matching(identifier: "discover.hero.banner")
    XCTAssertTrue(banners.firstMatch.waitForExistence(timeout: 8), "Нет баннера")
    let fresh = app.descendants(matching: .any).matching(identifier: "discover.shelf.fresh").firstMatch
    for _ in 0..<3 where !fresh.exists { XCUIRemote.shared.press(.down); usleep(500_000) }
    XCTAssertTrue(fresh.waitForExistence(timeout: 5), "Нет «Новинок»")
    let shelf = fresh.descendants(matching: .button).allElementsBoundByIndex.map(\.label)
    XCTAssertFalse(shelf.isEmpty, "«Новинки» пусты")
    for banner in banners.allElementsBoundByIndex {
      // The banner reads «Новинки, <name>, …»; a poster starts with the name.
      let repeated = shelf.filter { poster in
        let name = poster.components(separatedBy: ",").first ?? poster
        return !name.isEmpty && banner.label.contains(name)
      }
      XCTAssertTrue(repeated.isEmpty, "Баннер «\(banner.label)» повторён в «Новинках»: \(repeated)")
    }
    attach(app, "discover-banners-and-fresh")
  }

  /// Библиотека (docs/specs/tvos-1.3-ux.md): resting on a folder opens it, no press; the focus stays on the folder.
  func testLibraryFolderFollowsFocus() {
    let app = launch()
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCUIRemote.shared.press(.right); XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Библиотека"].firstMatch), "«Библиотека» не в фокусе")
    sleep(2)
    let folders = app.buttons.matching(identifier: "bookmarks.folder")
    XCTAssertTrue(folders.firstMatch.waitForExistence(timeout: 8), "Нет папок")
    let shownIndex = folders.allElementsBoundByIndex.firstIndex { $0.isSelected } ?? 0
    let shown = folders.element(boundBy: shownIndex)
    // Coming down from the tab lands on the open folder, whichever is nearest under the tab.
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(waitForFocus(shown), "Вниз с вкладки не на открытую папку «\(shown.label)» (фокус: \(focusedLabel(app)))")
    let goesRight = shownIndex + 1 < folders.count
    XCUIRemote.shared.press(goesRight ? .right : .left)
    let next = folders.element(boundBy: goesRight ? shownIndex + 1 : shownIndex - 1)
    XCTAssertTrue(waitForFocus(next), "Соседняя папка не в фокусе")
    let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: next)
    XCTAssertEqual(XCTWaiter().wait(for: [picked], timeout: 4), .completed, "Папка не открылась фокусом: \(next.label)")
    sleep(1)
    XCTAssertTrue(next.hasFocus, "После смены папки фокус ушёл (фокус: \(focusedLabel(app)))")
    XCTAssertFalse(shown.isSelected, "Прежняя папка осталась выбранной")
    attach(app, "library-folder-follows-focus")
  }

  /// The title page's seasons (docs/specs/tvos-1.3-ux.md): Up from the episodes lands on the shown season; resting on
  /// another one shows it, no press, and the focus stays on the tab.
  func testSeasonTabFollowsFocus() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    for _ in 0..<8 where focused(app).identifier != "episode.card" { XCUIRemote.shared.press(.down); sleep(1) }
    XCTAssertEqual(focused(app).identifier, "episode.card", "Серии не в фокусе")
    // The row opens on the episode to continue, at the right under «Случайная серия»: to the first card, under the
    // seasons.
    for _ in 0..<6 { XCUIRemote.shared.press(.left); usleep(400_000) }
    let tabs = app.buttons.matching(identifier: "mediaItem.seasonTab")
    XCTAssertGreaterThan(tabs.count, 1, "Один сезон")
    let shown = tabs.matching(NSPredicate(format: "selected == true")).firstMatch
    let shownLabel = shown.label
    XCUIRemote.shared.press(.up)
    sleep(1)
    XCTAssertEqual(focused(app).identifier, "mediaItem.seasonTab", "Вверх с серий не на сезоны (фокус: \(focusedLabel(app)))")
    XCTAssertEqual(focused(app).label, shownLabel, "Вверх с серий попал не на показанный сезон")
    XCTAssertTrue(shown.isSelected, "Сезон сменился без выбора")
    let other = tabs.allElementsBoundByIndex.first { $0.label != shownLabel }!
    let otherLabel = other.label
    XCUIRemote.shared.press(other.frame.midX < shown.frame.midX ? .left : .right)
    let target = tabs.matching(NSPredicate(format: "label == %@", otherLabel)).firstMatch
    XCTAssertTrue(waitForFocus(target), "Другой сезон не в фокусе")
    let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: target)
    XCTAssertEqual(XCTWaiter().wait(for: [picked], timeout: 4), .completed, "Сезон не сменился фокусом")
    sleep(1)
    XCTAssertTrue(target.hasFocus, "После смены сезона фокус ушёл (фокус: \(focusedLabel(app)))")
    attach(app, "season-follows-focus")
  }

  /// «Подборки» on Обзор (docs/specs/tvos-1.3.md §8): 16:9 covers 430 pt wide with the name and the views under them.
  func testCollectionsAreWideCards() {
    let app = launch()
    openDiscover(app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    func onCollection() -> Bool { focused(app).label.contains("тыс") }
    for _ in 0..<10 where !onCollection() { XCUIRemote.shared.press(.down); usleep(500_000) }
    XCTAssertTrue(onCollection(), "Подборка не в фокусе (фокус: \(focusedLabel(app)))")
    let card = focused(app)
    XCTAssertEqual(card.frame.width, 430, accuracy: 50, "Ширина подборки: \(card.frame)")
    XCTAssertTrue(card.label.contains("тыс"), "Нет просмотров в подписи: \(card.label)")
    sleep(1)
    attach(app, "discover-collections")
  }

  /// At the end of Обзор the other kinds' tiles: «Документальные фильмы» opens its catalog (named in big letters,
  /// with its order and count; the fixture has no documentaries, so it is empty), Back returns to the feed.
  func testKindChipOpensCatalog() {
    let app = launch(["-fixtureCatalog", "YES"])
    openDiscover(app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    let tile = app.buttons["discover.kind.documovie"].firstMatch
    for _ in 0..<20 where !(tile.exists && tile.hasFocus) {
      XCUIRemote.shared.press(tile.exists && focused(app).frame.midY > tile.frame.minY ? .left : .down)
      usleep(500_000)
    }
    XCTAssertTrue(tile.hasFocus, "Плитка «Документальные фильмы» не в фокусе (фокус: \(focusedLabel(app)))")
    XCTAssertGreaterThanOrEqual(tile.frame.height, 150, "Плитка мелкая: \(tile.frame)")
    attach(app, "discover-more-kinds")
    XCUIRemote.shared.press(.select)
    let title = app.staticTexts["discover.catalog.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "Каталог не открылся")
    XCTAssertTrue(title.label.contains("Документальн"), "Заголовок каталога: \(title.label)")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "discover.sort").firstMatch.exists, "Нет порядка")
    sleep(1)
    attach(app, "discover-kind-catalog")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "discover.hero").firstMatch.waitForExistence(timeout: 8),
                  "«Назад» не вернул ленту")
  }

  /// The filter sheet applies at once: Качество 4K narrows the movies to three; Back closes, the chip shows.
  func testFilterSheetAppliesAtOnce() {
    let app = launch(["-fixtureCatalog", "YES", "-searchType", "movie"])
    openDiscover(app)
    let results = app.descendants(matching: .any).matching(identifier: "search.result")
    XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 8), "Каталог фильмов не открылся")
    let filters = app.buttons["discover.filters"].firstMatch
    walkFocus(app, to: filters)
    XCUIRemote.shared.press(.select)
    let quality = app.descendants(matching: .any).matching(identifier: "filter.quality").firstMatch
    XCTAssertTrue(quality.waitForExistence(timeout: 8), "Нет строки «Качество»")
    for _ in 0..<10 where !focusedLabel(app).contains("Качество") && !quality.hasFocus {
      XCUIRemote.shared.press(.down); usleep(400_000)
    }
    XCUIRemote.shared.press(.select)
    sleep(1)
    for _ in 0..<6 where focusedLabel(app) != "4K" { XCUIRemote.shared.press(.down); usleep(400_000) }
    XCTAssertEqual(focusedLabel(app), "4K", "Не дошли до 4K")
    attach(app, "filter-quality-menu")
    XCUIRemote.shared.press(.select)
    sleep(1)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(waitForFocus(filters, timeout: 8), "Фокус не вернулся на «Фильтры»")
    XCTAssertTrue(app.buttons["discover.activeFilter"].firstMatch.waitForExistence(timeout: 5), "Нет чипа фильтра")
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 3"), object: results)
    XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 6), .completed, "Найдено \(results.count), ждали 3")
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "search.result")
      .matching(NSPredicate(format: "label CONTAINS 'Плетёный'")).firstMatch.exists, "Не-4K фильм остался")
    attach(app, "filter-applied")
  }

  /// Sign-in on a TV (fixed offline codes, no account touched): the big code, the address, the QR code, waiting with
  /// a countdown, «Получить новый код» in focus, no «Активировать» (a TV cannot open the site). Back keeps it.
  func testActivationShowsCodeAndQR() {
    let app = launch(["-fixtureActivation", "YES"])
    let code = app.descendants(matching: .any).matching(identifier: "auth.code").firstMatch
    XCTAssertTrue(code.waitForExistence(timeout: 10), "Нет экрана активации")
    let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '8K3QXT'"), object: code)
    XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 6), .completed, "Код: \(code.label)")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "auth.qr").firstMatch.exists, "Нет QR-кода")
    XCTAssertTrue(app.staticTexts["kino.pub/device"].exists, "Нет адреса")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "auth.status").firstMatch.label.contains("Ждём"),
                  "Нет статуса ожидания")
    XCTAssertFalse(app.buttons["auth.activate"].exists, "«Активировать» на ТВ не нужна")
    XCTAssertTrue(waitForFocus(app.buttons["auth.newCode"].firstMatch, timeout: 5), "«Получить новый код» не в фокусе")
    attach(app, "activation")
    XCUIRemote.shared.press(.menu)
    sleep(2)
    XCTAssertTrue(code.exists, "«Назад» закрыл экран активации")
  }

  /// A code that ran out says so; «Получить новый код» brings the next one and waiting again.
  func testExpiredCodeOffersNewCode() {
    let app = launch(["-fixtureActivation", "YES", "-fixtureActivationExpiresIn", "4"])
    let status = app.descendants(matching: .any).matching(identifier: "auth.status").firstMatch
    let expired = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'устарел'"), object: status)
    XCTAssertEqual(XCTWaiter.wait(for: [expired], timeout: 15), .completed, "Код не устарел")
    attach(app, "activation-expired")
    let newCode = app.buttons["auth.newCode"].firstMatch
    XCTAssertTrue(waitForFocus(newCode, timeout: 5), "«Получить новый код» не в фокусе")
    XCUIRemote.shared.press(.select)
    let code = app.descendants(matching: .any).matching(identifier: "auth.code").firstMatch
    let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '4ZP7MN'"), object: code)
    XCTAssertEqual(XCTWaiter.wait(for: [next], timeout: 6), .completed, "Новый код: \(code.label)")
    XCTAssertTrue(status.label.contains("Ждём"), "Не ждём снова: \(status.label)")
  }

  /// A `kinopub://item/…` link (990001 = the fixture «Пацаны»; the Top Shelf's «select») opens the title page over Home; Back returns to Home.
  /// The link comes as `-openURL` (DEBUG, the same path as `onOpenURL`): `XCUIApplication.open` relaunches the app
  /// without the fixtures and the read-only guard.
  func testDeepLinkOpensTitle() {
    let app = launch(["-openURL", "kinopub://item/990001"])
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 15), "Страница тайтла не открылась")
    XCTAssertTrue(title.label.contains("Пацаны"), "Открылся не тот тайтл: \(title.label)")
    attach(app, "deeplink-title")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(title.waitForNonExistence(timeout: 8), "«Назад» не вернул на Главную")
    XCTAssertTrue(app.buttons["Главная"].firstMatch.exists, "Нет вкладки «Главная»")
  }

  /// The Top Shelf (the extension reads the snapshot the app saved): «Продолжить» with the fixture titles above the
  /// KinoPub icon; selecting a card brings the same running app back on that title's page.
  func testTopShelfShowsContinueAndOpensTitle() {
    let (app, home) = focusKinoPubIcon()
    // «Пацаны · С2 · Э4»: the «Продолжить» card (a title shows in one row only).
    let card = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Пацаны'")).firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 15), "На полке нет «Продолжить»")
    attach(app, "topshelf")
    XCUIRemote.shared.press(.up)
    sleep(1)
    XCUIRemote.shared.press(.select)
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 15), "Карточка полки не открыла тайтл")
    // The name may come a moment after the page (the link's item is loaded first).
    let named = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Пацаны'"), object: title)
    XCTAssertEqual(XCTWaiter().wait(for: [named], timeout: 8), .completed, "Открылся не тот тайтл: \(title.label)")
  }

  /// After «Продолжить» the Top Shelf has «Новые серии» and the first bookmark folder («Смотрю»), as posters; a
  /// title shows once. The system puts the rows one after another: the remote walks right through them.
  func testTopShelfShowsNewEpisodesAndBookmarkRows() {
    let (app, home) = focusKinoPubIcon()
    let any = home.descendants(matching: .any)
    XCTAssertTrue(any.matching(NSPredicate(format: "label BEGINSWITH 'Пацаны'")).firstMatch.waitForExistence(timeout: 15),
                  "На полке нет «Продолжить»")
    XCUIRemote.shared.press(.up)
    sleep(1)
    // The system lays the rows side by side, each under its title: walk right past «Продолжить».
    let newEpisodes = any.matching(NSPredicate(format: "label == 'Новые серии'")).firstMatch
    let folder = any.matching(NSPredicate(format: "label == 'Смотрю'")).firstMatch
    var labels = Set<String>()
    var sawNew = false
    var stepsInFolder = 0
    // On to the folder's posters (its title shows a step before them).
    for _ in 0..<20 where stepsInFolder < 3 {
      XCUIRemote.shared.press(.right)
      usleep(700_000)
      labels.formUnion(any.matching(NSPredicate(format: "label BEGINSWITH 'Пацаны'")).allElementsBoundByIndex.map(\.label))
      if newEpisodes.exists, !sawNew { sawNew = true; XCUIRemote.shared.press(.right); sleep(1); attach(app, "topshelf-new-episodes") }
      if folder.exists { stepsInFolder += 1 }
    }
    sleep(1)
    attach(app, "topshelf-bookmarks")
    XCTAssertTrue(sawNew, "Нет ряда «Новые серии»")
    XCTAssertTrue(folder.exists, "Нет ряда закладок «Смотрю»")
    // One «Пацаны» card only (the poster rows have no episode label): it is in «Продолжить».
    XCTAssertEqual(labels, ["Пацаны · С2 · Э4"], "«Пацаны» не только в «Продолжить»: \(labels)")
    XCUIRemote.shared.press(.home)
  }

  /// The app launched on fixtures (Home saves the Top Shelf), then the TV home screen with the KinoPub icon in focus.
  private func focusKinoPubIcon() -> (XCUIApplication, XCUIApplication) {
    let app = launch()
    XCTAssertTrue(app.buttons["Главная"].firstMatch.waitForExistence(timeout: 15), "Приложение не запустилось")
    sleep(3)  // «Продолжить», «Новые серии» and the folder are saved for the Top Shelf once Home shows them
    XCUIRemote.shared.press(.home)
    let home = XCUIApplication(bundleIdentifier: "com.apple.HeadBoard")
    let icon = home.descendants(matching: .any).matching(NSPredicate(format: "label == 'KinoPub'")).firstMatch
    XCTAssertTrue(icon.waitForExistence(timeout: 10), "Нет значка KinoPub на главном экране")
    let focus = home.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    for _ in 0..<8 where focus.label != "KinoPub" {
      XCUIRemote.shared.press(focus.frame.midX < icon.frame.midX ? .right : .left)
      sleep(1)
    }
    XCTAssertEqual(focus.label, "KinoPub", "Значок KinoPub не в фокусе")
    return (app, home)
  }

  /// The title page's episodes on a TV: one row of 16:9 cards (not the iPad's two-column list), the «Серии» header
  /// fully above the focused card.
  func testTitleEpisodesRowIsCards() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    var card = focused(app)
    for _ in 0..<8 where card.identifier != "episode.card" {
      XCUIRemote.shared.press(.down)
      sleep(1)
      card = focused(app)
    }
    XCTAssertEqual(card.identifier, "episode.card", "Фокус не дошёл до серий")
    sleep(1)
    attach(app, "title-episodes")
    let frame = card.frame
    let cards = app.descendants(matching: .any).matching(identifier: "episode.card").allElementsBoundByIndex
    // The row opens on the episode to continue (С2 · Э4): its neighbours on either side.
    let sameRow = cards.filter { abs($0.frame.minY - frame.minY) < 40 && ($0.frame.minX >= frame.maxX || $0.frame.maxX <= frame.minX) }
    XCTAssertGreaterThanOrEqual(sameRow.count, 2, "Серии не одним рядом")
    if let next = sameRow.first {  // the button's frame: the 420 card, perhaps with room for its focus lift
      XCTAssertEqual(next.frame.width, 440, accuracy: 40, "Серия не карточкой 16:9: \(next.frame)")
    }
    let header = app.descendants(matching: .any).matching(identifier: "mediaItem.episodes.header").firstMatch
    XCTAssertTrue(header.exists, "Нет заголовка «Серии»")
    XCTAssertGreaterThanOrEqual(header.frame.minY, 0, "Заголовок «Серии» ушёл за край")
    XCTAssertLessThanOrEqual(header.frame.maxY, frame.minY, "Заголовок «Серии» наезжает на карточку")
  }

  /// The episode to continue (С2 · Э4, half-watched) carries a white «Продолжить» capsule on its picture, and the row
  /// opens on it (docs/specs/tvos-1.3.md §10).
  func testTitleUpNextEpisodeHasBadge() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    var card = focused(app)
    for _ in 0..<8 where card.identifier != "episode.card" {
      XCUIRemote.shared.press(.down)
      sleep(1)
      card = focused(app)
    }
    XCTAssertEqual(card.identifier, "episode.card", "Фокус не дошёл до серий")
    XCTAssertTrue(card.label.contains("Серия 4"), "Ряд открылся не на серии к просмотру: \(card.label)")
    XCTAssertTrue(card.label.contains("Продолжить"), "VoiceOver не читает «Продолжить» у серии: \(card.label)")
    let badges = app.descendants(matching: .any).matching(identifier: "episode.badge")
    XCTAssertEqual(badges.count, 1, "Капсула не на одной серии")
    XCTAssertEqual(badges.firstMatch.label, "Продолжить")
    attach(app, "title-episodes-badge")
  }

  /// A movie with nothing to play («Одиссея»): «Видео пока нет» is plain text on the bookmarks' centre line, not a
  /// button (a dimmed one read as broken), and the focus never lands on it; the plot is in the name's column, as a
  /// series' (docs/specs/tvos-title-header-redo.md), plain text as it fits its lines.
  func testMovieWithoutVideoHeader() {
    let app = launch(["-openURL", "kinopub://item/990002"])
    let title = app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 15), "Страница фильма не открылась")
    let caption = app.descendants(matching: .any)
      .matching(NSPredicate(format: "(identifier == 'mediaItem.primary' OR identifier == 'title.noVideo') AND label == 'Видео пока нет'"))
      .firstMatch
    let bookmarks = app.descendants(matching: .any).matching(identifier: "mediaItem.bookmarks").firstMatch
    XCTAssertTrue(caption.waitForExistence(timeout: 8) && bookmarks.exists, "Нет «Видео пока нет» или закладок")
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == 'Видео пока нет'")).firstMatch.exists,
                   "«Видео пока нет» всё ещё кнопка")
    // The focus starts on the bookmarks (the menu's focused element is its own, unnamed one, in the same frame);
    // Left finds nothing to land on.
    func bookmarksFocused() -> Bool { focused(app).frame.midX.distance(to: bookmarks.frame.midX).magnitude < 4 }
    for _ in 0..<8 where !bookmarksFocused() { sleep(1) }
    XCTAssertTrue(bookmarksFocused(), "Закладки не в фокусе: \(focused(app).frame) / \(bookmarks.frame)")
    XCUIRemote.shared.press(.left)
    sleep(1)
    XCTAssertTrue(bookmarksFocused(), "Фокус ушёл с закладок влево: \(focused(app).frame)")
    XCTAssertFalse(caption.hasFocus, "«Видео пока нет» взяло фокус")
    // The plot fits its three lines: plain text, no focus.
    let plot = app.staticTexts["title.plot"].firstMatch
    XCTAssertTrue(plot.exists, "Нет описания")
    XCTAssertFalse(app.buttons["title.plot.more"].exists, "Короткое описание берёт фокус")
    XCTAssertEqual(plot.frame.minX, title.frame.minX, accuracy: 12, "Описание не в колонке названия: \(plot.frame) / \(title.frame)")
    XCTAssertLessThan(plot.frame.maxY, bookmarks.frame.minY, "Описание не над кнопками: \(plot.frame)")
    attach(app, "movie-header-rest")
    // Up past the plot to the tabs, so the bookmarks rest at their own size.
    XCUIRemote.shared.press(.up)
    sleep(2)
    XCTAssertEqual(caption.frame.midY, bookmarks.frame.midY, accuracy: 4, "«Видео пока нет» \(caption.frame) не на одной линии с закладками \(bookmarks.frame)")
    XCTAssertLessThan(caption.frame.maxX, bookmarks.frame.minX, "«Видео пока нет» не слева от закладок")
    XCTAssertFalse(bookmarksFocused(), "«Вверх» с закладок никуда не ушёл")
    attach(app, "movie-header")
  }

  /// TVmaze's dates (docs/specs/tvos-1.3.md §17, fixture `-tvmazeSchedule YES`): the release line and «Даты: TVmaze»
  /// in the header, «Серия 4 · …» with the date on the cards, the episodes still to come at the end of the row.
  func testTitleShowsReleaseDates() {
    let app = launch(["-tvmazeSchedule", "YES", "-fixtureFixedDates", "YES", "-openURL", "kinopub://item/990001"])
    let release = app.descendants(matching: .any).matching(identifier: "title.release").firstMatch
    XCTAssertTrue(release.waitForExistence(timeout: 15), "Нет строки выхода серий")
    XCTAssertTrue(release.label.contains("С2 · Э7"), "Строка выхода не о С2 · Э7: \(release.label)")
    XCTAssertTrue(release.label.contains("скоро появится"), "Вышедшая серия не «скоро появится»: \(release.label)")
    XCTAssertTrue(app.staticTexts["Даты: TVmaze"].firstMatch.exists, "Нет атрибуции «Даты: TVmaze»")
    attach(app, "title-release")
    var card = focused(app)
    for _ in 0..<8 where card.identifier != "episode.card" {
      XCUIRemote.shared.press(.down)
      sleep(1)
      card = focused(app)
    }
    XCTAssertEqual(card.identifier, "episode.card", "Фокус не дошёл до серий")
    XCTAssertTrue(card.label.contains("Серия 4"), "Ряд открылся не на серии к просмотру: \(card.label)")
    // С2 · Э4 → Э5, Э6, then the first one to come (С2 · Э7, aired yesterday).
    for _ in 0..<6 where focused(app).identifier != "episode.upcoming" { XCUIRemote.shared.press(.right); sleep(1) }
    let upcoming = focused(app)
    XCTAssertEqual(upcoming.identifier, "episode.upcoming", "Фокус не дошёл до будущих серий")
    XCTAssertTrue(upcoming.label.contains("Серия 7") && upcoming.label.contains("Скоро появится"),
                  "Первая будущая не «Серия 7 · Скоро появится»: \(upcoming.label)")
    attach(app, "title-upcoming")
    XCUIRemote.shared.press(.right)
    sleep(1)
    XCTAssertTrue(focused(app).label.contains("Ещё не вышла"), "Вторая будущая не «Ещё не вышла»: \(focused(app).label)")
  }

  /// Without the fixture's schedule the header says nothing about dates.
  func testTitleWithoutScheduleHasNoReleaseLine() {
    let app = launch(["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 15))
    sleep(2)
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "title.release").firstMatch.exists)
    XCTAssertFalse(app.staticTexts["Даты: TVmaze"].firstMatch.exists)
    XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "episode.upcoming").count, 0)
  }

  /// «Режиссёр и актёры» on a TV: name chips at chip size (56), labels on one line, under a page-section title.
  func testTitlePeopleChipsReadable() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    let current = walkToPeople(app)
    XCTAssertEqual(current.identifier, "title.person", "Фокус не дошёл до актёров")
    attach(app, "title-people")
    XCTAssertGreaterThanOrEqual(current.frame.height, 50, "Чип актёра мелкий: \(current.frame)")
    let label = app.staticTexts["В ролях"].firstMatch
    XCTAssertTrue(label.exists, "Нет подписи «В ролях»")
    XCTAssertLessThan(label.frame.height, 60, "«В ролях» переносится: \(label.frame)")
  }

  /// Down from the cast reaches «Похожее» (a poster under its title), and Up comes back to a cast chip.
  func testTitleFocusWalksPeopleToSimilarAndBack() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    var current = walkToPeople(app)
    XCTAssertEqual(current.identifier, "title.person", "Фокус не дошёл до актёров")
    let similarTitle = app.staticTexts["Похожее"].firstMatch
    XCTAssertTrue(similarTitle.exists, "Нет полки «Похожее»")
    for _ in 0..<3 where current.identifier == "title.person" {
      XCUIRemote.shared.press(.down); sleep(1); current = focused(app)
    }
    XCTAssertNotEqual(current.identifier, "title.person", "Фокус не ушёл с актёров вниз")
    XCTAssertGreaterThan(current.frame.minY, similarTitle.frame.minY, "Фокус не на полке «Похожее»: \(current.frame)")
    XCTAssertGreaterThanOrEqual(similarTitle.frame.minY, 0, "Заголовок «Похожее» ушёл за верх экрана")
    attach(app, "title-similar")
    XCUIRemote.shared.press(.up); sleep(1)
    XCTAssertEqual(focused(app).identifier, "title.person", "«Вверх» с «Похожего» не вернул на актёров")
  }

  /// A cast chip opens the person's titles, offline too (`DesignFixtures.filmography`): at least one poster, not the
  /// silent server's error.
  func testCastChipOpensPersonTitles() {
    let app = openTitleFromHero()
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    let chip = walkToPeople(app)
    XCTAssertEqual(chip.identifier, "title.person", "Фокус не дошёл до актёров")
    let name = chip.label
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "person.grid").firstMatch.waitForExistence(timeout: 8),
                  "Страница «\(name)» не открылась")
    let poster = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Пацаны' OR label BEGINSWITH 'Сердце зверя'")).firstMatch
    XCTAssertTrue(poster.waitForExistence(timeout: 8), "На странице «\(name)» нет постеров")
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "pagedItems.error").firstMatch.exists,
                   "На странице «\(name)» ошибка")
    attach(app, "person-titles")
  }

  /// «Библиотека» and «Профиль» open from the tab bar; screenshots for the board sweep (no grey nav title).
  func testLibraryAndProfileTabs() {
    let app = launch()
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    XCUIRemote.shared.press(.right); XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Библиотека"].firstMatch), "«Библиотека» не в фокусе")
    sleep(3)
    attach(app, "library")
    XCTAssertFalse(app.staticTexts["Закладки"].exists, "Серый заголовок «Закладки» над экраном")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Профиль"].firstMatch), "«Профиль» не в фокусе")
    sleep(3)
    attach(app, "profile")
    XCTAssertTrue(app.staticTexts["kinofan"].exists, "Профиль не открылся")
    XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Загрузки'")).firstMatch.exists, "На ТВ нет загрузок, а раздел есть")
  }

  /// Home, Обзор and Библиотека start their content at the same 80 pt from the screen's edge (before 1.3 Обзор and
  /// Библиотека stood at 160: the system's overscan margin plus their own). Posters have no platter on a TV, so a
  /// poster's frame is its artwork.
  func testTabsShareSideMargin() {
    let app = launch()
    let continueTitle = app.staticTexts["continueWatching.title"].firstMatch
    XCTAssertTrue(continueTitle.waitForExistence(timeout: 15), "Нет полки «Продолжить»")
    XCTAssertEqual(continueTitle.frame.minX, 80, accuracy: 2, "Поле Главной")
    openDiscover(app)
    sleep(2)
    attach(app, "margin-discover")
    XCTAssertEqual(leftmostPosterX(app), 80, accuracy: 2, "Поле Обзора")
    let discover = app.buttons["Обзор"].firstMatch
    for _ in 0..<6 where !discover.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Библиотека"].firstMatch), "«Библиотека» не в фокусе")
    let poster = app.buttons["bookmarks.poster"].firstMatch
    XCTAssertTrue(poster.waitForExistence(timeout: 10), "Нет закладок")
    sleep(2)
    attach(app, "margin-library")
    XCTAssertEqual(poster.frame.minX, 80, accuracy: 2, "Поле Библиотеки")
  }

  /// A focused «Продолжить» card lifts its frame as a poster does (docs/specs/tvos-1.3.md §12a): no platter, so the
  /// focused button is exactly as big as a card at rest (the system platter made it 34 pt wider on every side), and
  /// the lifted card stays under the shelf's title.
  func testContinueCardLiftsWithoutPlatter() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES"])
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    XCUIRemote.shared.press(.down)
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    let focusedCard = cards.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(focusedCard.waitForExistence(timeout: 5), "Карточка «Продолжить» не в фокусе: \(focused(app).identifier)")
    sleep(2)  // the lift's animation settles
    attach(app, "continue-focused")
    let frame = focusedCard.frame
    let resting = cards.matching(NSPredicate(format: "hasFocus == false")).firstMatch
    XCTAssertTrue(resting.exists, "Нет второй карточки «Продолжить»")
    XCTAssertEqual(frame.width, 430, accuracy: 1, "Карточка в фокусе в рамке шире самой карточки: \(frame)")
    XCTAssertEqual(frame.size, resting.frame.size, "Карточка в фокусе \(frame) и в покое \(resting.frame) разного размера")
    XCTAssertEqual(frame.minY, resting.frame.minY, accuracy: 1, "Карточка в фокусе сдвинулась: \(frame)")
    // The system lift grows a card of this size by about 16 pt up: it must stop below the title.
    let title = app.staticTexts["continueWatching.title"].firstMatch
    XCTAssertTrue(title.exists, "Нет заголовка «Продолжить»")
    XCTAssertGreaterThanOrEqual(frame.minY - 20, title.frame.maxY,
                                "Поднятая карточка \(frame) заходит на заголовок \(title.frame)")
  }

  /// «Продолжить › Все» on a TV (docs/specs/tvos-1.3.md §12a): the list's rows at a TV's sizes under a wall's big name
  /// and count, the switch at the far end. A focused row has no platter (it stays as wide as one at rest), «О сериале»
  /// beside it is a button of its own, Up from the first row reaches the switch and resting on «Сериалы» filters.
  func testContinueAllIsTVList() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES"])
    let remote = XCUIRemote.shared
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    remote.press(.down)
    let all = app.buttons["main.continue.all"].firstMatch
    XCTAssertTrue(all.waitForExistence(timeout: 5), "Нет «Все ›» у «Продолжить»")
    for _ in 0..<12 where !all.hasFocus {
      remote.press(focused(app).frame.maxX < all.frame.midX ? .right : .up)
      usleep(500_000)
    }
    XCTAssertTrue(waitForFocus(all), "«Все ›» у «Продолжить» не в фокусе (фокус: \(focused(app).label))")
    remote.press(.select)
    let title = app.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "«Продолжить › Все» не открылась")
    XCTAssertEqual(title.label, "Продолжить")
    XCTAssertGreaterThan(title.frame.height, 60, "Название не крупное: \(title.frame)")
    let subtitle = app.staticTexts["wall.subtitle"].firstMatch
    XCTAssertTrue(subtitle.label.hasSuffix("по дате просмотра"), "Подзаголовок: \(subtitle.label)")
    let rows = app.buttons.matching(identifier: "continue.row")
    let focusedRow = rows.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(focusedRow.waitForExistence(timeout: 5), "Строка не в фокусе: \(focused(app).identifier)")
    // A lazy list: only the rows on screen exist, never more than the count says.
    let total = Int(subtitle.label.split(separator: " ").first ?? "") ?? 0
    XCTAssertGreaterThanOrEqual(total, rows.count, "Число \(subtitle.label) меньше строк \(rows.count)")
    sleep(2)
    attach(app, "continue-all-list")
    let resting = rows.matching(NSPredicate(format: "hasFocus == false")).firstMatch
    XCTAssertEqual(focusedRow.frame.width, resting.frame.width, accuracy: 2,
                   "Строка в фокусе \(focusedRow.frame) шире строки в покое \(resting.frame) (платтер?)")
    XCTAssertEqual(focusedRow.frame.minX, 80, accuracy: 4, "Строка не на поле 80: \(focusedRow.frame)")
    let page = app.buttons.matching(identifier: "continue.row.page").firstMatch
    XCTAssertGreaterThan(page.frame.minX, focusedRow.frame.maxX, "«О сериале» не справа от строки")
    XCTAssertTrue(page.label == "О сериале" || page.label == "О фильме", "Подпись второй кнопки: \(page.label)")
    XCTAssertFalse(app.buttons["continue.row.play"].exists, "Отдельная «Смотреть» осталась: строка сама играет")
    // One unit (docs/specs/tvos-1.3-polish.md): the page's button right after the text, not at the screen's far end,
    // and the date in the row's line, not a word of its own at the end.
    XCTAssertLessThan(page.frame.minX - focusedRow.frame.maxX, 80, "«О сериале» оторван от строки: \(page.frame) / \(focusedRow.frame)")
    XCTAssertLessThan(page.frame.maxX, 1600, "«О сериале» у края экрана: \(page.frame)")
    XCTAssertTrue(focusedRow.label.contains("сегодня") || focusedRow.label.contains("вчера") || focusedRow.label.contains("дек"),
                  "В строке нет даты просмотра: \(focusedRow.label)")
    remote.press(.right)
    XCTAssertTrue(waitForFocus(page), "«О сериале» не берёт фокус (фокус: \(focused(app).identifier))")
    attach(app, "continue-all-page")
    remote.press(.left)
    remote.press(.up)
    let switches = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'continue.filter.'"))
    XCTAssertEqual(switches.count, 3, "Нет переключателя Все / Сериалы / Фильмы")
    let allChip = app.buttons["continue.filter.all"].firstMatch
    // Coming up from the rows lands on the shown kind, so it switches nothing.
    XCTAssertTrue(waitForFocus(allChip), "Вверх с первой строки не попал на выбранное «Все»: \(focused(app).identifier)")
    XCTAssertGreaterThan(allChip.frame.minX, title.frame.maxX, "Переключатель не справа от названия")
    let movieRows = rows.matching(NSPredicate(format: "NOT (label CONTAINS 'Сезон')"))
    XCTAssertGreaterThan(movieRows.count, 0, "Во «Все» нет фильмов")
    // docs/specs/tvos-1.3-ux.md: the kind the focus rests on is picked, without a press, and the focus stays on it.
    remote.press(.right)
    let seriesChip = app.buttons["continue.filter.series"].firstMatch
    XCTAssertTrue(waitForFocus(seriesChip), "«Сериалы» не в фокусе")
    let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: seriesChip)
    XCTAssertEqual(XCTWaiter().wait(for: [picked], timeout: 4), .completed, "«Сериалы» не выбрался фокусом")
    sleep(1)
    XCTAssertTrue(seriesChip.hasFocus, "После смены фокус ушёл с «Сериалы» (фокус: \(focused(app).identifier))")
    XCTAssertGreaterThan(rows.count, 0, "«Сериалы» пусто")
    XCTAssertEqual(movieRows.count, 0, "«Сериалы» не отфильтровали фильмы")
    attach(app, "continue-all-series")
  }

  /// «Продолжить › Все» (docs/specs/tvos-1.3-ux.md): a press on a row plays the title where it was left, at once, not
  /// its page; Back returns to the same row; «О сериале» beside the row opens the page.
  func testContinueRowPlaysAndPageIsBeside() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES", "-fixtureResumePlays", "YES"])
    let remote = XCUIRemote.shared
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    remote.press(.down)
    let all = app.buttons["main.continue.all"].firstMatch
    XCTAssertTrue(all.waitForExistence(timeout: 5), "Нет «Все ›» у «Продолжить»")
    for _ in 0..<12 where !all.hasFocus {
      remote.press(focused(app).frame.maxX < all.frame.midX ? .right : .up)
      usleep(500_000)
    }
    XCTAssertTrue(waitForFocus(all), "«Все ›» у «Продолжить» не в фокусе")
    remote.press(.select)
    let row = app.buttons.matching(identifier: "continue.row").matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 8), "Строка не в фокусе: \(focused(app).identifier)")
    let label = row.label
    remote.press(.select)
    let container = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    XCTAssertTrue(container.waitForExistence(timeout: 20), "Строка не включила плеер")
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch.exists,
                   "Открылась страница тайтла, а не плеер")
    attach(app, "continue-row-player")
    for _ in 0..<3 where container.exists {
      remote.press(.menu)
      _ = container.waitForNonExistence(timeout: 3)
    }
    XCTAssertFalse(container.exists, "«Назад» не закрыл плеер")
    let back = app.buttons.matching(identifier: "continue.row").matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 8), "После плеера фокус не на строке: \(focused(app).identifier)")
    XCTAssertEqual(back.label, label, "После плеера фокус на другой строке")
    remote.press(.right)
    let page = app.buttons["continue.row.page"].firstMatch
    XCTAssertTrue(waitForFocus(page), "«О сериале» не в фокусе")
    remote.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
      .waitForExistence(timeout: 10), "«О сериале» не открыл страницу")
  }

  /// «Новые серии › Все» (docs/specs/tvos-1.3-ux.md): a press on a row plays the next episode, «О сериале» beside it
  /// opens the page.
  func testNewEpisodesRowPlays() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES", "-fixtureResumePlays", "YES"])
    let remote = XCUIRemote.shared
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let all = app.descendants(matching: .any).matching(identifier: "main.newEpisodes.all").firstMatch
    for _ in 0..<10 where !(all.exists && focused(app).frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(all.exists, "Нет «Все ›» у «Новые серии»")
    for _ in 0..<20 where all.exists && focused(app).frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    for _ in 0..<3 where !all.hasFocus { remote.press(.up); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе (фокус: \(focusedLabel(app)))")
    remote.press(.select)
    let row = app.buttons.matching(identifier: "newEpisodesList.card").matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 8), "Строка не в фокусе: \(focused(app).identifier)")
    // The seeded title pages have two seasons of six episodes: the show whose next episode is С2 · Э2 can play.
    for _ in 0..<4 where !row.label.contains("Сезон 2, серия 2") { remote.press(.down); usleep(600_000) }
    XCTAssertTrue(row.label.contains("Сезон 2, серия 2"), "Нет строки со следующей С2 · Э2: \(row.label)")
    let page = app.buttons["newEpisodesList.page"].firstMatch
    XCTAssertEqual(page.label, "О сериале")
    XCTAssertFalse(app.buttons["newEpisodesList.play"].exists, "Отдельная «Смотреть» осталась")
    remote.press(.select)
    let container = app.descendants(matching: .any).matching(identifier: "player.container").firstMatch
    XCTAssertTrue(container.waitForExistence(timeout: 20), "Строка не включила следующую серию")
    attach(app, "new-episodes-row-player")
    for _ in 0..<3 where container.exists {
      remote.press(.menu)
      _ = container.waitForNonExistence(timeout: 3)
    }
    XCTAssertFalse(container.exists, "«Назад» не закрыл плеер")
  }

  /// Pages pushed on a TV name themselves in big letters at the screen's margin, never in the system's grey centred bar
  /// title: «Жанры» (its coloured cards, whole names), a collection, a person's titles.
  func testPushedPagesNameThemselves() {
    let app = launch()
    openDiscover(app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    for _ in 0..<16 where focused(app).identifier != "discover.genre" { XCUIRemote.shared.press(.down); usleep(500_000) }
    let all = app.buttons["discover.genres.all"].firstMatch
    for _ in 0..<20 where all.exists && focused(app).frame.maxX < all.frame.minX { XCUIRemote.shared.press(.right); usleep(400_000) }
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(waitForFocus(all), "«Все ›» жанров не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    let title = app.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "«Жанры» без крупного названия")
    XCTAssertEqual(title.label, "Жанры")
    XCTAssertEqual(title.frame.minX, 80, accuracy: 4, "Название не на поле 80: \(title.frame)")
    XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Жанры'")).count, 1, "Название дважды")
    let tile = app.buttons.matching(identifier: "discover.genre").firstMatch
    XCTAssertTrue(tile.waitForExistence(timeout: 5), "Нет плиток жанров")
    XCTAssertGreaterThanOrEqual(tile.frame.height, 150, "Плитка мелкая: \(tile.frame)")
    attach(app, "genres-wall")
    XCUIRemote.shared.press(.menu)
    sleep(1)
    XCUIRemote.shared.press(.menu)
    // A person: the name in big letters, «Актёр · 1 тайтл» under it.
    let titleApp = openTitleFromHero()
    XCTAssertTrue(titleApp.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch.waitForExistence(timeout: 10))
    let chip = walkToPeople(titleApp)
    XCTAssertEqual(chip.identifier, "title.person", "Фокус не дошёл до актёров")
    let name = chip.label
    XCUIRemote.shared.press(.select)
    let personTitle = titleApp.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(personTitle.waitForExistence(timeout: 8), "Страница «\(name)» без крупного имени")
    XCTAssertEqual(personTitle.label, name)
    let subtitle = titleApp.staticTexts["wall.subtitle"].firstMatch
    XCTAssertTrue(subtitle.waitForExistence(timeout: 5) && subtitle.label.contains("·"), "Нет «Актёр · N тайтлов»: \(subtitle.label)")
    XCTAssertEqual(titleApp.staticTexts.matching(NSPredicate(format: "label == %@", name)).count, 1, "Имя дважды (серый заголовок?)")
    attach(titleApp, "person-wall")
  }

  /// A kind's catalog that failed to load (ТВ-шоу under the silent server): from «Фильтры» Down reaches the order menu,
  /// then «Повторить»; Left and Right move along the kinds row; no «Найдено: 0» beside the error.
  func testKindCatalogErrorIsReachable() {
    let app = launch(["-fixtureCatalog", "YES"])
    openDiscover(app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    let tile = app.buttons["discover.kind.tvshow"].firstMatch
    for _ in 0..<24 where !(tile.exists && tile.hasFocus) {
      let now = focused(app).frame
      XCUIRemote.shared.press(tile.exists && now.midY > tile.frame.minY ? (now.midX > tile.frame.midX ? .left : .right) : .down)
      usleep(500_000)
    }
    XCTAssertTrue(tile.hasFocus, "Плитка «ТВ-шоу» не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    let retry = app.buttons["search.error.retry"].firstMatch
    XCTAssertTrue(retry.waitForExistence(timeout: 10), "Нет «Повторить»")
    XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Найдено'")).firstMatch.exists,
                   "«Найдено: 0» рядом с ошибкой")
    let filters = app.buttons["discover.filters"].firstMatch
    XCTAssertTrue(waitForFocus(filters, timeout: 5), "Фокус не на «Фильтры» (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.down)
    // The order is a menu: its label (not the menu's element) takes the focus.
    sleep(1)
    XCTAssertTrue(focusedLabel(app).contains("Популярные"), "Вниз с «Фильтры» не попал на порядок (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(waitForFocus(retry), "Вниз не попал на «Повторить» (фокус: \(focusedLabel(app)))")
    attach(app, "kind-error-retry")
    XCUIRemote.shared.press(.up)
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(waitForFocus(filters) || app.buttons["discover.type.serial"].firstMatch.hasFocus
                  || app.buttons["discover.type.movie"].firstMatch.hasFocus, "Вверх не вернул в ряд типов")
    XCUIRemote.shared.press(.right)
    sleep(1)
    XCTAssertNotEqual(focusedLabel(app), "", "Фокус потерялся")
  }

  /// Back from a «Все ›» page opened on Home puts the focus on that «Все ›» again, not up on the banner.
  func testBackFromSeeAllReturnsToIt() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES"])
    let all = app.descendants(matching: .any).matching(identifier: "main.shelf.hot.all").firstMatch
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let remote = XCUIRemote.shared
    for _ in 0..<10 where !(all.exists && focused(app).frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    for _ in 0..<20 where all.exists && focused(app).frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    for _ in 0..<2 where !all.hasFocus { remote.press(.up); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе (фокус: \(focusedLabel(app)))")
    remote.press(.select)
    XCTAssertTrue(app.staticTexts["wall.title"].firstMatch.waitForExistence(timeout: 8), "Стена не открылась")
    sleep(1)
    remote.press(.menu)
    XCTAssertTrue(waitForFocus(all, timeout: 6), "После «Назад» фокус не на «Все ›» (фокус: \(focused(app).identifier))")
  }

  /// Библиотека: six posters across (80 pt margins); a focused poster lifts its artwork, the label starts with the
  /// title (the badges on the artwork are not read first) and the watched ✓ stays on the poster.
  func testLibraryPostersSixAcrossAndLift() {
    let app = launch()
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    XCUIRemote.shared.press(.right); XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Библиотека"].firstMatch), "«Библиотека» не в фокусе")
    let posters = app.buttons.matching(identifier: "bookmarks.poster")
    XCTAssertTrue(posters.firstMatch.waitForExistence(timeout: 10), "Нет закладок")
    sleep(2)
    let frames = posters.allElementsBoundByIndex.map { $0.frame }
    let top = frames.map { $0.minY }.min() ?? 0
    let firstRow = Set(frames.filter { abs($0.minY - top) < 2 }.map { Int($0.minX.rounded()) })
    XCTAssertEqual(firstRow.count, 6, "В первом ряду не 6 постеров: \(firstRow.sorted())")
    for poster in posters.allElementsBoundByIndex.prefix(6) {
      XCTAssertFalse(poster.label.hasPrefix("4K") || poster.label.hasPrefix("КП") || poster.label.hasPrefix("IMDb"),
                     "Подпись начинается не с названия: \(poster.label)")
    }
    // Down into the grid: a poster takes the focus, its frame without a platter (as wide as the others).
    let focusedPoster = posters.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    for _ in 0..<4 where !focusedPoster.exists { XCUIRemote.shared.press(.down); usleep(500_000) }
    XCTAssertTrue(focusedPoster.waitForExistence(timeout: 5), "Постер не взял фокус")
    XCTAssertEqual(focusedPoster.frame.width, frames[0].width, accuracy: 2, "Платтер вокруг постера в фокусе")
    sleep(1)
    attach(app, "library-poster-focus")
  }

  /// The left edge of the posters on screen (buttons taller than 300 pt under the tab bar).
  private func leftmostPosterX(_ app: XCUIApplication) -> CGFloat {
    // Not Обзор's banners: they are as wide as the screen.
    let frames: [CGRect] = app.buttons.allElementsBoundByIndex.filter { !$0.identifier.contains("hero") }.map { $0.frame }
    let posters = frames.filter { (frame: CGRect) -> Bool in
      frame.minY > 150 && frame.minY < 1080 && frame.minX >= 0 && frame.height > 300
    }
    return posters.map { $0.minX }.min() ?? -1
  }

  /// The profile in the style of the system Settings: Down from the tab lands on «История просмотров», the next row
  /// is the quality, whose menu opens and closes on Menu without changing the choice; the rows go down to «Выйти»
  /// (never pressed). Read-only: no setting is changed.
  func testProfileRowsWalkDownAndQualityMenuOpens() {
    let app = launch()
    let remote = XCUIRemote.shared
    // A Menu row reports the focus on its inner element (same frame), not on the button with the identifier.
    func rowHasFocus(_ row: XCUIElement, timeout: TimeInterval = 5) -> Bool {
      let deadline = Date().addingTimeInterval(timeout)
      repeat {
        if row.exists, row.hasFocus || focused(app).frame == row.frame { return true }
        usleep(200_000)
      } while Date() < deadline
      return false
    }
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { remote.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    let profileTab = app.buttons["Профиль"].firstMatch
    for _ in 0..<6 where !waitForFocus(profileTab, timeout: 1) { remote.press(.right) }
    XCTAssertTrue(waitForFocus(profileTab), "«Профиль» не в фокусе")
    XCTAssertTrue(app.staticTexts["kinofan"].firstMatch.waitForExistence(timeout: 8), "Профиль не открылся")

    remote.press(.down)
    let history = app.descendants(matching: .any).matching(identifier: "profile.history").firstMatch
    XCTAssertTrue(rowHasFocus(history), "«Вниз» с вкладки не попал на «История просмотров» (фокус: \(focused(app).identifier))")

    remote.press(.down)
    let quality = app.descendants(matching: .any).matching(identifier: "profile.streamQuality").firstMatch
    XCTAssertTrue(rowHasFocus(quality), "Вторая строка не «Качество» (фокус: \(focused(app).identifier))")
    let before = quality.label
    remote.press(.select)
    sleep(1)
    attach(app, "profile-quality-menu")
    let option = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1080p'")).firstMatch
    XCTAssertTrue(option.waitForExistence(timeout: 5), "Меню качества не открылось")
    remote.press(.menu)
    XCTAssertTrue(rowHasFocus(quality), "После закрытия меню фокус не вернулся на «Качество»")
    XCTAssertEqual(quality.label, before, "Закрытие меню изменило качество")

    let logout = app.descendants(matching: .any).matching(identifier: "profile.logout").firstMatch
    for _ in 0..<10 where !rowHasFocus(logout, timeout: 0.5) { remote.press(.down); usleep(400_000) }
    XCTAssertTrue(rowHasFocus(logout), "Строки не доходят до «Выйти из аккаунта» (фокус: \(focused(app).identifier))")
    attach(app, "profile-logout-row")
    // The dialog opens with «Отмена» focused and named (the app's white tint drew it as a blank white pill); «Назад»
    // closes it and nothing is logged out.
    remote.press(.select)
    let cancel = app.buttons["Отмена"].firstMatch
    XCTAssertTrue(cancel.waitForExistence(timeout: 5), "Диалог выхода не открылся")
    XCTAssertTrue(waitForFocus(cancel), "В диалоге выхода фокус не на «Отмена» (фокус: \(focusedLabel(app)))")
    attach(app, "profile-logout-dialog")
    remote.press(.menu)
    XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "«Назад» не закрыл диалог выхода")
    XCTAssertTrue(app.staticTexts["kinofan"].firstMatch.exists, "После закрытия диалога профиль пропал")
    XCTAssertTrue(rowHasFocus(logout), "После диалога фокус не вернулся на «Выйти из аккаунта»")
    // Up from the bottom comes back to «История просмотров» (fixed over the rows), not past it to the tab bar.
    for _ in 0..<16 where !rowHasFocus(history, timeout: 0.5) { remote.press(.up); usleep(300_000) }
    XCTAssertTrue(rowHasFocus(history), "Вверх не вернулся на «История просмотров» (фокус: \(focused(app).identifier))")
    XCTAssertFalse(profileTab.hasFocus, "Вверх ушёл на вкладки мимо «Истории»")
  }

  /// «Жанр» in the filter sheet lists the genres (offline fixture); one picked shows as a chip over the catalog.
  func testFilterGenreRowListsGenres() {
    let app = launch(["-fixtureCatalog", "YES", "-searchType", "movie"])
    openDiscover(app)
    let results = app.descendants(matching: .any).matching(identifier: "search.result")
    XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 8), "Каталог фильмов не открылся")
    let filters = app.buttons["discover.filters"].firstMatch
    walkFocus(app, to: filters)
    XCUIRemote.shared.press(.select)
    let genreRow = app.descendants(matching: .any).matching(identifier: "filter.genre").firstMatch
    XCTAssertTrue(genreRow.waitForExistence(timeout: 8), "Нет строки «Жанр»")
    for _ in 0..<6 where !genreRow.hasFocus && !focusedLabel(app).contains("Жанр") {
      XCUIRemote.shared.press(.up); usleep(400_000)
    }
    XCUIRemote.shared.press(.select)
    let comedy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Комедия'")).firstMatch
    XCTAssertTrue(comedy.waitForExistence(timeout: 8), "В списке жанров нет «Комедия»")
    attach(app, "filter-genres")
    for _ in 0..<12 where !comedy.hasFocus { XCUIRemote.shared.press(.down); usleep(400_000) }
    XCTAssertTrue(comedy.hasFocus, "«Комедия» не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    sleep(1)
    attach(app, "filter-genre-picked")
    // Back closes the genre list, then the filter sheet (one press each).
    // (Not «Комедия»: the applied filter's chip carries that name too.)
    let action = app.buttons.matching(NSPredicate(format: "label == 'Боевик'")).firstMatch
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(action.waitForNonExistence(timeout: 5), "«Назад» не закрыл список жанров")
    XCTAssertTrue(genreRow.exists, "Вместе со списком закрылась и шторка фильтров")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(genreRow.waitForNonExistence(timeout: 5), "«Назад» не закрыл шторку фильтров")
    attach(app, "filter-genre-back")
    let chip = app.buttons["discover.activeFilter"].firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: 5), "Нет чипа жанра")
    attach(app, "filter-genre-applied")
  }

  /// «Все ›» of «Сейчас смотрят» opens the list; picking «Свежие» swaps the list under the same header, so the focus
  /// stays on the segment instead of jumping away (the page used to be rebuilt).
  func testShelfListSortKeepsFocus() {
    let app = launch(["-mainRecoKind", "all"])
    let all = app.descendants(matching: .any).matching(identifier: "main.shelf.hot.all").firstMatch
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    // «Все ›» shows only while its shelf has the focus and sits above the right end of its row: down to the row under
    // it, right along the cards, then up.
    let remote = XCUIRemote.shared
    for _ in 0..<10 where !(all.exists && focused(app).frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(all.exists, "Нет «Все ›» у «Сейчас смотрят»")
    for _ in 0..<20 where focused(app).frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    for _ in 0..<2 where !all.hasFocus { remote.press(.up); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "shelfList.hot").firstMatch
      .waitForExistence(timeout: 8), "«Все ›» не открыл список")
    let fresh = app.buttons["shelfList.sort.fresh"].firstMatch
    XCTAssertTrue(fresh.waitForExistence(timeout: 5), "Нет «Свежие»")
    walkFocus(app, to: fresh)
    XCTAssertTrue(waitForFocus(fresh), "«Свежие» не в фокусе (фокус: \(focusedLabel(app)))")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "shelfList.fresh").firstMatch
      .waitForExistence(timeout: 8), "Список не переключился на «Свежие»")
    sleep(2)
    attach(app, "shelf-list-fresh")
    XCTAssertTrue(fresh.hasFocus, "После смены сортировки фокус ушёл с «Свежие» (фокус: \(focusedLabel(app)))")
  }

  /// «Все ›» of «Сейчас смотрят» opens a wall named after the shelf (docs/specs/tvos-1.3.md §9), with the count under
  /// the name; Up from the first row of posters reaches the sort segment at the far end of the title row.
  func testShelfListIsWallAndUpReachesSort() {
    let app = launch(["-mainRecoKind", "all", "-fixtureCatalog", "YES"])
    let all = app.descendants(matching: .any).matching(identifier: "main.shelf.hot.all").firstMatch
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let remote = XCUIRemote.shared
    for _ in 0..<10 where !(all.exists && focused(app).frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(all.exists, "Нет «Все ›» у «Сейчас смотрят»")
    for _ in 0..<20 where focused(app).frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    for _ in 0..<2 where !all.hasFocus { remote.press(.up); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе (фокус: \(focusedLabel(app)))")
    remote.press(.select)
    let title = app.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "Стена не открылась")
    XCTAssertEqual(title.label, "Сейчас смотрят")
    XCTAssertTrue(app.staticTexts["wall.subtitle"].firstMatch.waitForExistence(timeout: 5), "Нет числа тайтлов")
    XCTAssertTrue(app.buttons["shelfList.filter"].firstMatch.exists, "Нет «Фильтр»")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "shelfList.type").firstMatch.exists,
                  "Нет «Фильмы ⌄»")
    // Down into the posters, then Up from the first row: the focus lands on the title row's controls.
    for _ in 0..<3 where !(focused(app).frame.minY > title.frame.maxY) { remote.press(.down); usleep(500_000) }
    let poster = focused(app)
    XCTAssertGreaterThan(poster.frame.minY, title.frame.maxY, "Постер не взял фокус (фокус: \(focusedLabel(app)))")
    XCTAssertGreaterThan(poster.frame.height, 300, "В фокусе не постер: \(focusedLabel(app))")
    attach(app, "wall-poster-focus")
    remote.press(.up)
    sleep(1)
    let sort = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shelfList.sort.' AND hasFocus == true")).firstMatch
    XCTAssertTrue(sort.waitForExistence(timeout: 5), "Вверх с первого ряда не попал на сортировку (фокус: \(focusedLabel(app)))")
    // The shown order («Горячие» for «Сейчас смотрят»), not the nearest one («Популярные» at the segment's start).
    XCTAssertEqual(sort.identifier, "shelfList.sort.hot", "Вверх попал не на выбранную сортировку")
    attach(app, "wall-sort-focus")
    // Right along the title row: «Фильтр» at the far end is reachable too.
    let filter = app.buttons["shelfList.filter"].firstMatch
    for _ in 0..<6 where !filter.hasFocus { remote.press(.right); usleep(500_000) }
    XCTAssertTrue(waitForFocus(filter), "«Фильтр» недостижим вправо (фокус: \(focusedLabel(app)))")
    attach(app, "wall-filter-focus")
  }

  /// A genre tile on Обзор opens a wall named after the genre, with its order menu at the far end.
  func testGenreIsWall() {
    let app = launch()
    openDiscover(app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    for _ in 0..<16 where focused(app).identifier != "discover.genre" { XCUIRemote.shared.press(.down); usleep(500_000) }
    let tile = focused(app)
    XCTAssertEqual(tile.identifier, "discover.genre", "Жанр не в фокусе (фокус: \(focusedLabel(app)))")
    let name = tile.label
    XCUIRemote.shared.press(.select)
    let title = app.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "Стена жанра не открылась")
    XCTAssertTrue(name.contains(title.label), "Заголовок «\(title.label)» не жанр «\(name)»")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "genreItems.sort").firstMatch.exists,
                  "Нет меню сортировки")
    sleep(2)
    attach(app, "genre-wall")
  }

  /// Обзор: no shelf shows «Все ›» while the focus is on the chips (also after coming back up from a shelf); a card in
  /// focus gives the page its colours and its shelf's «Все ›».
  func testDiscoverSeeAllOnlyFromCards() {
    let app = launch(["-fixtureCatalog", "YES"])
    openDiscover(app)
    let seeAll = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.all' AND NOT (identifier BEGINSWITH 'discover.type')"))
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    sleep(1)
    XCTAssertEqual(seeAll.count, 0, "«Все ›» до фокуса на карточке: \(seeAll.allElementsBoundByIndex.map(\.identifier))")
    // Past the banner (it hides every «Все ›» too) to the first card.
    func onCard() -> Bool { let element = focused(app); return element.frame.height > 300 && element.identifier != "discover.hero.banner" }
    for _ in 0..<4 where !onCard() { XCUIRemote.shared.press(.down); usleep(600_000) }
    XCTAssertTrue(onCard(), "Карточка не в фокусе (фокус: \(focusedLabel(app)))")
    XCTAssertTrue(seeAll.firstMatch.waitForExistence(timeout: 3), "Нет «Все ›» у полки в фокусе")
    XCTAssertEqual(seeAll.count, 1, "«Все ›» не только у полки в фокусе")
    sleep(2)
    attach(app, "discover-card-focus")
    let filters = app.buttons["discover.filters"].firstMatch
    // Up to the chips row (under the tab bar), not on to the tabs.
    func onChips() -> Bool { let frame = focused(app).frame; return frame.minY > 150 && frame.maxY < 300 }
    for _ in 0..<4 where !onChips() { XCUIRemote.shared.press(.up); usleep(600_000) }
    XCTAssertTrue(onChips(), "Фокус не на чипах (фокус: \(focusedLabel(app)))")
    sleep(1)
    XCTAssertEqual(seeAll.count, 0, "«Все ›» остался после возврата к чипам (фокус: \(focusedLabel(app)))")
    XCTAssertTrue(filters.exists)
  }

  /// Moves focus to `target` with the remote: up / down to its row, then right / left along it.
  /// «Все ›» of «Вам может понравиться» opens a wall like the other «Все ›» lists (docs/specs/reco-list-ipad.md): the
  /// name with the count under it, and Up from the first row of posters reaches the All / Movies / Series segment.
  func testRecommendationsListIsWallAndUpReachesKind() {
    let app = launch(["-mainRecoKind", "all"])
    let all = app.descendants(matching: .any).matching(identifier: "main.reco.all").firstMatch
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    // «Все ›» shows only while its shelf has the focus: down to the shelf's row, right along it, then up.
    let remote = XCUIRemote.shared
    for _ in 0..<14 where !(all.exists && focused(app).frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(all.exists, "Нет «Все ›» у «Вам может понравиться»")
    // Up from the cards may land on the kind capsules of the title row: «Все ›» is to their right.
    for _ in 0..<20 where all.exists && focused(app).frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    remote.press(.up); usleep(500_000)
    for _ in 0..<8 where all.exists && !all.hasFocus { remote.press(.right); usleep(400_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе (фокус: \(focusedLabel(app)))")
    remote.press(.select)
    let title = app.staticTexts["wall.title"].firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: 8), "Стена не открылась")
    XCTAssertEqual(title.label, "Вам может понравиться")
    XCTAssertTrue(app.staticTexts["wall.subtitle"].firstMatch.waitForExistence(timeout: 5), "Нет числа тайтлов")
    XCTAssertTrue(app.buttons["recoList.kind.movies"].firstMatch.exists, "Нет «Фильмы»")
    for _ in 0..<3 where !(focused(app).frame.minY > title.frame.maxY) { remote.press(.down); usleep(500_000) }
    let poster = focused(app)
    XCTAssertGreaterThan(poster.frame.minY, title.frame.maxY, "Постер не взял фокус (фокус: \(focusedLabel(app)))")
    XCTAssertGreaterThan(poster.frame.height, 300, "В фокусе не постер: \(focusedLabel(app))")
    attach(app, "reco-wall-poster-focus")
    remote.press(.up)
    sleep(1)
    let kind = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoList.kind.' AND hasFocus == true")).firstMatch
    XCTAssertTrue(kind.waitForExistence(timeout: 5), "Вверх с первого ряда не попал на переключатель (фокус: \(focusedLabel(app)))")
    attach(app, "reco-wall-kind-focus")
  }

  /// Home's «Вам может понравиться» (docs/specs/tvos-1.3-ux.md): Up from the first poster reaches the kind capsules and
  /// lands on the picked one; resting on a neighbour picks it, no press, and the focus stays. Without `-mainRecoKind`
  /// (an argument would pin the kind), so the run starts on whatever kind the last run left.
  func testHomeRecoKindFollowsFocus() {
    let app = launch()
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let remote = XCUIRemote.shared
    let chips = ["Все", "Фильмы", "Сериалы"].map { name in
      app.buttons.matching(NSPredicate(format: "label == %@ AND identifier == ''", name)).firstMatch
    }
    let movies = chips[1]
    for _ in 0..<14 where !(movies.exists && focused(app).frame.minY > movies.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(movies.exists, "Нет чипов «Вам может понравиться»")
    for _ in 0..<8 { remote.press(.left); usleep(200_000) }
    remote.press(.up)
    sleep(1)
    guard let picked = chips.firstIndex(where: { $0.isSelected }) else { return XCTFail("Ни один чип не выбран") }
    XCTAssertTrue(waitForFocus(chips[picked]), "Вверх с первого постера не на выбранный чип (фокус: \(focusedLabel(app)))")
    let next = picked + 1 < chips.count ? picked + 1 : picked - 1
    remote.press(next > picked ? .right : .left)
    XCTAssertTrue(waitForFocus(chips[next]), "Соседний чип не в фокусе")
    let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: chips[next])
    XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 4), .completed, "Чип не выбран фокусом: \(chips[next].label)")
    sleep(1)
    XCTAssertTrue(chips[next].hasFocus, "После смены типа фокус ушёл (фокус: \(focusedLabel(app)))")
  }

  private func walkFocus(_ app: XCUIApplication, to target: XCUIElement, presses: Int = 16) {
    for _ in 0..<presses where !target.hasFocus {
      let now = focused(app).frame, goal = target.frame
      if now.midY > goal.maxY { XCUIRemote.shared.press(.up) }
      else if now.midY < goal.minY { XCUIRemote.shared.press(.down) }
      else { XCUIRemote.shared.press(now.midX < goal.midX ? .right : .left) }
      usleep(400_000)
    }
  }

  /// From Home: up to the tabs, right to «Обзор», down into the screen.
  private func openDiscover(_ app: XCUIApplication) {
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Обзор"].firstMatch), "«Обзор» не в фокусе")
    sleep(1)
    XCUIRemote.shared.press(.down)
    sleep(1)
  }

  /// From Home: up to the tabs, left to «Поиск», down to the keyboard.
  private func openSearch(_ app: XCUIApplication) {
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладки «Главная»")
    for _ in 0..<6 where !home.hasFocus { XCUIRemote.shared.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(waitForFocus(app.buttons["Поиск"].firstMatch), "«Поиск» не в фокусе")
    sleep(1)
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 8), "Поиск не открылся")
  }

  /// Down the title page to the cast. The episodes open on the one to continue (С2 · Э4, at the right), so Down from
  /// it may land on «Ещё 3» at the end of the cast: then Left to a name.
  private func walkToPeople(_ app: XCUIApplication) -> XCUIElement {
    var current = focused(app)
    for _ in 0..<10 where current.identifier != "title.person" && !current.label.hasPrefix("Ещё") {
      XCUIRemote.shared.press(.down); sleep(1); current = focused(app)
    }
    for _ in 0..<3 where current.identifier != "title.person" {
      XCUIRemote.shared.press(.left); sleep(1); current = focused(app)
    }
    return current
  }

  private func openTitleFromHero(_ extra: [String] = []) -> XCUIApplication {
    let app = launch(extra)
    let about = app.buttons["main.hero.about"].firstMatch
    XCTAssertTrue(about.waitForExistence(timeout: 15), "Нет кнопки «О сериале»")
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch), "Фокус не в герое")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(waitForFocus(about), "«О сериале» не в фокусе")
    XCUIRemote.shared.press(.select)
    return app
  }

  /// No «···» stop between cards: right from the big «Продолжить» card lands on the next card, and the remote's long
  /// press opens the card's menu.
  func testLongPressOpensCardMenu() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Нет полки «Продолжить»")
    let remote = XCUIRemote.shared
    // Home starts on the hero: down to the «Продолжить» row (first card), then right.
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch), "Фокус не в герое")
    remote.press(.down)
    remote.press(.right)
    XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "continueWatching.more").firstMatch.exists,
                   "Кнопка «···» на ТВ не нужна")
    // The focus engine animates between cards; the long press must land after it settles.
    let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Сердце зверя"),
                                            object: focused(app))
    _ = XCTWaiter().wait(for: [settled], timeout: 5)
    remote.press(.select, forDuration: 1.2)
    let openPage = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Открыть страницу")).firstMatch
    XCTAssertTrue(openPage.waitForExistence(timeout: 5), "Меню карточки не открылось")
    attach(app, "menu")
    remote.press(.menu)
  }

  private func attach(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())  // the whole screen: menus too
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
