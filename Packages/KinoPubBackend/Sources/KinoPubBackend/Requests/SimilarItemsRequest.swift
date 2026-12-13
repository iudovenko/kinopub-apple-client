//
//  SimilarItemsRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/items/similar?id=`. Response format is unverified, decode with `ItemsPage`.
public struct SimilarItemsRequest: Endpoint {

  private let id: Int

  public init(id: Int) { self.id = id }

  public var path: String { "/v1/items/similar" }
  public var method: String { "GET" }
  public var parameters: [String: Any]? { ["id": "\(id)"] }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
