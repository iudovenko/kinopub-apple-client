//
//  KinoPubMacUITests.swift
//  KinoPubMacUITests
//
//  Mac smoke (docs/specs/mac-architecture.md step 2): the app on fixtures shows its sidebar. Read-only on the
//  account. Needs Screen Recording and Accessibility for the test runner (it moves the mouse).
//

import XCTest

@MainActor
final class KinoPubMacUITests: XCTestCase {

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testSidebarShowsSections() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES", "-ApplePersistenceIgnoreState", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"]
    app.launch()
    for title in ["Главная", "Обзор", "Закладки", "Загрузки"] {
      XCTAssertTrue(app.descendants(matching: .any)[title].firstMatch.waitForExistence(timeout: 15),
                    "Нет пункта «\(title)» в сайдбаре")
    }
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = "main"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES", "-ApplePersistenceIgnoreState", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"] + extra
    app.launch()
    return app
  }

  private func shot(_ name: String, _ app: XCUIApplication) {
    Thread.sleep(forTimeInterval: 1.5)
    let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// Each sidebar section opens and shows content; one screenshot each for the review.
  func testSidebarSectionsOpen() {
    let app = launch()
    let home = app.descendants(matching: .any)["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет сайдбара")
    XCTAssertTrue(app.descendants(matching: .any)["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная пустая")
    shot("mac-01-home", app)
    for (index, title) in ["Обзор", "Закладки", "Загрузки"].enumerated() {
      app.descendants(matching: .any)[title].firstMatch.click()
      shot("mac-0\(index + 2)-\(title)", app)
    }
  }

  /// A title page opened by link (the DEBUG -openURL launch argument), series and movie.
  func testTitlePagesOpen() {
    var app = launch(["-openURL", "kinopub://item/990001"])
    XCTAssertTrue(app.descendants(matching: .any)["Пацаны"].firstMatch.waitForExistence(timeout: 15), "Страница сериала не открылась")
    shot("mac-05-series", app)
    app.terminate()
    app = launch(["-openURL", "kinopub://item/990002"])
    XCTAssertTrue(app.descendants(matching: .any)["Одиссея"].firstMatch.waitForExistence(timeout: 15), "Страница фильма не открылась")
    shot("mac-06-movie", app)
  }

  /// «Загрузки» in the sidebar opens Downloads, and «Продолжить» › «Все» lists the titles Home shows (it was empty on
  /// the Mac: «0 фильмов и сериалов»).
  func testDownloadsAndContinueAllOpen() {
    let app = launch()
    XCTAssertTrue(app.descendants(matching: .any)["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Главная пустая")
    let all = app.descendants(matching: .any)["main.continue.all"].firstMatch
    XCTAssertTrue(all.waitForExistence(timeout: 15), "Нет «Все» у «Продолжить»")
    all.click()
    let row = app.descendants(matching: .any)["continue.row"].firstMatch
    if !row.waitForExistence(timeout: 10) { shot("mac-continue-all-empty", app) }
    XCTAssertTrue(row.exists, "«Продолжить › Все» пустой")
    app.descendants(matching: .any)["sidebar.downloads"].firstMatch.click()
    // The sidebar row's selection is not exposed to the test: the Downloads list itself must show.
    let downloaded = app.descendants(matching: .any).matching(identifier: "downloads.show").firstMatch
    if !downloaded.waitForExistence(timeout: 10) { shot("mac-downloads-not-opened", app) }
    XCTAssertTrue(downloaded.exists, "«Загрузки» не открылись по клику")
    shot("mac-downloads", app)
  }

  /// The player window: our buttons hide while the video plays and come back when the pointer moves over the video
  /// (they hid after the first seconds and never came back). Runs with TEST_RUNNER_FIXTURE_VIDEO (a local file URL).
  func testPlayerControlsComeBackOnHover() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else { throw XCTSkip("FIXTURE_VIDEO not set") }
    let app = launch(["-fixtureVideoURL", video])
    let card = app.descendants(matching: .any)["continueWatching.card"].firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 15), "Нет карточки «Продолжить»")
    card.click()
    let episode = app.descendants(matching: .any)["episode.card"].firstMatch
    if episode.waitForExistence(timeout: 8) { episode.click() }
    let next = app.descendants(matching: .any)["player.next"].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: 15), "Плеер не открылся с нашими кнопками")
    shot("mac-player-start", app)
    // Pointer still: the buttons go away with AVKit's bar.
    let gone = NSPredicate(format: "exists == false")
    expectation(for: gone, evaluatedWith: next)
    waitForExpectations(timeout: 12)
    // The player's own window, not the main window behind it.
    let player = playerWindow(app)
    add(XCTAttachment(string: app.windows.allElementsBoundByIndex.map { "\($0.identifier) \($0.title) \($0.frame)" }.joined(separator: "\n")))
    let target = player.exists ? player : app.windows.firstMatch
    for dx in stride(from: 0.4, through: 0.6, by: 0.05) {
      target.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).hover()
    }
    if !next.waitForExistence(timeout: 3) { shot("mac-player-hover-missing", app) }
    XCTAssertTrue(next.exists, "Кнопки не вернулись при наведении мыши")
    shot("mac-player-hover", app)
    app.typeKey(.escape, modifierFlags: [])
  }

  /// Opens a series episode in its player window (the fixture title 990001 at its episodes).
  private func openEpisodePlayer(_ app: XCUIApplication) -> XCUIElement {
    let episode = app.descendants(matching: .any)["episode.card"].firstMatch
    XCTAssertTrue(episode.waitForExistence(timeout: 15), "Нет карточки серии")
    episode.click()
    let player = playerWindow(app)
    XCTAssertTrue(player.waitForExistence(timeout: 15), "Окно плеера не открылось")
    return player
  }

  /// SwiftUI names a window after its scene's id (`WindowGroup(id: "player")`).
  private func playerWindow(_ app: XCUIApplication) -> XCUIElement {
    app.windows.matching(NSPredicate(format: "identifier BEGINSWITH 'player'")).firstMatch
  }

  /// The player window's own red button closes it, the main window stays.
  func testPlayerWindowCloseButtonClosesIt() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else { throw XCTSkip("FIXTURE_VIDEO not set") }
    let app = launch(["-fixtureVideoURL", video, "-openURL", "kinopub://item/990001"])
    let player = openEpisodePlayer(app)
    player.buttons[XCUIIdentifierCloseWindow].firstMatch.click()
    XCTAssertTrue(player.waitForNonExistence(timeout: 8), "Красная кнопка не закрыла окно плеера")
    XCTAssertTrue(app.descendants(matching: .any)["episode.card"].firstMatch.waitForExistence(timeout: 5),
                  "Главное окно с тайтлом пропало")
    shot("mac-player-closed", app)
  }

  /// «Страница сериала» in the player's episodes panel closes the player window and shows the series in the main
  /// window (the player window's own navigation hands the push over).
  func testPlayerWindowShowPageOpensInMainWindow() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else { throw XCTSkip("FIXTURE_VIDEO not set") }
    // The player window closes only when it sees the push on its own navigation (PlayerView just pushes there), so
    // the window going away is the hand-over; the main window then shows the series at its episodes.
    let app = launch(["-fixtureVideoURL", video, "-openURL", "kinopub://item/990001"])
    let player = openEpisodePlayer(app)
    let episodes = app.descendants(matching: .any)["player.episodes.open"].firstMatch
    if !episodes.waitForExistence(timeout: 3) {
      (player.exists ? player : app.windows.firstMatch).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).hover()
    }
    XCTAssertTrue(episodes.waitForExistence(timeout: 8), "Нет кнопки «Серии» в плеере")
    episodes.click()
    let showPage = app.descendants(matching: .any)["player.episodes.showPage"].firstMatch
    XCTAssertTrue(showPage.waitForExistence(timeout: 8), "Нет «Страница сериала» в панели серий")
    shot("mac-player-episodes", app)
    showPage.click()
    XCTAssertTrue(player.waitForNonExistence(timeout: 8), "Окно плеера не закрылось")
    let cards = app.descendants(matching: .any)["episode.card"].firstMatch
    XCTAssertTrue(cards.waitForExistence(timeout: 8), "Главное окно не показало сериал с сериями")
    shot("mac-show-page", app)
    // The main window got a new page on top of the one opened by the link: one step back still shows the series,
    // the second goes Home (which also proves that going back works here).
    goBack(app)
    XCTAssertTrue(cards.waitForExistence(timeout: 5), "Сериал не открылся в главном окне поверх страницы тайтла")
    goBack(app)
    XCTAssertTrue(cards.waitForNonExistence(timeout: 5), "«Назад» не работает в главном окне")
  }

  private func goBack(_ app: XCUIApplication) {
    // The toolbar's back chevron (the system one is named after its symbol on the Mac).
    let back = app.buttons["chevron.backward"].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 3), "Нет «Назад» в главном окне")
    back.click()
    Thread.sleep(forTimeInterval: 1)
  }

  /// Re-watching on the Mac: the half-watched episode's card plays from 0:00 in the player window and offers
  /// «Продолжить с 28:20»; clicking it takes the offer away. Runs with TEST_RUNNER_FIXTURE_VIDEO.
  func testEpisodeCardOffersToContinueInThePlayerWindow() throws {
    guard let video = ProcessInfo.processInfo.environment["FIXTURE_VIDEO"] else { throw XCTSkip("FIXTURE_VIDEO not set") }
    let app = launch(["-fixtureVideoURL", video, "-openURL", "kinopub://item/990001"])
    let inProgress = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == 'episode.card' AND value CONTAINS[c] 'осталось'")).firstMatch
    XCTAssertTrue(inProgress.waitForExistence(timeout: 15), "Нет начатой серии")
    inProgress.click()
    let offer = app.descendants(matching: .any)["player.resumeOffer"].firstMatch
    XCTAssertTrue(offer.waitForExistence(timeout: 10), "Нет «Продолжить с …»")
    shot("mac-resume-offer", app)
    XCTAssertTrue(offer.label.contains("28:20"), "Не то время: \(offer.label)")
    offer.click()
    XCTAssertTrue(offer.waitForNonExistence(timeout: 5), "«Продолжить с …» не ушла после нажатия")
    app.typeKey(.escape, modifierFlags: [])
  }
}
