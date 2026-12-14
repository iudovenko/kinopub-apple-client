//
//  ShowcaseTests.swift
//  KinoPubAppleClientUITests
//
//  Not assertions: walks to each feature of the modernization and keeps an upright (portrait) screenshot of it,
//  so the result can be looked at. Missing data (empty account, backend down) skips a step instead of failing it.
//

import XCTest

@MainActor
final class ShowcaseTests: KinoPubUITestCase {

  private func launchPortrait(_ args: [String] = []) -> XCUIApplication {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(args)
    Thread.sleep(forTimeInterval: 1)
    return app
  }

  /// The portrait iPad tab bar is a top capsule: Search is a bare icon, Bookmarks / Downloads sit under «Библиотека».
  private func goTo(_ tab: String, _ app: XCUIApplication) {
    let bar = app.tabBars.firstMatch
    func tap(_ query: XCUIElementQuery, _ label: String) -> Bool {
      let match = query.matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label)).firstMatch
      guard match.waitForExistence(timeout: 3) else { return false }
      match.tap()
      return true
    }
    switch tab {
    case "Обзор":
      if tap(app.buttons, "Обзор") || tap(bar.buttons, "Обзор") { return }
    case "Закладки", "Загрузки":
      // The sidebar toggle (first button of the capsule) lists every tab.
      let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'панел' OR label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch
      guard toggle.waitForExistence(timeout: 3) else { break }
      toggle.tap()
      if tap(app.cells, tab) || tap(app.buttons, tab) || tap(app.staticTexts, tab) {
        // Close the sidebar again so the content is visible.
        if toggle.exists { toggle.tap() }
        return
      }
    default:
      if tap(app.buttons, tab) || tap(bar.buttons, tab) { return }
    }
    let note = XCTAttachment(string: app.debugDescription)
    note.name = "hierarchy-\(tab)"
    note.lifetime = .keepAlways
    add(note)
  }

  private func shot(_ name: String, _ app: XCUIApplication) {
    Thread.sleep(forTimeInterval: 1.5)
    attachScreenshot(name, of: app)
  }

  private func scrollTo(_ id: String, in app: XCUIApplication, maxSwipes: Int = 8) -> XCUIElement {
    let target = app.descendants(matching: .any).matching(identifier: id).firstMatch
    var swipes = 0
    while !target.exists && swipes < maxSwipes { app.swipeUp(); swipes += 1 }
    return target
  }

  private func openSeries(_ app: XCUIApplication, query: String) throws {
    goTo("Обзор", app)
    let field = app.searchFields.firstMatch
    if !field.waitForExistence(timeout: 3) {
      // Portrait: the field hides behind a magnifier button at the top right.
      let loupe = app.buttons.matching(NSPredicate(format: "label == 'Поиск' OR label == 'Search' OR identifier CONTAINS 'magnifyingglass'")).allElementsBoundByIndex
        .filter { $0.frame.minX > app.frame.width * 0.8 }.first
      loupe?.tap()
    }
    XCTAssertTrue(field.waitForExistence(timeout: uiTimeout), "Нет поля поиска")
    field.tap()
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
    field.typeText(query)
    let result = app.buttons.matching(identifier: "search.result").firstMatch
    guard result.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Поиск не ответил") }
    result.tap()
  }

  func testTMPPoke() throws {
    let app = launchPortrait(["-searchSort", "relevance", "-readOnlyAccount", "YES"])
    goTo("Обзор", app)
    func shot(_ n: String) { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/s/554663196379/scratchpad/poke-\(n).png")) }
    Thread.sleep(forTimeInterval: 15); shot("1-feed")
    let hero = app.descendants(matching: .any)["discover.hero"]
    if hero.exists { hero.tap(); Thread.sleep(forTimeInterval: 12); shot("2-hero") ; app.navigationBars.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 2) }
    let tile = app.descendants(matching: .any)["discover.type.movie"]
    if tile.exists { tile.tap(); Thread.sleep(forTimeInterval: 12); shot("3-movies") }
    app.swipeUp(); Thread.sleep(forTimeInterval: 2); shot("4-scrolled")
    let cell = app.images.element(boundBy: 3)
    if cell.exists { cell.tap(); Thread.sleep(forTimeInterval: 12); shot("5-title") }
  }

  func test01_MainTop() throws {
    let app = launchPortrait()
    goTo("Главная", app)
    _ = app.descendants(matching: .any).matching(identifier: "continueWatching.card").firstMatch.waitForExistence(timeout: networkTimeout)
    shot("01-main-continue-tonight", app)
  }

  func test02_MainShelves() throws {
    let app = launchPortrait()
    goTo("Главная", app)
    let episodes = scrollTo("main.newEpisodes.card", in: app, maxSwipes: 3)
    if episodes.waitForExistence(timeout: networkTimeout) { shot("02-main-new-episodes", app) }
    let reco = scrollTo("main.reco.kind", in: app)
    if reco.exists { shot("03-main-recommendations", app) }
  }

  func test03_TonightSheet() throws {
    let app = launchPortrait()
    goTo("Главная", app)
    let card = app.buttons["main.tonight"].firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: networkTimeout))
    card.tap()
    _ = app.staticTexts["tonight.title"].firstMatch.waitForExistence(timeout: networkTimeout)
    shot("04-tonight-sheet", app)
  }

  func test04_TitlePageWatchlist() throws {
    let app = launchPortrait()
    try openSeries(app, query: "Парки и зона")
    let button = app.buttons["title.watchlist"].firstMatch
    guard button.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("Нет кнопки") }
    shot("05-title-page-watchlist", app)
    button.tap()
    shot("06-title-page-watchlist-toggled", app)
    button.tap()
  }

  func test05_DownloadSheetAudio() throws {
    let app = launchPortrait()
    try openSeries(app, query: "Парки и зона")
    let download = app.buttons["title.download"].firstMatch
    guard download.waitForExistence(timeout: networkTimeout), waitUntil(timeout: networkTimeout, { download.isEnabled }) else { throw XCTSkip("нет") }
    download.tap()
    _ = app.buttons.matching(identifier: "download.audioRow").firstMatch.waitForExistence(timeout: networkTimeout)
    shot("07-download-sheet-audio-labels", app)
  }

  func test06_PersonFilmography() throws {
    let app = launchPortrait(["-searchSort", "relevance"])
    try openSeries(app, query: "Тед")
    let pill = app.buttons.matching(identifier: "title.person").firstMatch
    var tries = 0
    while !pill.waitForExistence(timeout: 3) && tries < 6 { app.swipeUp(); tries += 1 }
    guard pill.exists else { throw XCTSkip("нет имён") }
    shot("08-title-page-people", app)
    pill.tap()
    _ = app.descendants(matching: .any).matching(identifier: "person.grid").firstMatch.waitForExistence(timeout: networkTimeout)
    shot("09-person-filmography", app)
  }

  func test07_TV() throws {
    let app = launchPortrait(["-showTVTab", "YES"])
    goTo("ТВ", app)
    let channels = app.buttons.matching(identifier: "tv.channel")
    guard channels.firstMatch.waitForExistence(timeout: networkTimeout) else { throw XCTSkip("нет каналов") }
    shot("10-tv-grid", app)
    channels.firstMatch.tap()
    _ = element("tv.player", in: app).waitForExistence(timeout: uiTimeout)
    Thread.sleep(forTimeInterval: 4)
    shot("11-tv-live-player", app)
  }

  func test08_PlayerFeatures() throws {
    let app = launchPortrait(["-simulateOffline", "YES", "-sleepTimerSecondsPerMinute", "1"])
    goTo("Загрузки", app)
    let row = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND label CONTAINS %@", ["downloads.single", "downloads.episode"], "Парки и зоны отдыха")).firstMatch
    if !row.waitForExistence(timeout: uiTimeout) {
      let show = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'downloads.show' AND label CONTAINS %@", "Парки и зоны отдыха")).firstMatch
      guard show.waitForExistence(timeout: 3) else { throw XCTSkip("Нет загрузки") }
      show.tap()
      _ = row.waitForExistence(timeout: uiTimeout)
    }
    Thread.sleep(forTimeInterval: 2)
    row.tap()
    let player = element("player.container", in: app)
    if !player.waitForExistence(timeout: 6) {
      // The first tap can be swallowed while the sidebar closes.
      row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
      _ = player.waitForExistence(timeout: 15)
    }
    XCTAssertTrue(player.exists, "Плеер не открылся")
    let skip = element("player.skipIntro", in: app)
    if skip.waitForExistence(timeout: 6) { shot("12-player-skip-intro", app) }
    revealControls(player: player, in: app)
    shot("13-player-controls", app)
    let menu = element("player.sleepTimer", in: app)
    if menu.waitForExistence(timeout: uiTimeout) {
      menu.tap()
      shot("14-player-sleep-timer-menu", app)
      let option = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "15 мин")).firstMatch
      if option.waitForExistence(timeout: 3) { option.tap() } else { app.tap() }
    }
    player.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)).doubleTap()
    Thread.sleep(forTimeInterval: 0.4)
    shot("15-player-double-tap-hud", app)
  }

  func test09_FiltersAndDark() throws {
    let app = launchPortrait(["-serverGenre", "1"])
    goTo("Обзор", app)
    _ = app.buttons.matching(identifier: "search.result").firstMatch.waitForExistence(timeout: networkTimeout)
    shot("16-search-filters", app)
    XCUIDevice.shared.appearance = .dark
    goTo("Главная", app)
    shot("17-main-dark", app)
    XCUIDevice.shared.appearance = .light
  }
}
