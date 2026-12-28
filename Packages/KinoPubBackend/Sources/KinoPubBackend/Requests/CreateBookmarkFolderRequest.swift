//
//  CreateBookmarkFolderRequest.swift
//  KinoPubBackend
//

import Foundation

/// `POST /v1/bookmarks/create` with `title` (in the body, like `ToggleBookmarkItemRequest`).
public struct CreateBookmarkFolderRequest: Endpoint {
  private let title: String
  public init(title: String) { self.title = title }
  public var path: String { "/v1/bookmarks/create" }
  public var method: String { "POST" }
  public var parameters: [String: Any]? { ["title": title] }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
  public var sendsFormBody: Bool { true }
}

public struct CreateBookmarkFolderResponse: Decodable {
  public let folder: BookmarkFolderRef

  private enum CodingKeys: String, CodingKey { case folder }

  public init(from decoder: Decoder) throws {
    try Lossy.rejectErrorStatus(in: decoder)
    folder = try decoder.container(keyedBy: CodingKeys.self).decode(BookmarkFolderRef.self, forKey: .folder)
  }
}
