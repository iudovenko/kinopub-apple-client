//
//  HistoryEntry.swift
//  KinoPubBackend
//

import Foundation

/// One row of the watch history. Every field is optional on purpose: the history endpoint returns a
/// trimmed-down item and the shape differs between movies and episodes, so decoding must never fail on it.
public struct HistoryEntry: Codable, Hashable {

  public struct Item: Codable, Hashable {
    public let id: Int
    public let title: String?
    public let type: String?
    public let year: Int?
    public let posters: Posters?
  }

  public struct Media: Codable, Hashable {
    public let id: Int?
    public let number: Int?
    /// Season number for episodes.
    public let snumber: Int?
    public let title: String?
    public let duration: Double?
    public let thumbnail: String?
  }

  public let time: Double?
  public let counter: Int?
  public let lastSeen: Int?
  public let item: Item
  public let media: Media?

  private enum CodingKeys: String, CodingKey {
    case time, counter, item, media
    case lastSeen = "last_seen"
  }

  public var isSeries: Bool {
    media?.snumber != nil || ["serial", "docuserial", "tvshow"].contains(item.type ?? "")
  }
}

public struct HistoryResponse: Codable {
  public let history: [HistoryEntry]
  public let pagination: Pagination?
}
