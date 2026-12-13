//
//  HistoryRequest.swift
//  KinoPubBackend
//

import Foundation

/// Watch history of the current user, newest first.
public struct HistoryRequest: Endpoint {

  private let page: Int?
  private let perPage: Int

  public init(page: Int? = nil, perPage: Int = 40) {
    self.page = page
    self.perPage = perPage
  }

  public var path: String { "/v1/history" }
  public var method: String { "GET" }

  public var parameters: [String: Any]? {
    var params: [String: Any] = ["perpage": "\(perPage)"]
    if let page { params["page"] = "\(page)" }
    return params
  }

  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
