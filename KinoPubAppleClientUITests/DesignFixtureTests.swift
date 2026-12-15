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
}
