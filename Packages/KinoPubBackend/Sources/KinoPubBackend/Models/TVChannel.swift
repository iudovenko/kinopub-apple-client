//
//  TVChannel.swift
//  KinoPubBackend
//

import Foundation

public struct TVChannel: Decodable, Hashable, Identifiable, Sendable {
  public let id: Int
  public let name: String
  public let title: String
  public let stream: URL?
  public let logos: [String: String]
  public let status: String

  private enum CodingKeys: String, CodingKey { case id, name, title, stream, logos, status }

  public init(id: Int, name: String, title: String, stream: URL?, logos: [String: String] = [:], status: String = "enable") {
    self.id = id
    self.name = name
    self.title = title
    self.stream = stream
    self.logos = logos
    self.status = status
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let id = Lossy.int(c, .id) else {
      throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "id"))
    }
    self.id = id
    name = Lossy.string(c, .name) ?? ""
    let title = Lossy.string(c, .title) ?? ""
    self.title = title.isEmpty ? name : title
    stream = Lossy.string(c, .stream).flatMap { URL(string: $0) }
    // The key names are not documented: take whatever string map is there.
    logos = (try? c.decodeIfPresent([String: String].self, forKey: .logos)) ?? [:]
    status = Lossy.string(c, .status) ?? ""
  }

  public var isPlayable: Bool { status == "enable" && stream != nil }

  public var logoURL: URL? {
    for key in ["m", "l", "s", "medium", "small", "big"] {
      if let value = logos[key], let url = URL(string: value) { return url }
    }
    return logos.sorted { $0.key < $1.key }.lazy.compactMap { URL(string: $0.value) }.first
  }
}

public struct TVChannelsResponse: Decodable {
  public let channels: [TVChannel]

  private enum CodingKeys: String, CodingKey { case channels }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    channels = Lossy.array(TVChannel.self, in: c, forKey: .channels)
  }
}

public enum TVChannelList {
  public static func playable(_ channels: [TVChannel]) -> [TVChannel] { channels.filter(\.isPlayable) }

  /// Case and diacritic insensitive match on the title or the technical name; an empty query keeps everything.
  public static func filter(_ channels: [TVChannel], query: String) -> [TVChannel] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return channels }
    return channels.filter { $0.title.localizedStandardContains(text) || $0.name.localizedStandardContains(text) }
  }
}
