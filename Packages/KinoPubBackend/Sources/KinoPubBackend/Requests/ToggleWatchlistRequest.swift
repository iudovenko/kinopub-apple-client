//
//  ToggleWatchlistRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/watching/togglewatchlist?id=`: subscribes to / unsubscribes from a show ("Буду смотреть").
public struct ToggleWatchlistRequest: Endpoint {
  private let id: Int
  public init(id: Int) { self.id = id }
  public var path: String { "/v1/watching/togglewatchlist" }
  public var method: String { "GET" }
  public var parameters: [String: Any]? { ["id": "\(id)"] }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { true }
}

public struct ToggleWatchlistResponse: Decodable {
  /// The new state: `true` when the show is now in the watchlist.
  public let watching: Bool?

  private enum CodingKeys: String, CodingKey { case watching }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    if let flag = try? c.decodeIfPresent(Bool.self, forKey: .watching) { watching = flag }
    else if let number = Lossy.int(c, .watching) { watching = number != 0 }
    else { watching = nil }
  }
}
