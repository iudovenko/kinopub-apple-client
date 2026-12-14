//
//  ToggleBookmarkItemRequest.swift
//  KinoPubBackend
//

import Foundation

/// Adds the item to / removes it from a bookmark folder: `POST /v1/bookmarks/toggle-item` with `item` and `folder`.
/// Parameters go in the query string, like the other POST endpoint (`/oauth2/device`): the builder would otherwise
/// send a JSON body without a content type. Kept as POST so the client never retries it (a retry would toggle back).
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

  public var forceSendAsGetParams: Bool { true }
}
