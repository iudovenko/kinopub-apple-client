//
//  MediaCollection.swift
//  KinoPubBackend
//

import Foundation

/// A curated collection ("подборка") from `/v1/collections`. Everything but `id` is optional.
public struct MediaCollection: Codable, Hashable, Identifiable {

  public struct CollectionPosters: Codable, Hashable {
    public let small: String?
    public let medium: String?
    public let big: String?
  }

  public let id: Int
  public let title: String
  public let watchers: Int?
  public let views: Int?
  public let created: Int?
  public let updated: Int?
  public let posters: CollectionPosters?

  public var posterURL: String? { posters?.medium ?? posters?.big ?? posters?.small }

  private enum CodingKeys: String, CodingKey { case id, title, watchers, views, created, updated, posters }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let id = Lossy.int(c, .id) else {
      throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "id"))
    }
    self.id = id
    title = Lossy.string(c, .title) ?? ""
    watchers = Lossy.int(c, .watchers)
    views = Lossy.int(c, .views)
    created = Lossy.int(c, .created)
    updated = Lossy.int(c, .updated)
    posters = try? c.decodeIfPresent(CollectionPosters.self, forKey: .posters)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(title, forKey: .title)
    try c.encodeIfPresent(watchers, forKey: .watchers)
    try c.encodeIfPresent(views, forKey: .views)
    try c.encodeIfPresent(created, forKey: .created)
    try c.encodeIfPresent(updated, forKey: .updated)
    try c.encodeIfPresent(posters, forKey: .posters)
  }

  public init(id: Int, title: String) {
    self.id = id
    self.title = title
    watchers = nil; views = nil; created = nil; updated = nil; posters = nil
  }
}

/// `/v1/collections`
public struct CollectionsPage: Decodable {
  public let items: [MediaCollection]
  public let pagination: Pagination?

  private enum CodingKeys: String, CodingKey { case items, pagination }

  public init(from decoder: Decoder) throws {
    try Lossy.rejectErrorStatus(in: decoder)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    items = Lossy.array(MediaCollection.self, in: c, forKey: .items)
    pagination = try? c.decodeIfPresent(Pagination.self, forKey: .pagination)
  }
}

/// `/v1/collections/view`: the collection itself plus its items.
public struct CollectionView: Decodable {
  public let collection: MediaCollection?
  public let items: [MediaItem]
  public let pagination: Pagination?

  private enum CodingKeys: String, CodingKey { case collection, items, pagination }

  public init(from decoder: Decoder) throws {
    try Lossy.rejectErrorStatus(in: decoder)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    collection = try? c.decodeIfPresent(MediaCollection.self, forKey: .collection)
    items = Lossy.array(MediaItem.self, in: c, forKey: .items)
    pagination = try? c.decodeIfPresent(Pagination.self, forKey: .pagination)
  }
}
