//
//  TVChannelsRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/tv`: live TV channels with a tokenized HLS stream each (verified on the live API).
public struct TVChannelsRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/tv" }
  public var method: String { "GET" }
  public var parameters: [String: Any]? { nil }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
