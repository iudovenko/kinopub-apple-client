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
    let watched = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS[c] %@", "Просмотрено")).firstMatch
    XCTAssertTrue(watched.waitForExistence(timeout: uiTimeout), "Ни одна карточка не сказала «Просмотрено»")
    let episodes = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS[c] %@", "из 10 серий")).firstMatch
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
}
