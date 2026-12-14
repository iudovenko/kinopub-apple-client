//
//  DiscoverGenre.swift
//  KinoPubBackend
//

import Foundation

/// One row of `/v1/genres`. The payload shape is unverified, so id may be a number or a numeric string
/// and every other field is optional.
public struct DiscoverGenre: Decodable, Hashable, Identifiable {
  public let id: Int
  public let title: String
  public let type: String?

  private enum CodingKeys: String, CodingKey { case id, title, type }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let id = Lossy.int(c, .id), let title = Lossy.string(c, .title), !title.isEmpty else {
      throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "id/title"))
    }
    self.id = id
    self.title = title
    type = Lossy.string(c, .type)
  }
}

public struct GenresResponse: Decodable {
  public let items: [DiscoverGenre]

  private enum CodingKeys: String, CodingKey { case items }

  public init(from decoder: Decoder) throws {
    if var bare = try? decoder.unkeyedContainer() {
      items = Lossy.elements(DiscoverGenre.self, from: &bare)
      return
    }
    try Lossy.rejectErrorStatus(in: decoder)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    items = Lossy.array(DiscoverGenre.self, in: c, forKey: .items)
  }
}
