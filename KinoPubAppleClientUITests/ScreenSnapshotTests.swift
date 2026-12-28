//
//  ScreenSnapshotTests.swift
//  KinoPubAppleClientUITests
//
//  Whole screens on offline fixtures compared with SnapshotReferences (docs/specs/snapshot-testing.md, layer B):
//  iPad, iPhone, Duo. Read-only. Record: TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
//

import XCTest

@MainActor
final class ScreenSnapshotTests: KinoPubUITestCase {

  private var seeded: [String] {
    ["-seedFixtures", "YES", "-simulateHTTPStatus", "500", "-mainRecoKind", "all", "-fixtureImages", "YES", "-fixtureFixedDates", "YES"]
  }

  override func setUp() async throws {
    try await super.setUp()
    if UIDevice.current.userInterfaceIdiom == .phone { XCUIDevice.shared.orientation = .portrait }
  }

  /// A slow drag that stops without momentum, so the scroll offset is the same on every run.
  private func scrollDown(_ app: XCUIApplication) {
    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
    start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
  }

  /// Slow drags with a hold (no momentum) until `anchor`'s top is within half a point of `fraction` of the window height.
  private func align(_ anchor: XCUIElement, atFraction fraction: CGFloat, in app: XCUIApplication) {
    XCTAssertTrue(anchor.waitForExistence(timeout: 5), "Нет якоря для прокрутки")
    let target = app.windows.firstMatch.frame.height * fraction
    let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    /// Drags by `dy` and returns how far the content really moved.
    func drag(_ dy: CGFloat) -> CGFloat {
      let before = anchor.frame.minY
      from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: .slow,
                 thenHoldForDuration: 0.5)
      return anchor.frame.minY - before
    }
    // A drag in the same direction as the one before moves exactly `slop` (10 pt) less than asked; a drag that
    // turns back moves a few points more, and not the same each time. So the last steps always go the same way
    // (content up): first get the anchor well below the target, then come up to it.
    var slop: CGFloat = 10
    var lastWentUp = false
    for _ in 0..<10 {
      let delta = anchor.frame.minY - target
      // Under a pixel even at 2x: 0.5 pt left a one-pixel shift of the whole screen now and then.
      if abs(delta) < 0.25 { return }
      if lastWentUp, delta >= 15 {
        let request = -(delta + slop)
        let moved = drag(request)
        if abs(moved) > 1 { slop = max(0, abs(request) - abs(moved)) }
      } else if delta >= 60 {
        _ = drag(-(delta - 40))
        lastWentUp = true
      } else {
        _ = drag(120 - delta)
        lastWentUp = false
      }
    }
    XCTFail("Прокрутка не выровнялась: якорь на \(anchor.frame.minY), нужно \(target)")
  }


  private func waitFor(_ text: String, in app: XCUIApplication, _ what: String) {
    XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 15), what)
  }

  func testHome() {
    let app = launchApp(seeded)
    waitFor("Продолжить", in: app, "Главная не открылась")
    assertScreen(app, named: "home")
  }

  /// The cold start: nothing saved, the server silent. Section skeletons in the real layout.
  func testHomeLoading() {
    let app = launchApp(["-fixtureHomeLoading", "YES", "-fixtureFixedDates", "YES"])
    XCTAssertTrue(element("main.continue.loading", in: app).waitForExistence(timeout: 15), "Нет скелета «Продолжить»")
    assertScreen(app, named: "home-loading")
  }

  func testHomeScrolled() {
    let app = launchApp(seeded)
    waitFor("Продолжить", in: app, "Главная не открылась")
    scrollDown(app)
    // A drag scrolls a few points more or less each time: correct until «Новые серии» sits at a fixed height.
    align(app.staticTexts["Новые серии"].firstMatch, atFraction: 0.45, in: app)
    assertScreen(app, named: "home-scrolled")
  }

  func testDiscover() {
    let app = launchApp(seeded + ["-fixtureCatalog", "YES"])
    waitFor("Продолжить", in: app, "Главная не открылась")
    openTab("Обзор", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["discover.filters"].firstMatch.waitForExistence(timeout: 10),
                  "Обзор не открылся")
    assertScreen(app, named: "discover")
  }

  func testLibrary() {
    let app = launchApp(seeded)
    waitFor("Продолжить", in: app, "Главная не открылась")
    openTab("Закладки", in: app)
    waitFor("Смотрю", in: app, "Закладки не открылись")
    assertScreen(app, named: "library")
  }

  func testProfile() {
    // The fixture device: «Устройство» shows values, not a silent server.
    let app = launchApp(seeded + ["-deviceFixture", "YES"])
    waitFor("Продолжить", in: app, "Главная не открылась")
    openTab("Профиль", in: app)
    waitFor("kinofan", in: app, "Профиль не открылся")
    assertScreen(app, named: "profile")
  }

  func testSeries() {
    let app = launchApp(seeded + ["-openURL", "kinopub://item/990001"])
    waitFor("Пацаны", in: app, "Страница сериала не открылась")
    assertScreen(app, named: "series")
  }

  /// The series with TVmaze's dates (fixture): the release line and «Даты: TVmaze» under the facts.
  func testSeriesSchedule() {
    let app = launchApp(seeded + ["-openURL", "kinopub://item/990001", "-tvmazeSchedule", "YES"])
    waitFor("Пацаны", in: app, "Страница сериала не открылась")
    XCTAssertTrue(element("title.release", in: app).waitForExistence(timeout: 8), "Нет строки выхода серий")
    assertScreen(app, named: "series-schedule")
  }

  func testMovie() {
    let app = launchApp(seeded + ["-openURL", "kinopub://item/990002"])
    waitFor("Одиссея", in: app, "Страница фильма не открылась")
    assertScreen(app, named: "movie")
  }

  func testSearch() {
    let app = launchApp(seeded + ["-searchQuery", "пац"])
    waitFor("Продолжить", in: app, "Главная не открылась")
    openTab("Поиск", in: app)
    XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "search.result").firstMatch
      .waitForExistence(timeout: 10), "Нет результатов поиска")
    assertScreen(app, named: "search")
  }

  func testSignIn() {
    let app = launchApp(seeded + ["-fixtureActivation", "YES"])
    let code = app.descendants(matching: .any).matching(identifier: "auth.code").firstMatch
    XCTAssertTrue(code.waitForExistence(timeout: 10), "Нет экрана входа")
    let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '8 K 3 Q X T'"), object: code)
    XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 6), .completed, "Код: \(code.label)")
    assertScreen(app, named: "sign-in")
  }
}
