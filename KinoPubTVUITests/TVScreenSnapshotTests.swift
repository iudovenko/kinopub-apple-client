//
//  TVScreenSnapshotTests.swift
//  KinoPubTVUITests
//
//  Whole Apple TV screens on offline fixtures compared with SnapshotReferences (docs/specs/snapshot-testing.md,
//  layer B), with the focus where the remote leaves it. Read-only. Record: TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
//

import XCTest

@MainActor
final class TVScreenSnapshotTests: XCTestCase {

  private let remote = XCUIRemote.shared

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-mainRecoKind", "all", "-fixtureImages", "YES",
                           "-fixtureFixedDates", "YES"] + extra
    app.launch()
    return app
  }

  private func waitForFocus(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasFocus == true"), object: element)
    return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
  }

  /// Up to the tab bar, then sideways to the tab, then down into the screen once.
  private func openTab(_ title: String, in app: XCUIApplication) {
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(home.waitForExistence(timeout: 15), "Нет вкладок")
    for _ in 0..<6 where !home.hasFocus { remote.press(.up); usleep(400_000) }
    XCTAssertTrue(waitForFocus(home), "Вкладки не в фокусе")
    let tab = app.buttons[title].firstMatch
    for _ in 0..<6 where !tab.hasFocus {
      remote.press(tab.frame.midX > home.frame.midX ? .right : .left)
      usleep(500_000)
    }
    XCTAssertTrue(waitForFocus(tab), "«\(title)» не в фокусе")
    sleep(1)
    remote.press(.down)
    sleep(1)
  }

  func testHome() {
    let app = launch()
    let play = app.buttons["main.hero.continue"].firstMatch
    XCTAssertTrue(play.waitForExistence(timeout: 15), "Нет героя на Главной")
    XCTAssertTrue(waitForFocus(play), "Фокус не в герое")
    assertScreen(app, named: "home")
  }

  /// The cold start with a silent server: the hero's and the shelves' skeletons. Nothing in them takes the focus:
  /// it stays on «Главная», and Down finds nothing to land on.
  func testHomeLoading() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-fixtureHomeLoading", "YES", "-fixtureFixedDates", "YES"]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["main.hero.loading"].firstMatch.waitForExistence(timeout: 15),
                  "Нет скелета героя")
    let home = app.buttons["Главная"].firstMatch
    XCTAssertTrue(waitForFocus(home), "Фокус не на «Главной»")
    remote.press(.down)
    sleep(1)
    XCTAssertTrue(home.hasFocus, "Фокус ушёл в скелет")
    assertScreen(app, named: "home-loading")
  }

  func testDiscover() {
    let app = launch(["-fixtureCatalog", "YES"])
    openTab("Обзор", in: app)
    XCTAssertTrue(app.buttons["discover.filters"].firstMatch.waitForExistence(timeout: 8), "Обзор не открылся")
    assertScreen(app, named: "discover")
  }

  func testLibrary() {
    let app = launch()
    openTab("Библиотека", in: app)
    XCTAssertTrue(app.staticTexts["Смотрю"].firstMatch.waitForExistence(timeout: 8)
                  || app.buttons["Смотрю"].firstMatch.exists, "Библиотека не открылась")
    assertScreen(app, named: "library")
  }

  /// «Все ›» of «Сейчас смотрят» as a wall (docs/specs/tvos-1.3.md §9): the name in big letters with the count,
  /// the segment, Movies / Series and «Фильтр» at the far end, over the first title's colours.
  func testWall() {
    let app = launch(["-fixtureCatalog", "YES"])
    openHotWall(app)
    let first = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 5), "Ничего не в фокусе на стене")
    sleep(2)
    assertScreen(app, named: "wall")
  }

  /// The watch history as a wall of frames (Profile → «История просмотров»).
  func testHistory() {
    let app = launch()
    openTab("Профиль", in: app)
    let history = app.descendants(matching: .any).matching(identifier: "profile.history").firstMatch
    XCTAssertTrue(history.waitForExistence(timeout: 8), "Нет строки «История просмотров»")
    remote.press(.select)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "history.card").firstMatch
      .waitForExistence(timeout: 8), "История не открылась")
    sleep(2)
    assertScreen(app, named: "history")
  }

  /// From the hero down to «Сейчас смотрят», right along its cards to those under «Все ›», up to it and in.
  private func openHotWall(_ app: XCUIApplication) {
    let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    XCTAssertTrue(waitForFocus(app.buttons["main.hero.continue"].firstMatch, timeout: 15), "Фокус не в герое")
    let all = app.buttons["main.shelf.hot.all"].firstMatch
    for _ in 0..<10 where !(all.exists && focused.frame.minY > all.frame.maxY) { remote.press(.down); usleep(500_000) }
    XCTAssertTrue(all.exists, "Нет «Все ›» у «Сейчас смотрят»")
    for _ in 0..<20 where focused.frame.maxX < all.frame.minX { remote.press(.right); usleep(400_000) }
    for _ in 0..<2 where !all.hasFocus { remote.press(.up); usleep(500_000) }
    XCTAssertTrue(waitForFocus(all), "«Все ›» не в фокусе")
    remote.press(.select)
    XCTAssertTrue(app.staticTexts["wall.title"].firstMatch.waitForExistence(timeout: 8), "Стена не открылась")
  }

  func testProfile() {
    let app = launch(["-deviceFixture", "YES"])
    openTab("Профиль", in: app)
    XCTAssertTrue(app.staticTexts["kinofan"].firstMatch.waitForExistence(timeout: 8), "Профиль не открылся")
    assertScreen(app, named: "profile")
  }

  func testSeries() {
    let app = launch(["-openURL", "kinopub://item/990001"])
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(primary.waitForExistence(timeout: 15), "Страница сериала не открылась")
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "Кнопка не в фокусе")
    assertScreen(app, named: "series")
  }

  /// The series with TVmaze's dates (fixture): the release line and «Даты: TVmaze» in the header.
  func testSeriesSchedule() {
    let app = launch(["-openURL", "kinopub://item/990001", "-tvmazeSchedule", "YES"])
    let primary = app.descendants(matching: .any).matching(identifier: "mediaItem.primary").firstMatch
    XCTAssertTrue(primary.waitForExistence(timeout: 15), "Страница сериала не открылась")
    XCTAssertTrue(waitForFocus(primary, timeout: 8), "Кнопка не в фокусе")
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "title.release").firstMatch
      .waitForExistence(timeout: 8), "Нет строки выхода серий")
    assertScreen(app, named: "series-schedule")
  }

  func testMovie() {
    let app = launch(["-openURL", "kinopub://item/990002"])
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "mediaItem.title").firstMatch
      .waitForExistence(timeout: 15), "Страница фильма не открылась")
    sleep(2)
    assertScreen(app, named: "movie")
  }

  func testSearch() {
    let app = launch(["-searchQuery", "пац"])
    openTab("Поиск", in: app)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "search.result").firstMatch
      .waitForExistence(timeout: 8), "Нет результатов поиска")
    assertScreen(app, named: "search")
  }

  func testSignIn() {
    let app = launch(["-fixtureActivation", "YES"])
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "auth.code").firstMatch
      .waitForExistence(timeout: 10), "Нет экрана активации")
    XCTAssertTrue(waitForFocus(app.buttons["auth.newCode"].firstMatch, timeout: 5), "Кнопка не в фокусе")
    assertScreen(app, named: "sign-in")
  }
}
