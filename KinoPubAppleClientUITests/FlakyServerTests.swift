//
//  FlakyServerTests.swift
//  KinoPubAppleClientUITests
//
//  A sick server (every content GET answers 500 with a JSON body, see `-simulateHTTPStatus`) must give an error
//  with Retry, never an empty "nothing found". Read-only: nothing is written to the account.
//

import XCTest

@MainActor
final class FlakyServerTests: KinoPubUITestCase {

  private func scrollMainUntil(_ element: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 8) -> Bool {
    var swipes = 0
    while !element.exists && swipes < maxSwipes {
      app.swipeUp()
      swipes += 1
    }
    return element.exists
  }

  private var sick: [String] { ["-simulateHTTPStatus", "500", "-clearSnapshots", "YES", "-searchSort", "relevance"] }

  func testDiscoverShelvesOfferRetryInsteadOfVanishing() throws {
    let app = launchApp(sick)
    try skipIfSignedOut(app)
    openTab("Обзор", in: app)
    let retry = element("discover.collections.error.retry", in: app)
    XCTAssertTrue(retry.waitForExistence(timeout: networkTimeout) || scrollMainUntil(retry, in: app), "Подборки: после сбоя нет кнопки «Повторить»")
  }

  func testTypeTileOnASickServerShowsErrorNotNothingFound() throws {
    let app = launchApp(sick)
    try skipIfSignedOut(app)
    openTab("Обзор", in: app)
    let tile = element("discover.type.serial", in: app)
    XCTAssertTrue(tile.waitForExistence(timeout: uiTimeout) || scrollMainUntil(tile, in: app), "Нет плитки «Сериалы»")
    tile.tap()
    let error = element("search.error", in: app)
    XCTAssertTrue(error.waitForExistence(timeout: networkTimeout), "Каталог при сбое сервера не показал ошибку")
    XCTAssertFalse(app.staticTexts["Ничего не найдено"].exists, "Сбой показан как «Ничего не найдено»")
    XCTAssertTrue(element("search.error.retry", in: app).exists)
  }

  func testProfileShowsInlineErrorWithoutEndlessSkeleton() throws {
    let app = launchApp(sick)
    try skipIfSignedOut(app)
    openTab("Профиль", in: app)
    XCTAssertTrue(element("profile.loadFailed", in: app).waitForExistence(timeout: networkTimeout), "Профиль: нет строки ошибки")
    XCTAssertTrue(element("profile.loadFailed.retry", in: app).exists)
  }

  /// A Home shelf that failed offers Retry, and never «session expired» next to it while the session is fine.
  /// (A shelf with a saved snapshot shows the snapshot instead: then there is nothing to retry.)
  func testHomeShowsServerErrorWithoutSessionExpiredBanner() throws {
    let app = launchApp(sick)
    try skipIfSignedOut(app)
    openTab("Главная", in: app)
    let shelf = element("main.shelf.hot", in: app)
    let error = element("main.shelf.hot.error", in: app)
    XCTAssertTrue(waitUntil(timeout: networkTimeout) { error.exists || shelf.exists } || scrollMainUntil(error, in: app),
                  "Главная: «Сейчас смотрят» ни показалась, ни сказала об ошибке")
    if error.exists {
      XCTAssertTrue(element("main.shelf.hot.error.retry", in: app).exists, "Нет «Повторить»")
    }
    XCTAssertFalse(app.staticTexts["Сессия истекла. Войдите снова."].exists, "Рядом с ошибкой сервера висит «Сессия истекла»")
  }
}
