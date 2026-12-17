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

  private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU", "-readOnlyAccount", "YES",
                           "-seedFixtures", "YES", "-simulateHTTPStatus", "500"]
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
    // From the content up into the tab bar, then one step right.
    remote.press(.up)
    remote.press(.up)
    XCTAssertTrue(waitForFocus(app.buttons["Главная"].firstMatch), "Фокус не на вкладке «Главная»")
    remote.press(.right)
    XCTAssertTrue(waitForFocus(app.buttons["Обзор"].firstMatch), "Фокус не перешёл на «Обзор»")
    attach(app, "tabs")
  }

  /// Home shows its shelves and the remote moves the focus onto a card.
  func testHomeShelvesTakeFocus() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Нет полки «Продолжить»")
    XCUIRemote.shared.press(.down)
    let element = focused(app)
    XCTAssertTrue(element.waitForExistence(timeout: 5), "Ни один элемент не в фокусе")
    attach(app, "home")
  }

  /// No «···» stop between cards: right from the big «Продолжить» card lands on the next card, and the remote's long
  /// press opens the card's menu.
  func testLongPressOpensCardMenu() {
    let app = launch()
    XCTAssertTrue(app.staticTexts["Продолжить"].firstMatch.waitForExistence(timeout: 15), "Нет полки «Продолжить»")
    let remote = XCUIRemote.shared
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
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
