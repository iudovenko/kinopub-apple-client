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

  /// The home error says «server», and never «session expired» next to it while the session is fine.
  func testHomeShowsServerErrorWithoutSessionExpiredBanner() throws {
    let app = launchApp(sick)
    try skipIfSignedOut(app)
    openTab("Главная", in: app)
    // The error sits under the shelves (they stay usable): on a phone it may be below the first screen.
    let error = element("home.error", in: app)
    XCTAssertTrue(error.waitForExistence(timeout: networkTimeout) || scrollMainUntil(error, in: app),
                  "Главная: нет ошибки при сбое сервера")
    XCTAssertTrue(element("home.error.retry", in: app).exists)
    XCTAssertFalse(app.staticTexts["Сессия истекла. Войдите снова."].exists, "Рядом с ошибкой сервера висит «Сессия истекла»")
  }
}
