//
//  File.swift
//  
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation

public struct BookmarkItemsRequest: Endpoint {

  private var id: String
  private var page: Int?

  /// The server answers with 20 titles at a time; no page means the first one.
  public init(id: String, page: Int? = nil) {
    self.id = id
    self.page = page
  }

  public var path: String {
    "/v1/bookmarks/\(id)"
  }

  public var method: String {
    "GET"
  }

  public var parameters: [String: Any]? {
    guard let page, page > 1 else { return nil }
    return ["page": "\(page)"]
  }

  public var headers: [String: String]? {
    nil
  }

  public var forceSendAsGetParams: Bool { false }
}
