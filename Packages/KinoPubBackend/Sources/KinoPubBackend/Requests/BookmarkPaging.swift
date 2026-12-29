//
//  BookmarkPaging.swift
//  KinoPubBackend
//

import Foundation

/// When to ask for the next page of a bookmark folder.
public enum BookmarkPaging {
  /// A guard against a server that keeps saying there is more: 25 pages are 500 titles.
  public static let maxPages = 25

  /// `true` while the server says there are more pages and the last one brought something new.
  public static func hasMore(_ pagination: Pagination?, page: Int, receivedNew: Bool) -> Bool {
    guard receivedNew, let pagination, page < maxPages else { return false }
    return pagination.current < pagination.total
  }
}
