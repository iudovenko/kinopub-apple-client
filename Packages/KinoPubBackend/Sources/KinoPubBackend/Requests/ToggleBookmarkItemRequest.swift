//
//  ToggleBookmarkItemRequest.swift
//  KinoPubBackend
//

import Foundation

/// Adds the item to / removes it from a bookmark folder: `POST /v1/bookmarks/toggle-item` with `item` and `folder`.
/// Parameters go in the body: in the query string the server does not see them and answers 404. Kept as POST so the client never retries it (a retry would toggle back).
public struct ToggleBookmarkItemRequest: Endpoint {

  public var itemId: Int
  public var folderId: Int

  public init(itemId: Int, folderId: Int) {
    self.itemId = itemId
    self.folderId = folderId
  }

  public var path: String {
    "/v1/bookmarks/toggle-item"
  }

  public var method: String {
    "POST"
  }

  public var parameters: [String: Any]? {
    ["item": itemId, "folder": folderId]
  }

  public var headers: [String: String]? {
    nil
  }

  public var forceSendAsGetParams: Bool { false }

  public var sendsForm: Bool { true }
}
