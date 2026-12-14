//
//  Country.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

public struct Country: Codable, Hashable {
  public let id: Int
  public let title: String

  public init(id: Int, title: String) {
    self.id = id
    self.title = title
  }

  private enum CodingKeys: String, CodingKey {
    case id = "id"
    case title = "title"
  }
}

/// `/v1/countries`. The payload shape is unverified: accepts `{"items": [...]}` or a bare array, rows with a
/// numeric-string id are accepted, broken rows are skipped.
public struct CountriesResponse: Decodable {
  public let items: [Country]

  private struct Row: Decodable {
    let country: Country

    private enum CodingKeys: String, CodingKey { case id, title }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      guard let id = Lossy.int(c, .id), let title = Lossy.string(c, .title), !title.isEmpty else {
        throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "id/title"))
      }
      country = Country(id: id, title: title.trimmingCharacters(in: .whitespaces))
    }
  }

  private enum CodingKeys: String, CodingKey { case items }

  public init(from decoder: Decoder) throws {
    if var bare = try? decoder.unkeyedContainer() {
      items = Lossy.elements(Row.self, from: &bare).map(\.country)
      return
    }
    let c = try decoder.container(keyedBy: CodingKeys.self)
    items = Lossy.array(Row.self, in: c, forKey: .items).map(\.country)
  }
}
