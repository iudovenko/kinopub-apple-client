//
//  Pagination.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

public struct Pagination: Codable {
  public let total: Int
  public let current: Int
  public let perpage: Int
  /// Total number of items across pages (`total_items`). Unverified field, so optional.
  public var totalItems: Int?

  private enum CodingKeys: String, CodingKey {
    case total, current, perpage
    case totalItems = "total_items"
  }

  public init(total: Int, current: Int, perpage: Int, totalItems: Int? = nil) {
    self.total = total
    self.current = current
    self.perpage = perpage
    self.totalItems = totalItems
  }
}

extension Pagination {
  /// Another page exists after the current one (pages are 1-based, `total` is the last page).
  public var hasNextPage: Bool { current < total }
}

extension Array {
  /// `self` followed by the elements of `page` whose key is not present yet (also de-duplicated within `page`).
  /// Pages of a live feed shift while being read, so the next page can repeat items already shown.
  public func appendingUnique<Key: Hashable>(_ page: [Element], by key: (Element) -> Key) -> [Element] {
    var seen = Set(map(key))
    return self + page.filter { seen.insert(key($0)).inserted }
  }
}
