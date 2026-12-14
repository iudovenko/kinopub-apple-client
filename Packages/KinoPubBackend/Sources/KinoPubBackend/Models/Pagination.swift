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
