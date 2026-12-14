//
//  LossyDecoding.swift
//  KinoPubBackend
//

import Foundation

/// Helpers for endpoints whose payload shape is not documented precisely: rows that fail to decode are skipped
/// instead of failing the whole response.
enum Lossy {

  private struct Discard: Decodable {
    init(from decoder: Decoder) throws {}
  }

  static func array<T: Decodable, K: CodingKey>(_ type: T.Type, in container: KeyedDecodingContainer<K>, forKey key: K) -> [T] {
    guard var list = try? container.nestedUnkeyedContainer(forKey: key) else { return [] }
    return elements(type, from: &list)
  }

  static func elements<T: Decodable>(_ type: T.Type, from list: inout UnkeyedDecodingContainer) -> [T] {
    var result: [T] = []
    while !list.isAtEnd {
      if let element = try? list.decode(T.self) {
        result.append(element)
      } else {
        _ = try? list.decode(Discard.self)
      }
    }
    return result
  }

  static func int<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int? {
    if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return value }
    if let value = try? c.decodeIfPresent(Double.self, forKey: key) { return Int(value) }
    if let text = try? c.decodeIfPresent(String.self, forKey: key) { return Int(text) }
    return nil
  }

  static func string<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> String? {
    if let text = try? c.decodeIfPresent(String.self, forKey: key) { return text }
    if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return String(value) }
    return nil
  }
}

/// Dynamic coding key, to probe several possible field names.
struct AnyKey: CodingKey {
  var stringValue: String
  var intValue: Int? { nil }
  init(_ string: String) { stringValue = string }
  init?(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}

/// A page of regular items. Used by `/v1/items`, `/v1/collections/view`, `/v1/items/similar`.
/// Accepts the list under `items` (or `similar` / `data`) or as a bare array; `pagination` is optional.
public struct ItemsPage: Decodable {
  public let items: [MediaItem]
  public let pagination: Pagination?

  public init(items: [MediaItem], pagination: Pagination?) {
    self.items = items
    self.pagination = pagination
  }

  public init(from decoder: Decoder) throws {
    if var bare = try? decoder.unkeyedContainer() {
      items = Lossy.elements(MediaItem.self, from: &bare)
      pagination = nil
      return
    }
    try Lossy.rejectErrorStatus(in: decoder)
    let c = try decoder.container(keyedBy: AnyKey.self)
    var found: [MediaItem] = []
    for name in ["items", "similar", "data"] {
      let candidate = Lossy.array(MediaItem.self, in: c, forKey: AnyKey(name))
      if !candidate.isEmpty { found = candidate; break }
    }
    items = found
    pagination = try? c.decodeIfPresent(Pagination.self, forKey: AnyKey("pagination"))
  }
}
