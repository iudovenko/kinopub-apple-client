//
//  BookmarkItemsRequestTests.swift
//

import XCTest
@testable import KinoPubBackend

final class BookmarkItemsRequestTests: XCTestCase {

  func testFirstPageSendsNoParameter() {
    XCTAssertEqual(BookmarkItemsRequest(id: "7").path, "/v1/bookmarks/7")
    XCTAssertNil(BookmarkItemsRequest(id: "7").parameters)
    XCTAssertNil(BookmarkItemsRequest(id: "7", page: 1).parameters)
  }

  func testNextPagesAreAskedFor() {
    XCTAssertEqual(BookmarkItemsRequest(id: "7", page: 3).parameters?["page"] as? String, "3")
  }
}
