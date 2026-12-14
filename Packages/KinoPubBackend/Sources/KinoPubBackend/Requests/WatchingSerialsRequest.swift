//
//  WatchingSerialsRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/watching/serials`: the shows the user has started, each with how many episodes are new / unwatched.
public struct WatchingSerialsRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/watching/serials" }
  public var method: String { "GET" }
  public var parameters: [String: Any]? { nil }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}

/// One entry of `/v1/watching/serials` (verified on the live API).
public struct WatchingSerial: Decodable, Hashable, Sendable {
  public let id: Int
  public let title: String
  public let total: Int
  public let watched: Int
  /// Episodes that are new or not finished.
  public let new: Int
}

public struct WatchingSerialsResponse: Decodable {
  public let items: [WatchingSerial]
}
