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
  /// Opening «Поиск» does not focus the field: no keyboard, the other tabs stay reachable and Home opens again.
  /// (It used to raise the keyboard at once; on an iPad the tab bar went away with it.)
  func testSearchTabKeepsTabsReachable() { checkSearchTabKeepsTabsReachable() }

  /// The same upright: on an iPhone the search tab turns the tab bar into the field and folds the other tabs into one
  /// button next to it, which must lead back.
  func testSearchTabKeepsTabsReachablePortrait() {
    XCUIDevice.shared.orientation = .portrait
    checkSearchTabKeepsTabsReachable()
  }

  private func checkSearchTabKeepsTabsReachable() {
    let app = launchApp(seeded)
    XCTAssertTrue(app.descendants(matching: .any)["main.feed"].firstMatch.waitForExistence(timeout: 15), "Главная не открылась")
    openTab("Поиск", in: app)
    let field = app.searchFields.firstMatch.waitForExistence(timeout: 10)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "search-tab"
    shot.lifetime = .keepAlways
    add(shot)
    XCTAssertTrue(field, "Нет поля поиска")
    sleep(1)
    XCTAssertEqual(app.keyboards.count, 0, "Клавиатура открылась сама")
    // An iPhone folds the other tabs into one button that is labelled with the tab it leads back to (Home here).
    let home = [app.cells["Главная"].firstMatch, app.buttons["Главная"].firstMatch].first { $0.exists && $0.isHittable }
    XCTAssertNotNil(home, "Вкладка «Главная» недоступна на поиске")
    // On an iPad the tabs stay reachable while typing too (an active field used to hide the tab bar). An iPhone's
    // keyboard covers its bar, as anywhere else.
    if UIDevice.current.userInterfaceIdiom == .pad {
      app.searchFields.firstMatch.tap()
      app.searchFields.firstMatch.typeText("пац")
      let typing = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      typing.name = "search-typing"
      typing.lifetime = .keepAlways
      add(typing)
      let homeWhileTyping = [app.cells["Главная"].firstMatch, app.buttons["Главная"].firstMatch]
        .first { $0.exists && $0.isHittable }
      XCTAssertNotNil(homeWhileTyping, "Вкладки пропали, пока вводится запрос")
      homeWhileTyping?.tap()
    } else {
      home?.tap()
    }
    XCTAssertTrue(app.descendants(matching: .any)["main.feed"].firstMatch.waitForExistence(timeout: 10),
                  "С поиска не вернуться на Главную")
  }

  func testPosterMarksAreShownAndSpoken() throws {
    let app = launchApp(seeded)
    XCTAssertTrue(element("main.shelf.hot", in: app).waitForExistence(timeout: uiTimeout), "Полка из снимка не показалась")
    let watched = app.buttons.matching(NSPredicate(format: "value CONTAINS[c] %@", "Просмотрено")).firstMatch
    XCTAssertTrue(watched.waitForExistence(timeout: uiTimeout), "Ни одна карточка не сказала «Просмотрено»")
    let episodes = app.buttons.matching(NSPredicate(format: "value CONTAINS[c] %@", "из 10 серий")).firstMatch
    XCTAssertTrue(episodes.exists, "Нет карточки с «5 из 10»")
  }

  /// «All ›» opens the full list; on a sick server the list offers Retry instead of «nothing found».
  func testSeeAllOpensTheListAndASickServerOffersRetry() throws {
    let app = launchApp(seeded)
    let all = element("main.shelf.hot.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›» у «Сейчас смотрят»")
    all.tap()
    XCTAssertTrue(element("shelfList.hot", in: app).waitForExistence(timeout: uiTimeout), "«Все ›» не открыл список")
    XCTAssertTrue(element("shelfList.sort.hot", in: app).exists, "Нет сегмента Популярные / Свежие / Горячие")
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

  // MARK: - Where playback starts (needs TEST_RUNNER_FIXTURE_VIDEO: a local video longer than 29 min)

  /// The title page of the half-watched series (S2E4 stopped at 28:20), through the Continue card.
  private func openHalfWatchedSeries() throws -> XCUIApplication {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else {
      throw XCTSkip("FIXTURE_VIDEO not set")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded + ["-readOnlyAccount", "YES", "-fixtureVideoURL", video])
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: uiTimeout), "Страница тайтла не открылась")
    return app
  }

  /// Scrolls to the half-watched episode's card and taps it.
  private func tapHalfWatchedEpisode(_ app: XCUIApplication) {
    let inProgress = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'episode.card' AND value CONTAINS[c] 'осталось'")).firstMatch
    for _ in 0..<4 where !(inProgress.exists && inProgress.isHittable) { app.swipeUp() }
    XCTAssertTrue(inProgress.waitForExistence(timeout: uiTimeout), "Нет начатой серии")
    inProgress.tap()
  }

  /// Re-watching: an episode card plays from 0:00 and offers «Продолжить с 28:20» for a few seconds; the offer jumps
  /// there and goes.
  func testEpisodeCardStartsFromTheBeginningAndOffersToContinue() throws {
    let app = try openHalfWatchedSeries()
    tapHalfWatchedEpisode(app)
    let offer = element("player.resumeOffer", in: app)
    XCTAssertTrue(offer.waitForExistence(timeout: 6), "Нет «Продолжить с …»")
    XCTAssertTrue(offer.label.contains("28:20"), "Не то время: \(offer.label)")
    offer.tap()
    XCTAssertTrue(offer.waitForNonExistence(timeout: 5), "«Продолжить с …» не ушла после нажатия")
  }

  /// The offer goes by itself after a few seconds of playback.
  func testResumeOfferGoesAwayOnItsOwn() throws {
    let app = try openHalfWatchedSeries()
    tapHalfWatchedEpisode(app)
    let offer = element("player.resumeOffer", in: app)
    XCTAssertTrue(offer.waitForExistence(timeout: 6), "Нет «Продолжить с …»")
    XCTAssertTrue(offer.waitForNonExistence(timeout: 20), "«Продолжить с …» не ушла сама")
  }

  /// A cold start with a silent server: «Продолжить», «Сейчас смотрят» and the picks show skeletons in their places,
  /// with their titles for VoiceOver, and keep them while nothing comes (no hole, no endless spinner instead).
  func testHomeLoadingSkeleton() {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(["-fixtureHomeLoading", "YES"])
    let continueSkeleton = element("main.continue.loading", in: app)
    XCTAssertTrue(continueSkeleton.waitForExistence(timeout: uiTimeout), "Нет скелета «Продолжить»")
    XCTAssertEqual(continueSkeleton.label, "Продолжить", "Скелет не называет полку")
    XCTAssertEqual(continueSkeleton.value as? String, "Загрузка…", "Скелет не говорит, что грузится")
    XCTAssertTrue(element("main.shelf.hot.loading", in: app).exists, "Нет скелета «Сейчас смотрят»")
    XCTAssertFalse(element("continueWatching.card", in: app).exists, "Карточки без данных")
    Thread.sleep(forTimeInterval: 3)
    XCTAssertTrue(continueSkeleton.exists, "Скелет пропал, хотя ничего не пришло")
  }

  /// With data (the seeded snapshots) no skeleton is left on Home.
  func testSeededHomeHasNoSkeleton() {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    XCTAssertTrue(element("continueWatching.card", in: app).waitForExistence(timeout: uiTimeout), "Нет карточек «Продолжить»")
    XCTAssertTrue(element("main.shelf.hot", in: app).exists, "Нет полки «Сейчас смотрят»")
    XCTAssertFalse(element("main.continue.loading", in: app).exists, "Скелет «Продолжить» остался")
    XCTAssertFalse(element("main.shelf.hot.loading", in: app).exists, "Скелет «Сейчас смотрят» остался")
  }

  /// «Продолжить» resumes on its own: no offer to continue.
  func testPrimaryContinueHasNoResumeOffer() throws {
    let app = try openHalfWatchedSeries()
    element("mediaItem.primary", in: app).tap()
    XCTAssertTrue(element("player.container", in: app).waitForExistence(timeout: uiTimeout), "Плеер не открылся")
    XCTAssertFalse(element("player.resumeOffer", in: app).waitForExistence(timeout: 5),
                   "«Продолжить» показала «Продолжить с …»")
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
  /// One settings button holds speed, the next episode and the sleep timer; the old separate buttons are gone.
  func testPlayerSettingsIsOneMenu() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let settings = element("player.settings", in: app)
    if !settings.waitForExistence(timeout: uiTimeout) { element("player.container", in: app).tap() }
    XCTAssertTrue(settings.waitForExistence(timeout: uiTimeout), "В плеере нет кнопки настроек")
    XCTAssertFalse(element("player.quality", in: app).exists, "Отдельная кнопка качества осталась")
    settings.tap()
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Скорость'")).firstMatch
                    .waitForExistence(timeout: uiTimeout), "В меню нет скорости")
    // «С начала» lives here now (not tapped: it writes the position 0).
    XCTAssertTrue(app.buttons["С начала"].firstMatch.exists, "В меню нет «С начала»")
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Таймер сна")).firstMatch.exists, "В меню нет таймера сна")
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Автопереход")).firstMatch.exists, "В меню нет «Автопереход»")
    // The timer's durations are one level down. Not on a phone: its player turns the picture by itself while
    // XCUITest keeps the upright frames (turning the device does not change them), so a tap into the open menu
    // lands elsewhere; the iPad covers the submenu.
    guard UIDevice.current.userInterfaceIdiom != .phone else { return }
    app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Таймер сна")).firstMatch.tap()
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "15 мин")).firstMatch
                    .waitForExistence(timeout: uiTimeout), "В таймере сна нет «15 мин»")
  }

  /// «Качество» in the settings menu lists Auto and the stream's qualities. Nothing is picked (a pick reloads the
  /// stream); the fixture's files point to `.invalid`, so nothing leaves the device.
  func testPlayerSettingsListsQualities() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let settings = element("player.settings", in: app)
    if !settings.waitForExistence(timeout: uiTimeout) { element("player.container", in: app).tap() }
    XCTAssertTrue(settings.waitForExistence(timeout: uiTimeout), "В плеере нет кнопки настроек")
    settings.tap()
    let quality = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Качество")).firstMatch
    XCTAssertTrue(quality.waitForExistence(timeout: uiTimeout), "В меню нет «Качество»")
    quality.tap()
    for name in ["Авто", "1080p", "720p", "480p"] {
      XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: uiTimeout), "В «Качестве» нет «\(name)»")
    }
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "quality"
    shot.lifetime = .keepAlways
    add(shot)
  }

  /// «Озвучка» in the settings menu names the dubs by studio under their languages (the system's button says
  /// «Русский» twice); a pick gets the check and is what the menu shows. Needs TEST_RUNNER_FIXTURE_AUDIO_HLS: a local
  /// master with the renditions «01. Дубляж (RUS)», «02. Многоголосый (RUS)», «03. Original (ENG)» (the fixture
  /// episodes carry the API's studios for them). Read-only: the pick is kept on the device only.
  func testPlayerAudioMenuNamesTheStudios() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_AUDIO_HLS"] else { throw XCTSkip("FIXTURE_AUDIO_HLS not set") }
    let app = launchApp(seeded + ["-readOnlyAccount", "YES", "-fixtureVideoURL", video])
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let settings = element("player.settings", in: app)
    // A button of the open menu (the title page under the player has an «Озвучка» line too).
    let audio = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Озвучка")).firstMatch
    // The menu lists the dubs once the stream is ready: open it until «Озвучка» is there.
    var found = false
    for _ in 0..<6 where !found {
      if !settings.waitForExistence(timeout: 3) { element("player.container", in: app).tap() }
      guard settings.waitForExistence(timeout: uiTimeout) else { continue }
      settings.tap()
      found = audio.waitForExistence(timeout: 3)
      if !found { app.tap(); sleep(2) }
    }
    XCTAssertTrue(found, "В меню нет «Озвучки»")
    audio.tap()
    for name in ["Невафильм · Дубляж", "LostFilm · Многоголосый", "Оригинал"] {
      XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: uiTimeout), "В «Озвучке» нет «\(name)»")
    }
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "audio-menu"
    shot.lifetime = .keepAlways
    add(shot)
    app.buttons["LostFilm · Многоголосый"].firstMatch.tap()
    // The menu closes; opened again it says what plays.
    sleep(2)
    var reopened = false
    for _ in 0..<4 where !reopened {
      if !settings.waitForExistence(timeout: 3) { element("player.container", in: app).tap() }
      guard settings.waitForExistence(timeout: uiTimeout) else { continue }
      settings.tap()
      reopened = audio.waitForExistence(timeout: 3)
      // The controls had faded (the button is still in the tree): bring them back.
      if !reopened { element("player.container", in: app).tap(); sleep(1) }
    }
    XCTAssertTrue(reopened, "Меню не открылось снова")
    XCTAssertTrue(audio.label.contains("LostFilm"), "«Озвучка» не показывает выбранную студию: \(audio.label)")
    audio.tap()
    let checked = app.buttons["LostFilm · Многоголосый"].firstMatch
    XCTAssertTrue(checked.waitForExistence(timeout: uiTimeout))
    XCTAssertTrue(checked.isSelected, "Нет галочки у выбранной озвучки")
    let after = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    after.name = "audio-menu-picked"
    after.lifetime = .keepAlways
    add(after)
  }

  /// «Субтитры» in the settings menu, after «Озвучка»: «Выкл» and the stream's tracks, a check at the shown one, which
  /// is what the row says. TEST_RUNNER_FIXTURE_AUDIO_HLS (as above) has no subtitle renditions, so its only track is
  /// the closed captions AVFoundation offers for an HLS master without `CLOSED-CAPTIONS=NONE` («Скрытые субтитры»,
  /// as in AVKit's own button). The pick is undone at the end: it is remembered for the title on the device.
  func testPlayerSubtitlesMenu() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_AUDIO_HLS"] else { throw XCTSkip("FIXTURE_AUDIO_HLS not set") }
    let app = launchApp(seeded + ["-readOnlyAccount", "YES", "-fixtureVideoURL", video])
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let subtitles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Субтитры")).firstMatch
    XCTAssertTrue(openPlayerSettings(app, until: subtitles), "В меню нет «Субтитров»")
    XCTAssertTrue(element("player.settings.subtitles", in: app).exists, "Нет player.settings.subtitles")
    XCTAssertTrue(subtitles.label.hasSuffix("Выкл"), "«Субтитры» не говорят «Выкл»: \(subtitles.label)")
    subtitles.tap()
    let off = app.buttons["Выкл"].firstMatch
    let captions = app.buttons["Скрытые субтитры"].firstMatch
    XCTAssertTrue(off.waitForExistence(timeout: uiTimeout), "В «Субтитрах» нет «Выкл»")
    XCTAssertTrue(captions.exists, "В «Субтитрах» нет дорожки")
    XCTAssertTrue(off.isSelected, "Нет галочки у «Выкл»")
    XCTAssertFalse(captions.isSelected)
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "subtitles-menu"
    shot.lifetime = .keepAlways
    add(shot)
    captions.tap()
    sleep(2)
    XCTAssertTrue(openPlayerSettings(app, until: subtitles), "Меню не открылось снова")
    XCTAssertTrue(subtitles.label.hasSuffix("Скрытые субтитры"), "«Субтитры» не показывают выбранные: \(subtitles.label)")
    subtitles.tap()
    XCTAssertTrue(captions.waitForExistence(timeout: uiTimeout))
    XCTAssertTrue(captions.isSelected, "Нет галочки у выбранных субтитров")
    off.tap()
    sleep(2)
    XCTAssertTrue(openPlayerSettings(app, until: subtitles), "Меню не открылось в третий раз")
    XCTAssertTrue(subtitles.label.hasSuffix("Выкл"), "«Выкл» не вернулся: \(subtitles.label)")
  }

  /// Opens the player's settings menu until `row` is in it (the menu fills once the stream is ready; the controls fade).
  private func openPlayerSettings(_ app: XCUIApplication, until row: XCUIElement) -> Bool {
    let settings = element("player.settings", in: app)
    for _ in 0..<6 {
      if !settings.waitForExistence(timeout: 3) { element("player.container", in: app).tap() }
      guard settings.waitForExistence(timeout: uiTimeout) else { continue }
      settings.tap()
      if row.waitForExistence(timeout: 3) { return true }
      element("player.container", in: app).tap()
      sleep(1)
    }
    return false
  }

  /// Criteria show as chips with ✕ under the segments; nothing matching offers to reset them, which brings the
  /// catalog back. `-simulateEmptyCatalog` empties any filtered catalog.
  func testEmptyFilteredCatalogShowsChipsAndResets() throws {
    let app = launchApp(seeded + ["-simulateEmptyCatalog", "YES", "-searchType", "movie",
                                  "-searchYear", "2025", "-searchMinIMDb", "8"])
    openTab("Обзор", in: app)
    let chips = app.descendants(matching: .any).matching(identifier: "discover.activeFilter")
    XCTAssertTrue(chips.firstMatch.waitForExistence(timeout: uiTimeout), "Нет чипов активных фильтров")
    XCTAssertEqual(chips.count, 2, "Чипов должно быть два: год и рейтинг")
    XCTAssertTrue(element("discover.empty", in: app).waitForExistence(timeout: uiTimeout), "Нет экрана «Ничего не найдено»")
    // ✕ on one chip removes only it.
    chips.firstMatch.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { chips.count == 1 }, "✕ не убрал фильтр")
    let reset = element("discover.empty.reset", in: app)
    XCTAssertTrue(reset.waitForExistence(timeout: uiTimeout), "Нет «Сбросить фильтры»")
    reset.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { chips.count == 0 }, "Фильтры не сбросились")
    // Without criteria there is nothing to reset (the sick server then shows its own error state).
    XCTAssertTrue(reset.waitForNonExistence(timeout: uiTimeout), "«Сбросить фильтры» осталась без фильтров")
  }

  /// Unfinished downloads say their state as on the board: a failure with its reason and «Повторить», a running one
  /// with speed, a paused one, waiting for Wi‑Fi, and a queued one; the header counts them.
  func testActiveDownloadRowsSayTheirState() throws {
    let app = launchApp(seeded + ["-fixtureActiveDownloads", "YES"])
    openTab("Загрузки", in: app)
    let texts = app.staticTexts
    XCTAssertTrue(texts["Загружается · 5"].waitForExistence(timeout: uiTimeout), "Нет заголовка «Загружается · 5»")
    for prefix in ["Не скачалось: на устройстве нет места", "На паузе", "Ждёт Wi‑Fi", "Ожидание"] {
      XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", prefix)).firstMatch.exists,
                    "Нет строки «\(prefix)»")
    }
    XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "/с")).firstMatch.exists,
                  "У идущей загрузки нет скорости")
    XCTAssertTrue(element("download.retry", in: app).exists, "У упавшей загрузки нет «Повторить»")
    XCTAssertTrue(element("download.now", in: app).exists, "У строки «Ждёт Wi‑Fi» нет «Скачать сейчас»")
  }

  /// «Выйти из аккаунта» asks first and says the downloads stay. Only looked at: the test cancels, never logs out.
  /// iPad: the finished downloads stand in two columns, a show opens its episodes inside its card.
  func testFinishedDownloadsInTwoColumns() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("Две колонки только на iPad") }
    let app = launchApp(seeded)
    openTab("Загрузки", in: app)
    let cards = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["downloads.single", "downloads.show"]))
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "Нет готовых загрузок")
    let first = cards.element(boundBy: 0).frame, second = cards.element(boundBy: 1).frame
    XCTAssertEqual(first.midY, second.midY, accuracy: 4, "Две карточки должны стоять в одной строке")
    XCTAssertLessThan(first.maxX, second.minX, "Вторая карточка не справа от первой")
    let show = element("downloads.show", in: app)
    show.tap()
    XCTAssertTrue(element("downloads.episode", in: app).waitForExistence(timeout: uiTimeout), "Сериал не раскрылся")
  }

  func testLogoutAsksAndCancels() throws {
    let app = launchApp(seeded)
    openTab("Профиль", in: app)
    let logout = element("profile.logout", in: app)
    XCTAssertTrue(logout.waitForExistence(timeout: uiTimeout), "Нет «Выйти из аккаунта»")
    logout.tap()
    let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Скачанное останется")).firstMatch
    XCTAssertTrue(message.waitForExistence(timeout: uiTimeout), "В подтверждении нет текста о загрузках")
    XCTAssertTrue(app.staticTexts["Выйти из аккаунта?"].exists, "Нет заголовка подтверждения")
    let cancel = app.buttons["Отмена"].firstMatch
    if cancel.exists { cancel.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.2)).tap() }
    XCTAssertTrue(message.waitForNonExistence(timeout: uiTimeout), "Подтверждение не закрылось")
    XCTAssertTrue(logout.exists, "Профиль пропал: выход не должен был случиться")
  }

  /// Profile › «Отправить логи» says what the journal holds and opens the share sheet with the file; the sheet is
  /// closed without sharing anything.
  func testExportLogsOpensTheShareSheet() throws {
    let app = launchApp(seeded)
    openTab("Профиль", in: app)
    let row = element("profile.exportLogs", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: uiTimeout), "Нет «Отправить логи»")
    XCTAssertTrue(row.label.contains("Отправить логи"), "Подпись строки: «\(row.label)»")
    XCTAssertTrue(row.label.contains("Б"), "Нет размера журнала: «\(row.label)»")
    row.tap()
    let sheet = app.otherElements["ActivityListView"].firstMatch
    let fileName = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "KinoPub-logs-")).firstMatch
    XCTAssertTrue(waitUntil(timeout: 10) { sheet.exists || fileName.exists }, "Окно «Поделиться» не открылось")
    attachScreenshot("export-logs-share", of: app)
    let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Закрыть", "Close"])).firstMatch
    if close.exists { close.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap() }
    XCTAssertTrue(waitUntil(timeout: 5) { !sheet.exists && !fileName.exists }, "Окно не закрылось")
  }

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
    // The compact panel (phone) has no «Готово»: it is a sheet closed by a swipe down. The iPad's must have one.
    let done = element("player.episodes.done", in: app)
    if UIDevice.current.userInterfaceIdiom == .phone {
      element("player.episodes", in: app).swipeDown(velocity: .fast)
    } else {
      XCTAssertTrue(done.exists, "На iPad у панели серий нет «Готово»")
      done.tap()
    }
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

  /// «Следующая серия» / «Предыдущая серия» in the player of an episode mid-season, and (iPad, a phone on its side)
  /// every control of ours away from the top band (the system volume HUD, AVKit's corner buttons) and clear of
  /// AVKit's own buttons and title at the bottom. Nothing is tapped in the row (a skip stores a position).
  func testPlayerNextEpisodeAndControlsClearOfSystemControls() throws {
    // With TEST_RUNNER_FIXTURE_VIDEO (a local file URL) the video plays and AVKit draws its controls, so the
    // overlap check below has something to measure.
    var arguments = seeded
    if let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] { arguments += ["-fixtureVideoURL", video] }
    let app = launchApp(arguments)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout), "Нет серий на странице тайтла")
    episode.tap()
    let next = element("player.next", in: app)
    if !next.waitForExistence(timeout: uiTimeout) { element("player.container", in: app).tap() }
    XCTAssertTrue(next.waitForExistence(timeout: uiTimeout), "В плеере нет «Следующая серия»")
    XCTAssertEqual(next.label, "Следующая серия")
    XCTAssertTrue(next.isEnabled, "«Следующая серия» неактивна в середине сезона")
    try assertControlsClearOfSystemControls(app, shot: "player-row")
    // A phone on its side: the row is level with AVKit's ⟲ ▶ ⟳ and must stay clear of them too.
    let rotate = element("player.rotate", in: app)
    if rotate.exists {
      rotate.tap()
      _ = app.windows.firstMatch.waitForExistence(timeout: 2)
      Thread.sleep(forTimeInterval: 1.5)
      if !next.exists { element("player.container", in: app).tap() }
      XCTAssertTrue(next.waitForExistence(timeout: uiTimeout), "После поворота нет «Следующая серия»")
      try assertControlsClearOfSystemControls(app, shot: "player-row-landscape")
      XCTAssertFalse(element("player.startOver", in: app).exists, "Плавающая «С начала» вернулась (она в меню ⚙)")
    }
  }

  /// Every control of ours in the lower half, and none crosses an AVKit button, slider or text.
  private func assertControlsClearOfSystemControls(_ app: XCUIApplication, shot: String) throws {
    let ours = ["player.previous", "player.next", "player.episodes.open", "player.settings", "player.rotate"]
    let window = app.windows.firstMatch.frame
    if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir + "/\(shot).png"))
    }
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = shot
    attachment.lifetime = .keepAlways
    add(attachment)
    let ourFrames = ours.map { element($0, in: app) }.filter(\.exists).map(\.frame)
    XCTAssertGreaterThanOrEqual(ourFrames.count, 3, "\(shot): мало наших кнопок")
    for frame in ourFrames {
      XCTAssertGreaterThan(frame.minY, window.height * 0.5, "\(shot): кнопка в верхней половине: \(frame)")
    }
    if UIDevice.current.userInterfaceIdiom == .phone {
      // One capsule on the right: no ⏮, the segments in one row side by side.
      XCTAssertFalse(element("player.previous", in: app).exists, "\(shot): ⏮ на телефоне")
      let sorted = ourFrames.sorted { $0.minX < $1.minX }
      for (left, right) in zip(sorted, sorted.dropFirst()) {
        XCTAssertEqual(left.minY, right.minY, accuracy: 1, "\(shot): кнопки капсулы не в один ряд")
        XCTAssertLessThanOrEqual(right.minX - left.maxX, 11, "\(shot): кнопки капсулы разъехались")
      }
      XCTAssertGreaterThan(sorted.first?.minX ?? 0, window.width * 0.4, "\(shot): капсула не справа")
    }
    // Only what is inside the player (the title page stays in the tree under the full-screen cover). With the
    // fixtures the stream never loads, so AVKit may draw few controls here: the real layout is checked on a device.
    let system = element("player.container", in: app).descendants(matching: .any).allElementsBoundByIndex.filter { element in
      guard element.exists, !ours.contains(element.identifier), element.identifier != "player.container" else { return false }
      let type = element.elementType
      guard type == .button || type == .slider || type == .staticText else { return false }
      let frame = element.frame
      // Containers (the player view, AVKit's bar) span the screen; only real controls and texts count.
      return !frame.isEmpty && frame.width < window.width * 0.6 && frame.height < window.height * 0.3
    }
    for element in system where element.elementType != .other {
      for frame in ourFrames where frame.intersects(element.frame) && !frame.contains(element.frame) {
        XCTFail("\(shot): наша кнопка \(frame) пересекает «\(element.label)» (\(element.elementType.rawValue)) \(element.frame)")
      }
    }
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

  /// «All ›» of the personal picks on a landscape iPad looks like the other «Все ›» lists: a compact All / Movies /
  /// Series segment (not a segmented bar across the screen), pinned with the bar's title above the grid, so the
  /// posters scroll under the bar's edge effect instead of under a title floating alone (docs/specs/reco-list-ipad.md).
  func testRecommendationsListOnIPadIsCompact() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("Только iPad") }
    XCUIDevice.shared.orientation = .landscapeLeft
    /// The screen's shot: the app's own is drawn sideways in landscape.
    func attachScreen(_ name: String) {
      let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      attachment.name = name
      attachment.lifetime = .keepAlways
      add(attachment)
    }
    let app = launchApp(seeded + ["-mainRecoKind", "all", "-fixtureImages", "YES", "-fixtureFixedDates", "YES"])
    let all = element("main.reco.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout) || scrollUntil(all, in: app), "Нет «Все ›» у «Вам может понравиться»")
    all.tap()
    let card = element("recoList.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "В списке нет карточек")
    let window = app.windows.firstMatch.frame
    let kind = element("recoList.kind", in: app)
    XCTAssertTrue(kind.exists, "Нет переключателя Все / Фильмы / Сериалы")
    XCTAssertLessThan(kind.frame.width, window.width * 0.4, "Переключатель растянут на всю ширину: \(kind.frame)")
    for id in ["recoList.kind.all", "recoList.kind.movies", "recoList.kind.series"] {
      XCTAssertTrue(element(id, in: app).exists, "Нет «\(id)»")
    }
    attachScreen("reco-list-ipad-top")
    let title = app.navigationBars.staticTexts["Вам может понравиться"].firstMatch
    XCTAssertTrue(title.exists, "Нет заголовка в панели навигации")
    let restingTitle = title.frame
    let restingKind = kind.frame
    let restingCard = card.frame
    XCTAssertLessThanOrEqual(restingTitle.maxY, restingKind.minY, "Переключатель под заголовком: \(restingTitle) / \(restingKind)")
    XCTAssertLessThanOrEqual(restingKind.maxY, restingCard.minY, "Постеры под переключателем: \(restingKind) / \(restingCard)")
    // A slow drag that stops without momentum.
    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
    start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: .slow,
                thenHoldForDuration: 0.5)
    Thread.sleep(forTimeInterval: 1)
    attachScreen("reco-list-ipad-scrolled")
    // The first row really went under the bar (the fixture's two rows scroll by about a hundred points).
    XCTAssertLessThan(card.frame.minY, restingKind.maxY, "Список не ушёл под панель: \(card.frame)")
    // The title and the segment stay together at the top (one bar): the posters go under them.
    XCTAssertEqual(title.frame.minY, restingTitle.minY, accuracy: 2, "Заголовок уехал при прокрутке: \(title.frame)")
    XCTAssertEqual(kind.frame.minY, restingKind.minY, accuracy: 2, "Переключатель не закреплён под заголовком: \(kind.frame)")
    XCTAssertLessThan(title.frame.maxY, window.height * 0.2, "Заголовок посреди экрана: \(title.frame)")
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
    // Bookmarks, download and «···» share a row inside the window; «Буду смотреть» and «Поделиться» are in «···».
    let buttons = ["mediaItem.bookmarks", "title.download", "title.more"].map { element($0, in: app) }
    let window = app.windows.firstMatch.frame
    for button in buttons {
      XCTAssertTrue(button.exists)
      XCTAssertEqual(button.frame.midY, download.frame.midY, accuracy: 2, "Кнопки не в одном ряду")
      XCTAssertLessThanOrEqual(button.frame.maxX, window.maxX, "Кнопка вылезла за экран")
    }
    // «···» lists what used to be round buttons; the menu is closed again without picking anything.
    element("title.more", in: app).tap()
    XCTAssertTrue(app.buttons["Буду смотреть"].waitForExistence(timeout: uiTimeout), "В «···» нет «Буду смотреть»")
    XCTAssertTrue(app.buttons["Поделиться"].exists, "В «···» нет «Поделиться»")
    app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !app.buttons["Буду смотреть"].exists }, "Меню «···» не закрылось")
    let inProgress = app.descendants(matching: .any).matching(identifier: "episode.card")
      .matching(NSPredicate(format: "value CONTAINS[c] %@", "осталось 24")).firstMatch
    // On a phone the episodes are a list under the details.
    var swipes = 0
    while !inProgress.exists && swipes < 6 { app.swipeUp(); swipes += 1 }
    XCTAssertTrue(inProgress.waitForExistence(timeout: uiTimeout), "У начатой серии нет «осталось 24 мин»")
  }

  /// A long plot shows three lines ending «… ещё» (as in the mockup), not «ещё» on a line of its own; tapping it
  /// shows the whole text.
  func testPlotMoreSitsOnTheThirdLine() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    // «Офис» has the longest plot of the fixtures (about 1,300 characters): cut on the iPad too, which shows
    // about 600 characters.
    let office = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Офис")).firstMatch
    var swipes = 0
    while !office.isHittable && swipes < 6 {
      app.scrollViews.element(boundBy: 1).swipeLeft()
      swipes += 1
    }
    XCTAssertTrue(office.waitForExistence(timeout: uiTimeout), "Нет постера «Офис»")
    office.tap()
    // The cut plot is one button ending «… ещё», cut at a whole word; it reads the whole plot to VoiceOver.
    let more = element("title.plot.more", in: app)
    XCTAssertTrue(more.waitForExistence(timeout: uiTimeout), "Нет «ещё» у длинного описания")
    XCTAssertTrue(more.label.hasPrefix("Действие сериала"), "VoiceOver не читает всё описание: «\(more.label)»")
    let collapsed = more.frame.height
    more.tap()
    let plot = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Действие сериала")).firstMatch
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { !more.exists && plot.exists }, "Описание не раскрылось")
    XCTAssertGreaterThan(plot.frame.height, collapsed, "Описание не стало длиннее")
  }

  /// Kinopoisk and IMDb: the posters, the «Продолжить» cards and the title page say them (VoiceOver gets them in
  /// words); a title without scores says none.
  func testCardsAndTitlePageCarryTheRatings() throws {
    let app = launchApp(seeded)
    let shelf = element("main.shelf.hot", in: app)
    XCTAssertTrue(shelf.waitForExistence(timeout: uiTimeout), "Нет «Сейчас смотрят»")
    let posters = shelf.descendants(matching: .button).allElementsBoundByIndex
    XCTAssertTrue(posters.contains { ($0.value as? String ?? "").contains("Кинопоиск") },
                  "Постеры не называют Кинопоиск: \(posters.map { $0.value as? String ?? "" })")
    XCTAssertTrue(posters.contains { ($0.value as? String ?? "").contains("IMDb") }, "Постеры не называют IMDb")
    // The badge is drawn only: the name says the title first, the scores are in the value once.
    for poster in posters where !poster.label.isEmpty {
      XCTAssertFalse(poster.label.hasPrefix("КП") || poster.label.hasPrefix("IMDb"), "Бейдж попал в имя: «\(poster.label)»")
    }
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "Нет «Продолжить»")
    XCTAssertTrue(cards.allElementsBoundByIndex.contains { $0.label.contains("Кинопоиск") },
                  "Карточки «Продолжить» без рейтинга: \(cards.allElementsBoundByIndex.map(\.label))")
    cards.firstMatch.tap()
    let ratings = element("title.ratings", in: app)
    XCTAssertTrue(ratings.waitForExistence(timeout: uiTimeout), "На странице нет рейтингов")
    XCTAssertTrue(ratings.label.hasPrefix("Кинопоиск"), "Кинопоиск не первым: «\(ratings.label)»")
  }

  /// iPad: a plot of a few lines is shown whole (no «ещё» hiding a line or two), and the cut one keeps to the
  /// readable measure.
  func testShortPlotIsNotCutOnIPad() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    // «Пацаны»: a two-sentence plot.
    card.tap()
    let plot = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Действие сериала")).firstMatch
    XCTAssertTrue(plot.waitForExistence(timeout: uiTimeout), "Нет описания")
    XCTAssertFalse(element("title.plot.more", in: app).exists, "Короткое описание спрятано за «ещё»")
    XCTAssertLessThanOrEqual(plot.frame.width, 601, "Строки описания шире 600 pt")
  }

  /// The bookmarks capsule names the folder holding the title («Смотрю ▾»). Nothing is tapped.
  func testBookmarksCapsuleNamesTheFolder() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    card.tap()
    let bookmarks = element("mediaItem.bookmarks", in: app)
    XCTAssertTrue(bookmarks.waitForExistence(timeout: uiTimeout), "Нет кнопки закладок")
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { bookmarks.isEnabled }, "Кнопка закладок не включилась")
    XCTAssertEqual(bookmarks.value as? String, "Смотрю", "Кнопка не называет папку")
    XCTAssertTrue(app.staticTexts["Смотрю"].exists, "На кнопке не видно «Смотрю»")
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

  /// TVmaze's dates (docs/specs/tvos-1.3.md §17, fixture `-tvmazeSchedule YES`): the release line and «Даты: TVmaze»
  /// under the facts, the date in the episode rows and the episodes still to come at the end of season 2. Without the
  /// fixture the page says nothing about dates.
  func testTitleShowsReleaseDates() throws {
    let app = launchApp(seeded + ["-tvmazeSchedule", "YES", "-fixtureFixedDates", "YES", "-openURL", "kinopub://item/990001"])
    let release = element("title.release", in: app)
    XCTAssertTrue(release.waitForExistence(timeout: uiTimeout), "Нет строки выхода серий")
    XCTAssertTrue(release.label.contains("С2 · Э7"), "Строка выхода не о С2 · Э7: \(release.label)")
    XCTAssertTrue(app.staticTexts["Даты: TVmaze"].firstMatch.exists, "Нет атрибуции «Даты: TVmaze»")
    let upcoming = app.descendants(matching: .any).matching(identifier: "episode.upcoming")
    var swipes = 0
    while !(upcoming.firstMatch.exists && upcoming.firstMatch.isHittable) && swipes < 6 { app.swipeUp(); swipes += 1 }
    XCTAssertEqual(upcoming.count, 3, "Не три будущие серии в конце сезона 2")
    XCTAssertTrue(upcoming.firstMatch.label.contains("Скоро появится"), "Первая будущая: \(upcoming.firstMatch.label)")
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = "title-upcoming-ipad"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func testTitleWithoutScheduleHasNoReleaseLine() throws {
    let app = launchApp(seeded + ["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(app.staticTexts["Пацаны"].firstMatch.waitForExistence(timeout: uiTimeout), "Страница сериала не открылась")
    sleep(2)
    XCTAssertFalse(element("title.release", in: app).exists, "Строка выхода без расписания")
    XCTAssertFalse(app.staticTexts["Даты: TVmaze"].firstMatch.exists)
  }

  /// On a sick server Home keeps the saved shelves («Продолжить», «Сейчас смотрят» from their snapshots) and never
  /// says «session expired» or «nothing found» (runs without an account, so it also covers a signed-out simulator).
  func testHomeKeepsShelvesOnASickServer() throws {
    let app = launchApp(seeded)
    XCTAssertTrue(element("continueWatching.card", in: app).waitForExistence(timeout: uiTimeout), "Полки пропали")
    XCTAssertTrue(element("main.shelf.hot", in: app).waitForExistence(timeout: uiTimeout), "Нет «Сейчас смотрят»")
    XCTAssertFalse(app.staticTexts["Сессия истекла. Войдите снова."].exists, "При сбое сервера «Сессия истекла»")
    XCTAssertFalse(app.staticTexts["Ничего не найдено"].exists, "Сбой показан как «Ничего не найдено»")
  }

  /// Home has no catalog any more: the catalog of every kind is on Discover.
  func testHomeHasNoCatalog() throws {
    let app = launchApp(seeded)
    XCTAssertTrue(element("main.shelf.hot", in: app).waitForExistence(timeout: uiTimeout), "Нет «Сейчас смотрят»")
    XCTAssertFalse(app.buttons["catalog.poster"].exists, "На Главной снова каталог")
    XCTAssertFalse(element("main.typeMenu", in: app).exists, "На Главной снова меню типа и сортировки")
  }

  /// Discover opens at «Всё»: the feed starts with the collections and has no «Сейчас смотрят» (that is on Home).
  func testDiscoverOpensAtAllWithoutHot() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let all = element("discover.type.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Всё»")
    XCTAssertTrue(all.isSelected, "«Всё» не выбрано при входе")
    XCTAssertTrue(element("discover.shelf.fresh", in: app).waitForExistence(timeout: uiTimeout), "Нет «Новинок»")
    XCTAssertFalse(element("discover.shelf.hot", in: app).exists, "«Сейчас смотрят» осталось в Обзоре")
  }

  /// A type opens its catalog (an error with Retry on a sick server, never «nothing found»); «Всё» brings the feed back.
  func testTypeSegmentShowsCatalogAndAllReturns() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let series = element("discover.type.serial", in: app)
    XCTAssertTrue(series.waitForExistence(timeout: uiTimeout), "Нет «Сериалы»")
    series.tap()
    XCTAssertTrue(waitUntil(timeout: 5) { series.isSelected }, "«Сериалы» не выбраны")
    XCTAssertTrue(element("search.error", in: app).waitForExistence(timeout: networkTimeout), "Каталог не показал ошибку сервера")
    XCTAssertFalse(app.staticTexts["Ничего не найдено"].exists)
    element("discover.type.all", in: app).tap()
    XCTAssertTrue(element("discover.shelf.fresh", in: app).waitForExistence(timeout: uiTimeout), "«Всё» не вернуло ленту")
    XCTAssertTrue(element("discover.type.all", in: app).isSelected)
  }

  /// «Фильтры» from «Всё»: a criterion picked in the sheet opens Movies under it and the sheet stays; the catalog
  /// then shows the order menu and the grid / list switch.
  func testDiscoverFilterSheetSurvivesTypeFlip() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let filters = element("discover.filters", in: app)
    XCTAssertTrue(filters.waitForExistence(timeout: uiTimeout), "Нет «Фильтры»")
    filters.tap()
    XCTAssertTrue(app.navigationBars["Фильтры"].waitForExistence(timeout: uiTimeout), "Лист фильтров не открылся")
    let year = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Год выхода'")).firstMatch
    XCTAssertTrue(year.waitForExistence(timeout: uiTimeout), "Нет строки «Год выхода»")
    year.tap()
    let thisYear = app.buttons["Этот год"].firstMatch
    XCTAssertTrue(thisYear.waitForExistence(timeout: uiTimeout), "Нет пункта «Этот год»")
    thisYear.tap()
    Thread.sleep(forTimeInterval: 1)
    XCTAssertTrue(app.buttons["filter.done"].exists, "Лист фильтров закрылся после выбора")
    XCTAssertTrue(element("discover.type.movie", in: app).isSelected, "Фильтр из «Всё» не открыл «Фильмы»")
    app.buttons["filter.done"].firstMatch.tap()
    XCTAssertTrue(element("discover.sort", in: app).waitForExistence(timeout: networkTimeout)
                  || element("search.error", in: app).exists, "Нет ни сортировки, ни ошибки в каталоге")
  }

  /// iPad: «Продолжить» is one big card and a list beside it; every «…» keeps a 44 pt tap area.
  func testContinueHeroAndRowsOnIPad() throws {
    let app = launchApp(seeded)
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "Нет «Продолжить»")
    guard app.windows.firstMatch.frame.width > 700 else { throw XCTSkip("Только на iPad") }
    XCTAssertGreaterThanOrEqual(cards.count, 2, "Нет списка рядом с большой карточкой")
    let hero = cards.element(boundBy: 0).frame, row = cards.element(boundBy: 1).frame
    XCTAssertGreaterThan(hero.height, row.height * 2, "Первая карточка не большая")
    XCTAssertGreaterThan(row.minX, hero.maxX, "Список не справа от большой карточки")
    for more in app.descendants(matching: .any).matching(identifier: "continueWatching.more").allElementsBoundByIndex {
      XCTAssertGreaterThanOrEqual(more.frame.height, 44, "«…» меньше 44 pt")
    }
    // «Все» is always there, like «Новые серии».
    XCTAssertTrue(element("main.continue.all", in: app).exists, "Нет «Все» у «Продолжить»")
  }

  // MARK: - iPad sidebar, pull to refresh, the resume button

  /// The sidebar's toggle; `open` puts the sidebar in that state. Returns whether it was open before.
  @discardableResult
  private func setSidebar(open: Bool, in app: XCUIApplication) -> Bool {
    let wasOpen = app.cells["Главная"].waitForExistence(timeout: 2)
    if wasOpen != open {
      let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'панел' OR label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch
      if toggle.waitForExistence(timeout: 3) { toggle.tap() }
      _ = waitUntil(timeout: 3) { app.cells["Главная"].exists == open }
      Thread.sleep(forTimeInterval: 1)
    }
    return wasOpen
  }

  /// With the sidebar open the «Продолжить» cards stay on screen (they used to keep the old width and run off the
  /// right edge) and a shelf scrolled sideways does not slide under the sidebar.
  func testHomeFitsBesideTheSidebar() throws {
    let app = launchApp(seeded)
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "Нет «Продолжить»")
    guard app.windows.firstMatch.frame.width > 700 else { throw XCTSkip("Только на iPad") }
    let wasOpen = setSidebar(open: true, in: app)
    defer { setSidebar(open: wasOpen, in: app) }
    XCTAssertTrue(app.cells["Главная"].exists, "Боковая панель не открылась")
    let window = app.windows.firstMatch.frame
    for card in cards.allElementsBoundByIndex {
      XCTAssertLessThanOrEqual(card.frame.maxX, window.maxX + 1, "Карточка «Продолжить» уходит за край экрана")
    }
    // The shelves clip at their leading edge (`shelfScrollClip`): a poster scrolled past it is cut at the sidebar.
    // Accessibility frames ignore the clip, so that part is checked on screenshots only.
  }

  /// A pull on Home keeps the spinner while the shelves reload; with the server down it then says so, and the
  /// shelves stay.
  func testPullToRefreshSaysWhenItFails() throws {
    let app = launchApp(seeded)
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "Нет «Продолжить»")
    // Without the sidebar (a test before may leave it open; with it the pull is a rare case, not covered here).
    if app.windows.firstMatch.frame.width > 700 { _ = setSidebar(open: false, in: app) }
    let feed = element("main.feed", in: app)
    // A slow, long pull (a quick swipe does not reach the refresh threshold).
    // From below the phone's large title (a drag that starts on it does not pull the feed).
    let from = feed.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.3))
    from.press(forDuration: 0.2, thenDragTo: feed.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.95)),
               withVelocity: 300, thenHoldForDuration: 1.0)
    XCTAssertTrue(element("main.refresh.failed", in: app).waitForExistence(timeout: 12), "Нет «Не удалось обновить»")
    XCTAssertTrue(cards.firstMatch.exists, "«Продолжить» пропало после неудачного обновления")
  }

  /// iPad: the resume button reads «Продолжить · С2 · Э4» as on every device (VoiceOver hears «сезон 2, серия 4»),
  /// and with the sidebar open the buttons stay on one row.
  func testResumeButtonStaysOnOneRowOnIPad() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout))
    guard app.windows.firstMatch.frame.width > 700 else { throw XCTSkip("Только на iPad") }
    let wasOpen = setSidebar(open: false, in: app)
    defer { setSidebar(open: wasOpen, in: app) }
    card.tap()
    let primary = element("mediaItem.primary", in: app)
    let bookmarks = element("mediaItem.bookmarks", in: app)
    XCTAssertTrue(primary.waitForExistence(timeout: uiTimeout), "Нет кнопки «Продолжить»")
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { primary.label.contains("сезон") }, "VoiceOver не слышит сезон полностью: «\(primary.label)»")
    XCTAssertEqual(primary.frame.midY, bookmarks.frame.midY, accuracy: 4, "Кнопки не в одну строку")
    setSidebar(open: true, in: app)
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { abs(primary.frame.midY - bookmarks.frame.midY) < 4 },
                  "С открытой панелью кнопки переехали на вторую строку")
  }

  /// Bookmarks is one screen: the folders as segments over the grid of the picked one; an empty folder says so,
  /// and the folder picked is there after a relaunch. Nothing is added to or removed from a folder.
  func testBookmarksFolderSegmentsSwitchTheGrid() throws {
    // Starts at the first folder (the launch argument wins over what the app remembered).
    var app = launchApp(seeded + ["-bookmarks.selectedFolder", "1"])
    openTab("Закладки", in: app)
    let folders = app.buttons.matching(identifier: "bookmarks.folder")
    XCTAssertTrue(folders.firstMatch.waitForExistence(timeout: uiTimeout), "Нет папок")
    XCTAssertEqual(folders.count, 4)
    XCTAssertEqual(folders.matching(NSPredicate(format: "isSelected == true")).count, 1, "Выбрана не одна папка")
    let posters = app.buttons.matching(identifier: "bookmarks.poster")
    XCTAssertTrue(posters.firstMatch.waitForExistence(timeout: uiTimeout), "Нет постеров папки")
    let first = posters.count
    let favourites = folders.matching(NSPredicate(format: "label BEGINSWITH %@", "Избранное")).firstMatch
    favourites.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { favourites.isSelected && posters.count != first }, "Папка не переключилась")
    folders.matching(NSPredicate(format: "label BEGINSWITH %@", "Пусто")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["В этой папке пусто"].waitForExistence(timeout: uiTimeout), "Нет пустого состояния")
    app.terminate()
    app = launchApp(seeded)
    openTab("Закладки", in: app)
    let empty = app.buttons.matching(identifier: "bookmarks.folder").matching(NSPredicate(format: "label BEGINSWITH %@", "Пусто")).firstMatch
    XCTAssertTrue(empty.waitForExistence(timeout: uiTimeout))
    XCTAssertTrue(empty.isSelected, "Папка не запомнилась")
    app.buttons.matching(identifier: "bookmarks.folder").firstMatch.tap()
  }

  /// A bookmarked poster opens its title page; «По году» reorders the folder on the device.
  func testBookmarksPosterOpensTitleAndSortReorders() throws {
    let app = launchApp(seeded + ["-bookmarks.selectedFolder", "1"])
    openTab("Закладки", in: app)
    let posters = app.buttons.matching(identifier: "bookmarks.poster")
    XCTAssertTrue(posters.firstMatch.waitForExistence(timeout: uiTimeout), "Нет постеров")
    let before = posters.firstMatch.label
    element("bookmarks.sort", in: app).tap()
    // «Бруклин 9-9» comes first by title too; by year the 2026 titles do.
    let byYear = app.buttons["По году"]
    XCTAssertTrue(byYear.waitForExistence(timeout: uiTimeout), "Нет «По году»")
    byYear.tap()
    XCTAssertTrue(waitUntil(timeout: uiTimeout) { posters.firstMatch.label != before }, "Порядок не изменился")
    posters.firstMatch.tap()
    XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: uiTimeout), "Страница тайтла не открылась")
  }

  /// Profile → «Устройство» shows what the server sends to this device (fixture: HEVC on, 4K and HDR off, the device
  /// can do HDR); a server that does not answer says so and the player still opens. Read-only: nothing is written.
  func testProfileDeviceSection() throws {
    let app = launchApp(seeded + ["-deviceFixture", "YES"])
    openTab("Профиль", in: app)
    let section = element("profile.device", in: app)
    XCTAssertTrue(section.waitForExistence(timeout: uiTimeout), "Нет раздела «Устройство»")
    let codecs = element("profile.device.codecs", in: app)
    if !codecs.waitForExistence(timeout: uiTimeout) { app.swipeUp() }
    XCTAssertTrue(codecs.waitForExistence(timeout: uiTimeout), "Нет строки «Кодеки»")
    XCTAssertTrue(codecs.label.contains("H.264 · HEVC"), "Кодеки: \(codecs.label)")
    XCTAssertTrue(element("profile.device.model", in: app).exists, "Нет строки «Модель»")
    XCTAssertTrue(element("profile.device.uhd", in: app).label.contains("Выкл."), "4K не «Выкл»")
    XCTAssertTrue(element("profile.device.hdr", in: app).exists, "Нет строки HDR")
    XCTAssertFalse(element("profile.device.state", in: app).exists, "«Сервер не ответил» при ответе")
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "profile-device"
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testProfileDeviceSaysWhenTheServerIsSilent() throws {
    let app = launchApp(seeded)
    openTab("Профиль", in: app)
    let state = element("profile.device.state", in: app)
    if !state.waitForExistence(timeout: 20) { app.swipeUp() }
    XCTAssertTrue(state.waitForExistence(timeout: uiTimeout), "Нет «Сервер не ответил»")
    XCTAssertFalse(element("profile.device.codecs", in: app).exists)
    // The player does not depend on it.
    openTab("Главная", in: app)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    card.tap()
    let episode = element("episode.card", in: app)
    XCTAssertTrue(episode.waitForExistence(timeout: uiTimeout))
    episode.tap()
    XCTAssertTrue(element("player.container", in: app).waitForExistence(timeout: uiTimeout), "Плеер не открылся")
  }

  /// Home is titled «Главная» on a phone (an iPad has no bar over the feed, as in the mockup); no dice on it.
  func testHomeIsTitledMain() throws {
    let app = launchApp(seeded)
    XCTAssertTrue(element("main.feed", in: app).waitForExistence(timeout: uiTimeout), "Главная не открылась")
    XCTAssertFalse(app.buttons["main.tonight"].exists, "Кубик на Главной остался")
    if UIDevice.current.userInterfaceIdiom == .phone {
      XCTAssertTrue(app.navigationBars["Главная"].exists, "Заголовок не «Главная»")
    }
  }

  /// Discover's segments («Всё» and every kind of content) are one row.
  func testDiscoverTypeSegmentsAreOneRow() throws {
    let app = launchApp(seeded)
    openTab("Обзор", in: app)
    let segments = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'discover.type.'"))
    XCTAssertTrue(segments.firstMatch.waitForExistence(timeout: uiTimeout), "Нет вкладок типов")
    XCTAssertEqual(segments.count, 8, "Ожидались «Всё» и 7 типов")
    let rows = Set(segments.allElementsBoundByIndex.map { Int($0.frame.midY.rounded()) })
    XCTAssertEqual(rows.count, 1, "Вкладки типов не в одну строку: \(rows.sorted())")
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

  // MARK: - Library, «Продолжить» › «Все», «Новые серии» › «Все», «Случайная серия»

  /// «Библиотека» is one tab: Bookmarks and Downloads behind a switch under its title.
  func testLibrarySwitchesBetweenBookmarksAndDownloads() throws {
    let app = launchApp(seeded)
    openTab("Библиотека", in: app)
    XCTAssertTrue(app.navigationBars["Библиотека"].waitForExistence(timeout: uiTimeout), "Нет заголовка «Библиотека»")
    let bookmarks = element("library.bookmarks", in: app)
    let downloads = element("library.downloads", in: app)
    XCTAssertTrue(bookmarks.waitForExistence(timeout: uiTimeout) && downloads.exists, "Нет переключателя Закладки | Скачанное")
    downloads.tap()
    let downloaded = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'downloads.'")).firstMatch
    XCTAssertTrue(downloaded.waitForExistence(timeout: uiTimeout), "«Скачанное» не показало загрузки")
    XCTAssertTrue(downloads.isSelected, "«Скачанное» не выбрано")
    bookmarks.tap()
    XCTAssertTrue(waitUntil(timeout: 5) { bookmarks.isSelected }, "«Закладки» не выбраны")
    XCTAssertFalse(app.tabBars.buttons["Загрузки"].exists, "Отдельная вкладка «Загрузки» осталась")
  }

  /// iPad: the big card and four beside it; «Все 7 ›» opens one row per title with a kind filter.
  func testContinueAllListsEveryTitleOnce() throws {
    try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "На телефоне «Все» только когда больше 12")
    let app = launchApp(seeded)
    XCTAssertTrue(element("continueWatching.title", in: app).waitForExistence(timeout: uiTimeout), "Нет «Продолжить»")
    let cards = app.descendants(matching: .any).matching(identifier: "continueWatching.card")
    XCTAssertEqual(cards.count, 5, "На Главной должно быть 5 карточек «Продолжить»")
    let all = element("main.continue.all", in: app)
    XCTAssertTrue(all.exists, "Нет «Все ›» при 7 тайтлах")
    all.tap()
    XCTAssertTrue(element("continue.all", in: app).waitForExistence(timeout: uiTimeout), "«Все» не открыл список")
    let rows = app.descendants(matching: .any).matching(identifier: "continue.row")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: uiTimeout))
    XCTAssertEqual(rows.count, 7, "Строк должно быть по одной на тайтл")
    XCTAssertEqual(app.buttons.matching(identifier: "continue.row.play").count, 7, "Нет «Смотреть» в строках")
    element("continue.filter.movies", in: app).tap()
    XCTAssertTrue(waitUntil(timeout: 5) { rows.count == 1 }, "Фильтр «Фильмы»: \(rows.count) строк, ждали 1")
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.lifetime = .keepAlways
    add(shot)
  }

  /// «Продолжить» › «Все»: a row's «Смотреть» goes through `NavigationState.play` (player, or the page on failure).
  func testContinueAllRowPlays() throws {
    try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "На телефоне «Все» только когда больше 12")
    let app = launchApp(seeded)
    let all = element("main.continue.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›» у «Продолжить»")
    all.tap()
    let play = app.buttons.matching(identifier: "continue.row.play").firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: uiTimeout), "Нет «Смотреть» в строках")
    play.tap()
    // The fixtures answer the title's details (`ContinueDetailsCache`) with a server error, so `play` falls back to
    // the title page after its retry. That the page came through `play` and not `openPage` is not visible here (the
    // row's spinner is inside the button, out of the accessibility tree): this guards against ▶ doing nothing.
    let player = element("player.container", in: app)
    let page = element("mediaItem.primary", in: app)
    XCTAssertTrue(waitUntil(timeout: 40) { player.exists || page.exists }, "«Смотреть» не открыл ни плеер, ни страницу")
  }

  /// «Новые серии» › «Все» is not empty: the saved shows, each with ▶.
  func testNewEpisodesAllShowsTheShows() throws {
    let app = launchApp(seeded)
    let all = element("main.newEpisodes.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout) || scrollUntil(all, in: app), "Нет «Все ›» у «Новых серий»")
    all.tap()
    let cards = app.descendants(matching: .any).matching(identifier: "newEpisodesList.card")
    XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: uiTimeout), "«Новые серии» › «Все» пустой")
    XCTAssertGreaterThanOrEqual(cards.count, 3, "Показаны не все сериалы")
    XCTAssertTrue(app.buttons["newEpisodesList.play"].firstMatch.exists, "Нет ▶ у сериала")
  }

  /// A show's «Серии» header has «Случайная серия» (just a button, no menu).
  func testSeriesPageHasRandomEpisodeButton() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")
    // The card plays; its «⋯» › «Выбрать серию» opens the page at its episodes.
    element("continueWatching.more", in: app).tap()
    let choose = element("continueWatching.chooseEpisode", in: app)
    XCTAssertTrue(choose.waitForExistence(timeout: uiTimeout), "Нет «Выбрать серию»")
    choose.tap()
    let random = element("title.randomEpisode", in: app)
    XCTAssertTrue(random.waitForExistence(timeout: uiTimeout) || scrollUntil(random, in: app), "Нет «Случайная серия»")
    // The page scrolls to the current episode; on a phone the «Серии» header may then sit under the bar.
    if !random.isHittable { app.swipeDown() }
    XCTAssertTrue(random.isHittable, "«Случайная серия» не нажимается")
  }

  /// iPhone: a short swipe on a downloaded film shows «Удалить» as a red circle with a trash icon (the app's white tint
  /// used to fill it, so the circle was blank white). Delete is never tapped.
  func testDownloadsSwipeDeleteIsRed() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("На iPad готовые загрузки в две колонки, без свайпа")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    openTab("Загрузки", in: app)
    let single = element("downloads.single", in: app)
    XCTAssertTrue(single.waitForExistence(timeout: uiTimeout), "Нет скачанного фильма")
    let start = single.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    let end = single.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
    let delete = app.buttons["Удалить"].firstMatch
    XCTAssertTrue(delete.waitForExistence(timeout: uiTimeout), "Действие «Удалить» не появилось")
    sleep(1)
    let shot = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: shot)
    attachment.name = "downloads-swipe-delete"
    attachment.lifetime = .keepAlways
    add(attachment)
    // The circle sits above the «Удалить» caption: sample its fill left of the icon.
    let frame = delete.frame
    let point = CGPoint(x: frame.minX + frame.width * 0.22, y: frame.minY + frame.width * 0.45)
    let color = try XCTUnwrap(Self.pixel(of: shot.image, at: point), "Не прочитать цвет кнопки")
    XCTAssertTrue(color.red > 0.6 && color.green < 0.45 && color.blue < 0.45,
                  "Кнопка «Удалить» не красная: r=\(color.red) g=\(color.green) b=\(color.blue)")
  }

  /// The colour of one point (in screen points) of a screenshot.
  private static func pixel(of image: UIImage, at point: CGPoint) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
    guard let cgImage = image.cgImage else { return nil }
    let scale = CGFloat(cgImage.width) / image.size.width
    let x = Int(point.x * scale), y = Int(point.y * scale)
    guard x >= 0, y >= 0, x < cgImage.width, y < cgImage.height else { return nil }
    var bytes = [UInt8](repeating: 0, count: 4)
    guard let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    context.draw(cgImage, in: CGRect(x: -x, y: y - cgImage.height + 1, width: cgImage.width, height: cgImage.height))
    return (CGFloat(bytes[0]) / 255, CGFloat(bytes[1]) / 255, CGFloat(bytes[2]) / 255)
  }

  /// «Скачанное»: a downloaded show and film have the shared title menu before «Удалить». Delete is never tapped.
  func testDownloadsLongPressOffersOpenPage() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    openTab("Загрузки", in: app)
    let show = element("downloads.show", in: app)
    XCTAssertTrue(show.waitForExistence(timeout: uiTimeout), "Нет скачанного сериала")
    show.press(forDuration: 1.2)
    let open = element("downloads.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В меню сериала нет «Открыть страницу»")
    XCTAssertTrue(element("downloads.chooseEpisode", in: app).exists, "В меню сериала нет «Выбрать серию»")
    XCTAssertTrue(element("downloads.deleteAll", in: app).exists, "В меню сериала нет «Удалить все серии»")
    tapNeutralArea(in: app)
    XCTAssertTrue(waitUntil(timeout: 5) { !open.exists }, "Меню сериала не закрылось")

    // On the iPad the film stands right of a show: its own menu must open, not the neighbour's.
    let single = element("downloads.single", in: app)
    guard single.waitForExistence(timeout: uiTimeout) else { return }
    single.press(forDuration: 1.2)
    XCTAssertTrue(element("downloads.delete", in: app).waitForExistence(timeout: uiTimeout), "В меню фильма нет «Удалить»")
    XCTAssertTrue(open.exists, "В меню фильма нет «Открыть страницу»")
    XCTAssertFalse(element("downloads.chooseEpisode", in: app).exists, "У фильма есть «Выбрать серию»")
    open.tap()
    XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: networkTimeout) ||
                  app.navigationBars.buttons["BackButton"].firstMatch.waitForExistence(timeout: 2),
                  "«Открыть страницу» из «Скачанного» не открыл страницу")
  }

  /// «Закладки»: a poster's long press has «Открыть страницу» and it opens the page in the Library's stack.
  func testBookmarksPosterLongPressOffersOpenPage() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    openTab("Закладки", in: app)
    let poster = element("bookmarks.poster", in: app)
    guard poster.waitForExistence(timeout: uiTimeout) else { throw XCTSkip("В снимке нет закладок") }
    poster.press(forDuration: 1.2)
    let open = element("poster.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В меню закладки нет «Открыть страницу»")
    open.tap()
    XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: networkTimeout),
                  "«Открыть страницу» из закладок не открыл страницу")
  }

  /// A poster on a pushed screen (Recommendations › «Все») still has «Открыть страницу» on the long press.
  func testPushedScreenPosterHasOpenPage() throws {
    XCUIDevice.shared.orientation = .portrait
    let app = launchApp(seeded)
    let all = element("main.reco.all", in: app)
    var swipes = 0
    while !all.exists && swipes < 6 { app.swipeUp(); swipes += 1 }
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout), "Нет «Все ›» у «Вам может понравиться»")
    all.tap()
    let card = element("recoList.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "В списке нет карточек")
    card.press(forDuration: 1.2)
    let open = element("poster.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "У постера на вложенном экране нет «Открыть страницу»")
    open.tap()
    XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: networkTimeout),
                  "«Открыть страницу» не открыл страницу")
  }

  /// «Новые серии»: the shelf card and the «Все» row have the shared title menu, with the shelf's own entries after it.
  func testNewEpisodesMenusOfferOpenPageAndChooseEpisode() throws {
    let app = launchApp(seeded)
    let card = element("main.newEpisodes.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout) || scrollUntil(card, in: app), "Нет карточек «Новые серии»")
    card.press(forDuration: 1.2)
    let open = element("newEpisodes.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В меню карточки нет «Открыть страницу»")
    XCTAssertTrue(element("newEpisodes.chooseEpisode", in: app).exists, "В меню карточки нет «Выбрать серию»")
    XCTAssertTrue(element("newEpisodes.hide", in: app).exists, "В меню карточки нет «Больше не показывать»")
    XCTAssertTrue(element("newEpisodes.hideShelf", in: app).exists, "В меню карточки нет «Скрыть «Новые серии»»")
    tapNeutralArea(in: app)

    let all = element("main.newEpisodes.all", in: app)
    XCTAssertTrue(all.waitForExistence(timeout: uiTimeout) || scrollUntil(all, in: app), "Нет «Все ›» у «Новых серий»")
    all.tap()
    let row = element("newEpisodesList.card", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: uiTimeout), "«Все» пустой")
    row.press(forDuration: 1.2)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В меню строки нет «Открыть страницу»")
    XCTAssertTrue(element("newEpisodes.chooseEpisode", in: app).exists, "В меню строки нет «Выбрать серию»")
    open.tap()
    let page = element("title.randomEpisode", in: app)
    XCTAssertTrue(page.waitForExistence(timeout: uiTimeout) || scrollUntil(page, in: app), "Страница не открылась")
  }

  /// «Продолжить» › «Все»: a row has the same menu as the Home card, in «⋯» and on the long press.
  func testContinueAllRowHasTheCardMenu() throws {
    let app = launchApp(seeded)
    let all = element("main.continue.all", in: app)
    guard all.waitForExistence(timeout: uiTimeout) else { throw XCTSkip("«Все» показывается только если тайтлов больше, чем на Главной") }
    all.tap()
    let row = element("continue.row", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: uiTimeout), "Нет строк в «Все»")

    element("continue.row.more", in: app).tap()
    let open = element("continueWatching.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В «⋯» строки нет «Открыть страницу»")
    XCTAssertTrue(element("continueWatching.hide", in: app).exists, "В «⋯» строки нет «Убрать»")
    tapNeutralArea(in: app)

    row.press(forDuration: 1.2)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "У строки нет меню долгого нажатия")
    open.tap()
    let page = element("title.randomEpisode", in: app)
    XCTAssertTrue(page.waitForExistence(timeout: uiTimeout) || scrollUntil(page, in: app), "Страница не открылась")
  }

  /// A Home «Продолжить» card opens its title page from «⋯» and from the long press alike.
  func testContinueCardOpensTitlePageFromMenuAndLongPress() throws {
    let app = launchApp(seeded)
    let card = element("continueWatching.card", in: app)
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет карточки «Продолжить»")

    element("continueWatching.more", in: app).tap()
    let open = element("continueWatching.openPage", in: app)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В «⋯» нет «Открыть страницу»")
    open.tap()
    let page = element("title.randomEpisode", in: app)
    XCTAssertTrue(page.waitForExistence(timeout: uiTimeout) || scrollUntil(page, in: app), "Страница сериала не открылась из «⋯»")

    // By identifier: on the iPad the first bar button is the sidebar toggle.
    app.navigationBars.buttons["BackButton"].firstMatch.tap()
    XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Не вернулись на Главную")
    card.press(forDuration: 1.2)
    XCTAssertTrue(open.waitForExistence(timeout: uiTimeout), "В меню долгого нажатия нет «Открыть страницу»")
    open.tap()
    XCTAssertTrue(page.waitForExistence(timeout: uiTimeout) || scrollUntil(page, in: app), "Страница сериала не открылась из долгого нажатия")
  }

  /// Sign-in: a tap on «Скопировать» (or on the code) copies it and says «Скопировано» for a while (the pasteboard is
  /// not read here: that would ask for paste permission; checked by hand with `simctl pbpaste`).
  func testActivationCodeCopies() {
    let app = launchApp(["-seedFixtures", "YES", "-fixtureActivation", "YES"])
    let copy = app.buttons["auth.copyCode"].firstMatch
    XCTAssertTrue(copy.waitForExistence(timeout: uiTimeout), "Нет «Скопировать» под кодом")
    let enabled = NSPredicate(format: "isEnabled == true")
    expectation(for: enabled, evaluatedWith: copy)
    waitForExpectations(timeout: 10)
    XCTAssertEqual(copy.value as? String, "idle")
    copy.tap()
    XCTAssertEqual(copy.value as? String, "copied", "После копирования нет «Скопировано»")
    XCTAssertTrue(copy.label.contains("Скопировано"), "Подпись не сменилась: \(copy.label)")
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "auth-copied"; shot.lifetime = .keepAlways; add(shot)
    let idle = NSPredicate(format: "value == 'idle'")
    expectation(for: idle, evaluatedWith: copy)
    waitForExpectations(timeout: 5)
    app.buttons["auth.code"].firstMatch.tap()
    XCTAssertEqual(copy.value as? String, "copied", "Тап по коду не скопировал")
  }

  /// A stored session the server no longer takes (simulated in memory; the simulator's own sign-in is untouched):
  /// the refused refresh, or calls refused right after a fresh token, end on the sign-in screen saying why,
  /// not on shelves of «Сервер не отвечает».
  func testRevokedSessionAsksToSignIn() {
    for mode in ["reject", "ok"] {
      let app = launchApp(["-simulateRevokedSession", mode])
      let expired = app.descendants(matching: .any)["auth.sessionExpired"].firstMatch
      XCTAssertTrue(expired.waitForExistence(timeout: 40), "\(mode): нет экрана входа с «Сеанс завершён»")
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "revoked-\(mode)"; shot.lifetime = .keepAlways; add(shot)
      app.terminate()
    }
  }

  // MARK: - Reduce Motion (review step C)

  /// With Reduce Motion (forced by `-forceReduceMotion YES`) and without it, the offline banner and the phone's
  /// resume bar still come and go: only their transition changes (a fade instead of a slide).
  func testBannersComeAndGoWithAndWithoutReduceMotion() throws {
    XCUIDevice.shared.orientation = .portrait
    for reduced in [false, true] {
      let app = launchApp(seeded + ["-simulateOffline", "YES", "-forceReduceMotion", reduced ? "YES" : "NO"])
      let card = element("continueWatching.card", in: app)
      XCTAssertTrue(card.waitForExistence(timeout: uiTimeout), "Нет Главной (reduce motion \(reduced))")
      let banner = element("offlineBanner", in: app)
      openTab("Обзор", in: app)
      XCTAssertTrue(banner.waitForExistence(timeout: uiTimeout), "Нет баннера «нет связи» (reduce motion \(reduced))")
      openTab("Главная", in: app)
      XCTAssertTrue(waitForDisappearance(banner), "Баннер не ушёл на Главной (reduce motion \(reduced))")
      guard UIDevice.current.userInterfaceIdiom == .phone else { app.terminate(); continue }
      card.tap()
      XCTAssertTrue(element("mediaItem.primary", in: app).waitForExistence(timeout: uiTimeout))
      let bar = element("mediaItem.resumeBar", in: app)
      app.swipeUp(); app.swipeUp()
      XCTAssertTrue(bar.waitForExistence(timeout: uiTimeout), "Нет плашки «Продолжить» (reduce motion \(reduced))")
      for _ in 0..<4 { app.swipeDown() }
      XCTAssertTrue(waitForDisappearance(bar), "Плашка не ушла (reduce motion \(reduced))")
      app.terminate()
    }
  }


  // MARK: - Downloads progress (review step G)

  /// `-fixtureDownloadProgress YES`: a fake download moves 1 % every 0.3 s. Its row text and the storage line follow
  /// it while the grouped library is no longer rebuilt on every tick.
  func testDownloadProgressMovesTheRowAndTheStorageLine() throws {
    let app = launchApp(seeded + ["-fixtureDownloadProgress", "YES"])
    XCTAssertTrue(element("continueWatching.card", in: app).waitForExistence(timeout: uiTimeout))
    openTab("Загрузки", in: app)
    let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Пилот' AND label CONTAINS ' из '")).firstMatch
    let storage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'KinoPub —'")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: uiTimeout), "Нет активной загрузки")
    XCTAssertTrue(storage.waitForExistence(timeout: uiTimeout), "Нет строки хранилища")
    let (rowBefore, storageBefore) = (row.label, storage.label)
    XCTAssertTrue(waitUntil(timeout: 10) { row.label != rowBefore }, "Прогресс загрузки не меняется: \(rowBefore)")
    XCTAssertTrue(waitUntil(timeout: 10) { storage.label != storageBefore }, "Строка хранилища не обновляется: \(storageBefore)")
    XCTAssertTrue(element("downloads.single", in: app).exists || element("downloads.show", in: app).exists,
                  "Пропала библиотека скачанного")
  }

  private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
    let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
    return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
  }

}
