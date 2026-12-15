//
//  DesignFixtureTests.swift
//  KinoPubAppleClientUITests
//
//  Loaded screens without the server: `-seedFixtures YES` puts made-up titles (with marks) into the shelf snapshots
//  and `-simulateHTTPStatus 500` keeps the real server out. Read-only: nothing is written to the account.
//

import XCTest

@MainActor
final class DesignFixtureTests: KinoPubUITestCase {

  private var seeded: [String] { ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-searchSort", "relevance"] }

  /// The poster marks reach VoiceOver: the card of a watched title says so, as does the one with "5 of 10".
  func testPosterMarksAreShownAndSpoken() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    XCTAssertTrue(element("discover.shelf.hot", in: app).waitForExistence(timeout: uiTimeout), "Полка из снимка не показалась")
    let watched = app.buttons.matching(NSPredicate(format: "value CONTAINS[c] %@", "Просмотрено")).firstMatch
    XCTAssertTrue(watched.waitForExistence(timeout: uiTimeout), "Ни одна карточка не сказала «Просмотрено»")
    let episodes = app.buttons.matching(NSPredicate(format: "value CONTAINS[c] %@", "из 10 серий")).firstMatch
    XCTAssertTrue(episodes.exists, "Нет карточки с «5 из 10»")
  }

  /// «All ›» opens the full list; on a sick server the list offers Retry instead of «nothing found».
  func testSeeAllOpensTheListAndASickServerOffersRetry() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let all = element("discover.shelf.hot.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›» у «Сейчас смотрят»")
    all.tap()
    XCTAssertTrue(element("shelfList.hot", in: app).waitForExistence(timeout: uiTimeout), "«Все ›» не открыл список")
    XCTAssertTrue(element("shelfList.type", in: app).exists, "Нет переключателя Фильмы / Сериалы")
    XCTAssertTrue(element("shelfList.error.retry", in: app).waitForExistence(timeout: networkTimeout),
                  "Список при сбое сервера не предложил «Повторить»")
    XCTAssertFalse(app.staticTexts["Ничего не найдено"].exists)
  }

  /// A Continue card opens the seeded title page: "Continue S2 · E4", the episodes with the half-watched one, and
  /// on the phone the sticky resume bar once the primary button scrolls away (on the iPad there is none).
  func testTitlePageFromContinueResumesTheEpisode() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить просмотр»")
    card.tap()
    let primary = element("mediaItem.primary", in: app)
    XCTAssertTrue(primary.waitForExistence(timeout: uiTimeout), "Страница тайтла не открылась")
    XCTAssertTrue(primary.label.contains("Продолжить"), "Главная кнопка не предлагает продолжить: \(primary.label)")
    XCTAssertTrue(element("episode.card", in: app).waitForExistence(timeout: uiTimeout), "Нет серий")
    let bar = element("mediaItem.resumeBar", in: app)
    XCTAssertFalse(bar.exists, "Плашка видна, пока главная кнопка на экране")
    app.swipeUp(); app.swipeUp()
    if UIDevice.current.userInterfaceIdiom == .phone {
      XCTAssertTrue(bar.waitForExistence(timeout: uiTimeout), "Нет плашки «Продолжить» внизу")
    } else {
      XCTAssertFalse(bar.exists, "На iPad плашки быть не должно")
    }
  }

  /// «…» on a Continue card offers another episode: the title page opens at its episodes with the one to
  /// continue on screen. Only navigation is tapped, nothing is written.
  func testContinueMoreOpensTheEpisodes() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let more = element("continueWatching.more", in: app)
    XCTAssertTrue(more.waitForExistence(timeout: uiTimeout), "Нет «…» на карточке «Продолжить»")
    XCTAssertGreaterThanOrEqual(more.frame.width, 44, "Кнопка «…» меньше 44 pt")
    more.tap()
    let choose = app.buttons["Выбрать другую серию"]
    XCTAssertTrue(choose.waitForExistence(timeout: uiTimeout), "В меню нет «Выбрать другую серию»")
    XCTAssertTrue(app.buttons["Скрыть"].exists, "В меню нет «Скрыть»")
    choose.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Серии не открылись")
    let inProgress = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'episode.card' AND value CONTAINS[c] 'осталось'")).firstMatch
    XCTAssertTrue(inProgress.waitForExistence(timeout: uiTimeout), "Нет начатой серии")
    XCTAssertTrue(inProgress.isHittable, "Серия для продолжения не на экране")
  }

  /// The player of an episode has «Episodes»: a panel with the show's episodes, the playing one marked, and a
  /// link to the show. Nothing is picked (a pick would store a position); «Done» closes the panel.
  func testPlayerEpisodesPanel() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let open = element("player.episodes.open", in: app)
    if !open.waitForExistence(timeout: uiTimeout) {
      // The controls hide during playback: a tap on the video brings them back.
      element("player.container", in: app).tap()
    }
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В плеере нет кнопки «Серии»")
    open.tap()
    XCTAssertTrue(element("player.episodes", in: app).waitForExistence(timeout: uiTimeout), "Панель серий не открылась")
    let rows = app.descendants(matching: .any).matching(identifier: "episode.card")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: networkTimeout), "В панели нет серий")
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Страница сериала'")).firstMatch.exists,
                  "Нет ссылки «Страница сериала»")
    if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir + "/episodes-panel.png"))
    }
    element("player.episodes.done", in: app).tap()
    XCTAssertTrue(element("player.episodes", in: app).waitForNonExistence(timeout: uiTimeout), "Панель не закрылась")

    // «Series page ›» closes the player and shows the show at its episodes.
    if !open.waitForExistence(timeout: 2) { element("player.container", in: app).tap() }
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "Кнопка «Серии» пропала после закрытия панели")
    open.tap()
    let showPage = element("player.episodes.showPage", in: app)
    XCTAssertTrue(showPage.waitForExistence(timeout: uiTimeout), "Нет ссылки на страницу сериала")
    showPage.tap()
    XCTAssertTrue(element("player.container", in: app).waitForNonExistence(timeout: uiTimeout), "Плеер не закрылся")
    XCTAssertTrue(element("mediaItem.seasonTab", in: app).waitForExistence(timeout: uiTimeout),
                  "Страница сериала не открылась на сериях")
  }

  /// «All ›» of the personal picks on Home opens the grid of every recommended title.
  func testRecommendationsSeeAllOpensTheGrid() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let all = element("main.reco.all", in: app)
    var swipes = 0
    while !all.exists && swipes < 6 { app.swipeUp(); swipes += 1 }
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›» у «Вам может понравиться»")
    all.tap()
    XCTAssertTrue(element("recoList", in: app).waitForExistence(timeout: uiTimeout), "Список рекомендаций не открылся")
    XCTAssertTrue(element("recoList.card", in: app).waitForExistence(timeout: uiTimeout), "В списке нет карточек")
    XCTAssertTrue(element("recoList.kind", in: app).exists, "Нет переключателя Все / Фильмы / Сериалы")
  }

  /// The round actions sit in one row inside the window, and the half-watched episode says
  /// how much is left. Nothing is tapped on the title page.
  func testTitleActionsFitAndEpisodeSaysTimeLeft() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    card.tap()
    let download = element("title.download", in: app)
    XCTAssertTrue(download.waitForExistence(timeout: uiTimeout), "Страница тайтла не открылась")
    // The words themselves are hidden from VoiceOver (the buttons say more), so the UI test cannot see them: the
    // screenshots check them; here the row is checked to stay on one line inside the window.
    let buttons = ["mediaItem.bookmarks", "title.watchlist", "title.download", "title.share"].map { element($0, in: app) }
    let window = app.windows.firstMatch.frame
    for button in buttons {
      XCTAssertTrue(button.exists)
      XCTAssertEqual(button.frame.midY, download.frame.midY, accuracy: 2, "Кнопки не в одном ряду")
      XCTAssertLessThanOrEqual(button.frame.maxX, window.maxX, "Кнопка вылезла за экран")
    }
    let inProgress = app.descendants(matching: .any).matching(identifier: "episode.card")
      .matching(NSPredicate(format: "value CONTAINS[c] %@", "осталось 24")).firstMatch
    XCTAssertTrue(inProgress.waitForExistence(timeout: uiTimeout), "У начатой серии нет «осталось 24 мин»")
  }

  /// The bookmark folders show as chips; the folder holding the title is marked. Nothing is tapped.
  func testFolderChipsReflectMembership() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    card.tap()
    let chips = app.descendants(matching: .any).matching(identifier: "mediaItem.folderChip")
    XCTAssertTrue(chips.firstMatch.waitForExistence(timeout: uiTimeout), "Нет чипов папок")
    XCTAssertEqual(chips.count, 3)
    XCTAssertEqual(chips.matching(NSPredicate(format: "isSelected == true")).count, 1, "Отмечена не одна папка")
    XCTAssertTrue(chips.matching(NSPredicate(format: "label CONTAINS %@", "Смотрю")).firstMatch.isSelected)
  }

  /// The seasons are glass tabs: the up-next season is selected, a tap on the other one switches the episodes
  /// (switching a season changes nothing on the account).
  func testSeasonTabsSwitchTheEpisodes() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    card.tap()
    let tabs = app.descendants(matching: .any).matching(identifier: "mediaItem.seasonTab")
    var swipes = 0
    while !tabs.firstMatch.isHittable && swipes < 4 { app.swipeUp(); swipes += 1 }
    XCTAssertEqual(tabs.count, 2, "Нет двух вкладок сезонов")
    let second = tabs.matching(NSPredicate(format: "label CONTAINS %@", "2")).firstMatch
    let first = tabs.matching(NSPredicate(format: "label CONTAINS %@", "1")).firstMatch
    XCTAssertTrue(second.isSelected, "Выбран не сезон с продолжением")
    first.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { first.isSelected }, "Вкладка не переключилась")
    let episode = app.descendants(matching: .any).matching(identifier: "episode.card")
      .matching(NSPredicate(format: "label CONTAINS %@", "Прибытие")).firstMatch
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Серии первого сезона не показались")
  }

  /// On a sick server Home keeps the saved shelves and shows the server error with Retry under them, never
  /// «session expired» (runs without an account, so it also covers a signed-out iPhone simulator).
  func testHomeKeepsShelvesAndShowsServerErrorBelow() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    XCTAssertTrue(element("continueWatching.card", in: app).waitForExistence(timeout: uiTimeout), "Полки пропали")
    let error = element("home.error", in: app)
    var swipes = 0
    while !error.exists && swipes < 8 { app.swipeUp(); swipes += 1 }
    XCTAssertTrue(error.waitForExistence(timeout: networkTimeout), "Главная: нет ошибки сервера под полками")
    XCTAssertTrue(element("home.error.retry", in: app).exists, "Нет «Повторить»")
    XCTAssertLessThan(error.frame.height, 200, "Ошибка — снова пустой экран, а не карточка")
    XCTAssertFalse(app.staticTexts["Сессия истекла. Войдите снова."].exists, "Рядом с ошибкой сервера «Сессия истекла»")
  }

  /// Home is titled «Главная»; what the catalog shows is the subtitle, and «What to watch tonight» is the dice.
  func testHomeIsTitledMain() throws {
    let app = launchApp(seeded)
    XCTAssertTrue(app.navigationBars["Главная"].waitForExistence(timeout: uiTimeout), "Заголовок не «Главная»")
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Фильмы · '")).firstMatch.exists,
                  "Нет подзаголовка с типом контента")
    XCTAssertTrue(app.buttons["main.tonight"].exists, "Нет кубика «Что посмотреть сегодня?»")
  }

  /// The kinds of content on Discover are one row: every tile on the same line.
  func testTypeTilesAreOneRow() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let tiles = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'discover.type.'"))
    XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: uiTimeout), "Нет плиток типов")
    let rows = Set(tiles.allElementsBoundByIndex.map { Int($0.frame.midY.rounded()) })
    XCTAssertEqual(rows.count, 1, "Плитки типов не в одну строку: \(rows.sorted())")
  }

  /// A phone on its side (forced, since the simulator ignores the test's rotation): poster beside the details and
  /// the sticky resume bar once the primary button scrolls away. On the iPad nothing changes but the orientation.
  func testTitlePageOnAPhoneOnItsSide() throws {
    let app = launchApp(seeded + ["-forceLandscape", "YES"])
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    Thread.sleep(forTimeInterval: 1.5)
    let window = app.windows.firstMatch.frame
    XCTAssertGreaterThan(window.width, window.height, "Приложение не повернулось")
    card.tap()
    let primary = element("mediaItem.primary", in: app)
    XCTAssertTrue(primary.waitForExistence(timeout: uiTimeout))
    XCTAssertLessThan(primary.frame.maxY, window.maxY, "Главная кнопка не на первом экране")
    // Drag in the app's own coordinates (the test's swipes follow the device, which stays upright).
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.85))
      .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.15)))
    let bar = element("mediaItem.resumeBar", in: app)
    if UIDevice.current.userInterfaceIdiom == .phone {
      XCTAssertTrue(bar.waitForExistence(timeout: uiTimeout), "Нет плашки «Продолжить» в альбомной ориентации")
    } else {
      XCTAssertFalse(bar.exists)
    }
  }

  /// Profile: playback quality as a segmented control (Auto / 4K / 1080p / 720p); the choice sticks.
  func testStreamQualityIsASegmentedChoiceInProfile() throws {
    let app = launchApp(seeded)
    openTab("Профиль", in: app)
    let control = app.segmentedControls["profile.streamQuality"]
    for _ in 0..<6 where !control.waitForExistence(timeout: 2) { app.swipeUp() }
    XCTAssertTrue(control.exists, "В Профиле нет выбора качества просмотра")
    XCTAssertEqual(control.buttons.count, 4)
    let auto = control.buttons["Авто"], hd = control.buttons["1080p"]
    defer { if auto.exists { auto.tap() } }
    hd.tap()
    XCTAssertTrue(hd.isSelected, "1080p не выбралось")
    openTab("Главная", in: app)
    openTab("Профиль", in: app)
    XCTAssertTrue(control.waitForExistence(timeout: uiTimeout))
    XCTAssertTrue(control.buttons["1080p"].isSelected, "Выбор качества не сохранился")
  }
}
