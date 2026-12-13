//
//  HLSPlaylist.swift
//
//  A small, tolerant parser for the parts of HLS (RFC 8216) needed to download a VOD stream:
//  master playlists (variants + audio / subtitle renditions) and media playlists (segments).
//

import Foundation

public enum HLSPlaylistError: Error, Equatable {
  /// The text does not start with `#EXTM3U`.
  case notAPlaylist
  /// A media playlist without a single segment.
  case noSegments
  /// A master playlist without a single variant.
  case noVariants
  /// Encrypted (AES-128 / SAMPLE-AES / FairPlay) streams can not be stored for offline playback by us.
  case encrypted(method: String)
}

/// A `KEY="value",OTHER=123` attribute list. Keys are kept upper-cased, quotes are removed.
public struct HLSAttributes: Equatable {
  public private(set) var values: [String: String] = [:]
  /// Keys in their original order, so attributes can be written back unchanged.
  public private(set) var order: [String] = []
  /// Which values were quoted in the source (needed to write them back correctly).
  private var quoted: Set<String> = []

  public init(_ text: Substring) {
    var index = text.startIndex
    while index < text.endIndex {
      // Key up to "="
      guard let eq = text[index...].firstIndex(of: "=") else { break }
      let key = text[index..<eq].trimmingCharacters(in: .whitespaces).uppercased()
      var cursor = text.index(after: eq)
      var value = ""
      var isQuoted = false
      if cursor < text.endIndex, text[cursor] == "\"" {
        // Quoted strings may contain commas.
        isQuoted = true
        let start = text.index(after: cursor)
        let end = text[start...].firstIndex(of: "\"") ?? text.endIndex
        value = String(text[start..<end])
        cursor = end < text.endIndex ? text.index(after: end) : end
      }
      let comma = text[cursor...].firstIndex(of: ",") ?? text.endIndex
      if !isQuoted { value = text[cursor..<comma].trimmingCharacters(in: .whitespaces) }
      if !key.isEmpty {
        if values[key] == nil { order.append(key) }
        values[key] = value
        if isQuoted { quoted.insert(key) } else { quoted.remove(key) }
      }
      index = comma < text.endIndex ? text.index(after: comma) : comma
    }
  }

  public subscript(key: String) -> String? { values[key] }

  /// Serializes back to `KEY=value,KEY2="value"` in the original order, skipping `excluded` keys.
  public func serialized(excluding excluded: Set<String> = []) -> String {
    order.filter { !excluded.contains($0) }.compactMap { key in
      values[key].map { "\(key)=\(quoted.contains(key) ? "\"\($0)\"" : $0)" }
    }.joined(separator: ",")
  }
}

// MARK: - Master playlist

public struct HLSMasterPlaylist: Equatable {
  public struct Variant: Equatable {
    public let url: URL
    public let attributes: HLSAttributes
    public var bandwidth: Int { Int(attributes["BANDWIDTH"] ?? "") ?? 0 }
    public var averageBandwidth: Int? { attributes["AVERAGE-BANDWIDTH"].flatMap(Int.init) }
    public var resolution: (width: Int, height: Int)? {
      let parts = (attributes["RESOLUTION"] ?? "").lowercased().split(separator: "x").compactMap { Int($0) }
      return parts.count == 2 ? (parts[0], parts[1]) : nil
    }
    public var audioGroup: String? { attributes["AUDIO"] }
    public var subtitlesGroup: String? { attributes["SUBTITLES"] }

    public static func == (lhs: Variant, rhs: Variant) -> Bool { lhs.url == rhs.url && lhs.attributes == rhs.attributes }
  }

  public struct Rendition: Equatable {
    public let attributes: HLSAttributes
    /// `nil` when the rendition is muxed into the variant stream.
    public let url: URL?
    public var type: String { attributes["TYPE"]?.uppercased() ?? "" }
    public var groupID: String { attributes["GROUP-ID"] ?? "" }
    public var name: String { attributes["NAME"] ?? "" }
    public var language: String? { attributes["LANGUAGE"] }
    public var isDefault: Bool { attributes["DEFAULT"]?.uppercased() == "YES" }
  }

  public let version: Int?
  public let variants: [Variant]
  public let renditions: [Rendition]

  public var audioRenditions: [Rendition] { renditions.filter { $0.type == "AUDIO" } }
  public var subtitleRenditions: [Rendition] { renditions.filter { $0.type == "SUBTITLES" } }
}

// MARK: - Media playlist

public struct HLSMediaPlaylist: Equatable {
  public struct ByteRange: Codable, Equatable {
    public let length: Int64
    public let offset: Int64?
  }

  /// An `EXT-X-MAP` (fMP4 initialization section).
  public struct Map: Equatable {
    public let url: URL
    public let byteRange: ByteRange?
  }

  public struct Segment: Equatable {
    public let url: URL
    public let duration: Double
    public let title: String
    public let byteRange: ByteRange?
    public let map: Map?
    public let discontinuity: Bool
  }

  public let version: Int?
  public let targetDuration: Int?
  public let segments: [Segment]
  public let hasEndList: Bool

  public var totalDuration: Double { segments.reduce(0) { $0 + $1.duration } }
}

// MARK: - Parsing

public enum HLSPlaylist {

  /// `true` for a master playlist (it lists variants instead of segments).
  public static func isMaster(_ text: String) -> Bool {
    text.contains("#EXT-X-STREAM-INF")
  }

  public static func parseMaster(_ text: String, baseURL: URL) throws -> HLSMasterPlaylist {
    let lines = try normalizedLines(text)
    var version: Int?
    var variants: [HLSMasterPlaylist.Variant] = []
    var renditions: [HLSMasterPlaylist.Rendition] = []
    var pendingVariant: HLSAttributes?

    for line in lines {
      if let value = tagValue(line, "#EXT-X-VERSION:") {
        version = Int(value)
      } else if let value = tagValue(line, "#EXT-X-MEDIA:") {
        let attributes = HLSAttributes(value)
        let url = attributes["URI"].flatMap { resolve($0, against: baseURL) }
        renditions.append(.init(attributes: attributes, url: url))
      } else if let value = tagValue(line, "#EXT-X-STREAM-INF:") {
        pendingVariant = HLSAttributes(value)
      } else if line.hasPrefix("#") {
        continue   // unknown tags and comments are ignored (I-frame playlists, session data, ...)
      } else if let attributes = pendingVariant, let url = resolve(line, against: baseURL) {
        variants.append(.init(url: url, attributes: attributes))
        pendingVariant = nil
      }
    }
    guard !variants.isEmpty else { throw HLSPlaylistError.noVariants }
    return HLSMasterPlaylist(version: version, variants: variants, renditions: renditions)
  }

  public static func parseMedia(_ text: String, baseURL: URL) throws -> HLSMediaPlaylist {
    let lines = try normalizedLines(text)
    var version: Int?
    var targetDuration: Int?
    var segments: [HLSMediaPlaylist.Segment] = []
    var hasEndList = false

    var duration: Double?
    var title = ""
    var byteRange: HLSMediaPlaylist.ByteRange?
    var discontinuity = false
    var map: HLSMediaPlaylist.Map?
    // Byte ranges without an offset continue where the previous range of the same file ended.
    var nextOffset: [URL: Int64] = [:]

    for line in lines {
      if let value = tagValue(line, "#EXT-X-VERSION:") {
        version = Int(value)
      } else if let value = tagValue(line, "#EXT-X-TARGETDURATION:") {
        targetDuration = Int(value.trimmingCharacters(in: .whitespaces))
      } else if let value = tagValue(line, "#EXTINF:") {
        let parts = value.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
        duration = Double(parts.first?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0
        title = parts.count > 1 ? String(parts[1]) : ""
      } else if let value = tagValue(line, "#EXT-X-BYTERANGE:") {
        byteRange = parseByteRange(value)
      } else if line.hasPrefix("#EXT-X-DISCONTINUITY"), !line.hasPrefix("#EXT-X-DISCONTINUITY-SEQUENCE") {
        discontinuity = true
      } else if let value = tagValue(line, "#EXT-X-MAP:") {
        let attributes = HLSAttributes(value)
        if let uri = attributes["URI"], let url = resolve(uri, against: baseURL) {
          map = .init(url: url, byteRange: attributes["BYTERANGE"].map { parseByteRange(Substring($0)) })
        }
      } else if let value = tagValue(line, "#EXT-X-KEY:") {
        let method = HLSAttributes(value)["METHOD"]?.uppercased() ?? "NONE"
        if method != "NONE" { throw HLSPlaylistError.encrypted(method: method) }
      } else if line.hasPrefix("#EXT-X-ENDLIST") {
        hasEndList = true
      } else if line.hasPrefix("#") {
        continue
      } else if let url = resolve(line, against: baseURL) {
        var range = byteRange
        if let current = range {
          let offset = current.offset ?? nextOffset[url] ?? 0
          range = .init(length: current.length, offset: offset)
          nextOffset[url] = offset + current.length
        }
        segments.append(.init(url: url, duration: duration ?? 0, title: title, byteRange: range,
                              map: map, discontinuity: discontinuity))
        duration = nil; title = ""; byteRange = nil; discontinuity = false
      }
    }
    guard !segments.isEmpty else { throw HLSPlaylistError.noSegments }
    return HLSMediaPlaylist(version: version, targetDuration: targetDuration, segments: segments, hasEndList: hasEndList)
  }

  // MARK: Helpers

  /// Lines without whitespace / BOM / empty lines; throws when the header is missing.
  private static func normalizedLines(_ text: String) throws -> [String] {
    let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
      .split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{FEFF}"))) }
      .filter { !$0.isEmpty }
    guard lines.first?.hasPrefix("#EXTM3U") == true else { throw HLSPlaylistError.notAPlaylist }
    return lines
  }

  private static func tagValue(_ line: String, _ tag: String) -> Substring? {
    line.hasPrefix(tag) ? line.dropFirst(tag.count) : nil
  }

  /// "1000@200" or "1000".
  private static func parseByteRange(_ text: Substring) -> HLSMediaPlaylist.ByteRange {
    let parts = text.split(separator: "@")
    return .init(length: Int64(parts.first?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0,
                 offset: parts.count > 1 ? Int64(parts[1].trimmingCharacters(in: .whitespaces)) : nil)
  }

  /// Resolves an absolute or relative URI against the playlist URL.
  static func resolve(_ uri: String, against base: URL) -> URL? {
    URL(string: uri, relativeTo: base)?.absoluteURL
  }
}
