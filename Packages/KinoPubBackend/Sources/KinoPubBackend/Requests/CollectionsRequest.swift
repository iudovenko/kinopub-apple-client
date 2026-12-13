//
//  CollectionsRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/collections`: `title` needs at least 3 characters (the server ignores shorter ones).
public struct CollectionsRequest: Endpoint {

  private let title: String?
  private let sort: String?
  private let page: Int?
  private let perPage: Int?

  /// - Parameter sort: an already encoded value, see `SortParameter`.
  public init(title: String? = nil, sort: String? = nil, page: Int? = nil, perPage: Int? = 20) {
    self.title = title
    self.sort = sort
    self.page = page
    self.perPage = perPage
  }

  public var path: String { "/v1/collections" }
  public var method: String { "GET" }

  public var parameters: [String: Any]? {
    var params = [String: Any]()
    if let title, title.count >= 3 { params["title"] = title }
    if let sort { params["sort"] = sort }
    if let page { params["page"] = "\(page)" }
    if let perPage { params["perpage"] = "\(perPage)" }
    return params
  }

  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
