//
//  ItemBookmarkFoldersRequest.swift
//  KinoPubBackend
//

import Foundation

/// Folders that contain the given item: `GET /v1/bookmarks/get-item-folders?item=<id>`.
public struct ItemBookmarkFoldersRequest: Endpoint {

  public var itemId: Int

  public init(itemId: Int) {
    self.itemId = itemId
  }

  public var path: String {
    "/v1/bookmarks/get-item-folders"
  }

  public var method: String {
    "GET"
  }

  public var parameters: [String: Any]? {
    ["item": itemId]
  }

  public var headers: [String: String]? {
    nil
  }

  public var forceSendAsGetParams: Bool { false }
}
