//
//  KinoPubUITestCase.swift
//  KinoPubAppleClientUITests
//
//  Shared launch + gesture helpers. `launchApp` always passes `-readOnlyAccount YES`,
//  so no test can mark items watched or toggle bookmarks on the real account.
//

import XCTest

@MainActor
class KinoPubUITestCase: XCTestCase {

  /// How long to wait for content that comes from the (sometimes flaky) kino.pub backend.
  let networkTimeout: TimeInterval = 30
  let uiTimeout: TimeInterval = 10

  override func setUp() async throws {
    continueAfterFailure = false
    // iPad: landscape. iPhone: upright — its screens are portrait only (the player alone turns), and with the device
    // on its side XCUITest's coordinates miss the upright window (taps and drags land elsewhere).
    XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .phone ? .portrait : .landscapeLeft
  }

  // MARK: - Helpers

  /// Tests that need an account skip on a simulator that is not signed in (the sign-in sheet is up): that is a
  /// missing precondition, not a failure of the screen under test.
  func skipIfSignedOut(_ app: XCUIApplication) throws {
    if app.descendants(matching: .any).matching(identifier: "auth.screen").firstMatch.waitForExistence(timeout: 4) {
      throw XCTSkip("Симулятор не вошёл в аккаунт: открыт экран входа")
    }
  }

  func launchApp(_ extraArguments: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-searchLayout", "list", "-readOnlyAccount", "YES"] + extraArguments
    app.launch()
    return app
  }

  /// Sidebar cell on a landscape iPad, tab bar button otherwise. The system remembers whether the sidebar was left
  /// collapsed (tabs then sit in the top capsule and «Загрузки» / «Закладки» only appear under the sidebar toggle),
  /// so a tab that is not visible is looked for after opening the sidebar.
  /// «Закладки» and «Загрузки» are the two halves of the «Библиотека» tab: opens it and picks the half.
  func openTab(_ title: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let segment = ["Закладки": "library.bookmarks", "Загрузки": "library.downloads"][title]
    openTabItem(segment == nil ? title : "Библиотека", in: app, file: file, line: line)
    if let segment {
      let button = app.buttons[segment].firstMatch
      if button.waitForExistence(timeout: 10) { button.tap() } else { XCTFail("Нет переключателя \(title)", file: file, line: line) }
    }
  }

  private func openTabItem(_ title: String, in app: XCUIApplication, file: StaticString, line: UInt) {
    func tryOpen(timeout: TimeInterval) -> Bool {
      let cell = app.cells[title].firstMatch
      if cell.waitForExistence(timeout: timeout) { cell.tap(); return true }
      let button = app.buttons[title].firstMatch
      if button.waitForExistence(timeout: 1) { button.tap(); return true }
      return false
    }
    if tryOpen(timeout: 3) { return }
    let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'панел' OR label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch
    if toggle.waitForExistence(timeout: 3) {
      toggle.tap()
      for query in [app.cells, app.buttons, app.staticTexts] {
        let match = query.matching(NSPredicate(format: "label == %@ OR identifier == %@", title, title)).firstMatch
        if match.waitForExistence(timeout: 3) {
          match.tap()
          // Close the sidebar again so the content is visible.
          if toggle.exists { toggle.tap() }
          return
        }
      }
    }
    XCTFail("Нет вкладки «\(title)»", file: file, line: line)
  }

  /// Swipes the screen up until `element` exists.
  func scrollUntil(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) -> Bool {
    var swipes = 0
    while !element.exists && swipes < maxSwipes {
      app.swipeUp()
      swipes += 1
    }
    return element.exists
  }

  func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[identifier].firstMatch
  }

  func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if condition() { return true }
      RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }
    return condition()
  }

  /// "Прошло 03:17" / "Осталось: −18:15" -> seconds.
  func seconds(in label: String) -> Int? {
    let groups = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    guard !groups.isEmpty else { return nil }
    return groups.reduce(0) { $0 * 60 + $1 }
  }

  /// Dismisses an open menu without choosing: the system dismiss region if exposed, otherwise a tap on the
  /// navigation bar's empty middle (the open menu's dimming view takes that tap, nothing underneath gets it).
  func tapNeutralArea(in app: XCUIApplication) {
    let region = app.otherElements["PopoverDismissRegion"].firstMatch
    if region.exists {
      region.tap()
    } else {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.07)).tap()
    }
  }

  /// Opens Discover's movie catalog and returns its first fully loaded, on-screen poster.
  func firstCatalogPoster(in app: XCUIApplication) throws -> XCUIElement {
    openTab("Обзор", in: app)
    let movies = element("discover.type.movie", in: app)
    guard movies.waitForExistence(timeout: uiTimeout) else { throw XCTSkip("Нет вкладки «Фильмы» в «Обзоре»") }
    movies.tap()
    let posters = app.buttons.matching(identifier: "search.result")
    // Skeleton posters show while the page loads and have no context menu: the summary appears once it is loaded.
    guard element("search.summary", in: app).waitForExistence(timeout: networkTimeout),
          posters.firstMatch.waitForExistence(timeout: uiTimeout) else {
      throw XCTSkip("Каталог фильмов не загрузился за \(Int(networkTimeout)) с (бэкенд 502/504?)")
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
  func sheetRows(under sheetBar: XCUIElement, in app: XCUIApplication) -> [XCUIElement] {
    let bar = sheetBar.frame
    guard let list = app.collectionViews.allElementsBoundByIndex.first(where: {
      $0.frame.minX >= bar.minX - 1 && $0.frame.maxX <= bar.maxX + 1
    }) else { return [] }
    return list.cells.buttons.matching(NSPredicate(format: "label != ''")).allElementsBoundByIndex
  }

  // MARK: Player helpers

  /// Opens the downloaded "Парки и зоны отдыха" episode from Downloads and returns the player.
  func openDownloadedParksEpisode(in app: XCUIApplication) throws -> XCUIElement {
    try skipIfSignedOut(app)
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
  func revealControls(player: XCUIElement, in app: XCUIApplication) {
    let slider = app.sliders["Current position"].firstMatch
    guard !(slider.exists && slider.isHittable) else { return }
    // Off-center: the middle of the video is the play / pause button.
    player.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)).tap()
  }

  /// Elapsed seconds and duration read from the native controls.
  func readPlayerTimes(player: XCUIElement, in app: XCUIApplication) -> (elapsed: Double, duration: Double)? {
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
  func scrub(player: XCUIElement, in app: XCUIApplication, from: Double, to: Double) {
    let slider = app.sliders["Current position"].firstMatch
    _ = waitUntil(timeout: uiTimeout) {
      revealControls(player: player, in: app)
      return slider.isHittable
    }
    let start = slider.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
    let end = slider.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
    start.press(forDuration: 0.3, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
  }
}
