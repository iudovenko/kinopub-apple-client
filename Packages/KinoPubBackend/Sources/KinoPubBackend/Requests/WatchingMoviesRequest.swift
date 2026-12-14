//
//  WatchingMoviesRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/watching/movies`: the movies the user has started and not finished. The answer carries no time or
/// duration, only the item itself (verified on the live API).
public struct WatchingMoviesRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/watching/movies" }
  public var method: String { "GET" }
  public var parameters: [String: Any]? { nil }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}

public struct WatchingMovie: Decodable, Hashable, Sendable {
  public let id: Int
  public let title: String
  public let type: String?
  public let subtype: String?
  public let posters: Posters?
}

extension Posters: @unchecked Sendable {}

public struct WatchingMoviesResponse: Decodable {
  public let items: [WatchingMovie]
}
