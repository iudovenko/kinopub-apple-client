//
//  CollectionViewRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/collections/view?id=`. Pagination by `page` is not confirmed by the docs.
public struct CollectionViewRequest: Endpoint {

  private let id: Int
  private let page: Int?

  public init(id: Int, page: Int? = nil) {
    self.id = id
    self.page = page
  }

  public var path: String { "/v1/collections/view" }
  public var method: String { "GET" }

  public var parameters: [String: Any]? {
    var params: [String: Any] = ["id": "\(id)"]
    if let page, page > 1 { params["page"] = "\(page)" }
    return params
  }

  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
