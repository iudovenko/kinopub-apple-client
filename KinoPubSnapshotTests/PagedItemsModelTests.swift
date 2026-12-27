//
//  PagedItemsModelTests.swift
//  KinoPubSnapshotTests
//
//  The paged lists (collections, genres, shelf «Все»): leaving the page before the first answer must not leave it on
//  blank posters for good.
//

import XCTest
import KinoPubBackend
@testable import KinoPub

@MainActor
final class PagedItemsModelTests: XCTestCase {

  /// The first visit is left while loading (its task is cancelled): the next visit asks the server again.
  func testLeftWhileLoadingLoadsAgainOnReturn() async {
    var calls = 0
    let model = PagedItemsModel { _ in
      calls += 1
      if calls == 1 { try await Task.sleep(for: .seconds(30)) }
      return ItemsPage(items: [MediaItem.mock(id: 7)], pagination: nil)
    }
    let firstVisit = Task { await model.start() }
    while calls == 0 { await Task.yield() }
    firstVisit.cancel()
    await firstVisit.value
    XCTAssertEqual(model.phase, .loading, "Ушли до ответа: список ещё не загружен")

    await model.start()
    XCTAssertEqual(calls, 2, "Возврат не запросил список заново")
    XCTAssertEqual(model.phase, .loaded)
    XCTAssertEqual(model.items.map(\.id), [7])
  }

  /// A list that loaded is not asked for again on every visit.
  func testLoadedListIsNotFetchedAgain() async {
    var calls = 0
    let model = PagedItemsModel { _ in
      calls += 1
      return ItemsPage(items: [MediaItem.mock(id: 7)], pagination: nil)
    }
    await model.start()
    await model.start()
    XCTAssertEqual(calls, 1)
  }
}
