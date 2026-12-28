//
//  AudioTrackLabel.swift
//  KinoPubBackend
//

import Foundation

/// What the API says about one audio track, independent of the episode / video model it came from. Stored with a
/// download (`renditionName`: the stream's own name of the track then), so it is `Codable`.
public struct AudioTrackDescriptor: Codable, Hashable, Sendable {
  public let index: Int
  public let typeTitle: String?
  public let authorTitle: String?
  public let lang: String
  public let channels: Int
  /// The studio («LostFilm») and the kind of translation («Многоголосый», «MVO») by id: titles get reworded, ids stay.
  public var authorId: Int?
  public var typeId: Int?
  public var typeShortTitle: String?
  /// The master playlist's NAME of the track, when it was matched once (a download keeps only those it fetched).
  public var renditionName: String?

  public init(index: Int, typeTitle: String?, authorTitle: String?, lang: String, channels: Int,
              authorId: Int? = nil, typeId: Int? = nil, typeShortTitle: String? = nil, renditionName: String? = nil) {
    self.index = index
    self.typeTitle = typeTitle
    self.authorTitle = authorTitle
    self.lang = lang
    self.channels = channels
    self.authorId = authorId
    self.typeId = typeId
    self.typeShortTitle = typeShortTitle
    self.renditionName = renditionName
  }

  public init(_ audio: EpisodeAudio) {
    self.init(index: audio.index, typeTitle: audio.type?.title, authorTitle: audio.author?.title, lang: audio.lang,
              channels: audio.channels, authorId: audio.author?.id, typeId: audio.type?.id,
              typeShortTitle: audio.type?.shortTitle)
  }

  public init(_ audio: VideoAudio) {
    self.init(index: audio.index, typeTitle: audio.type?.title, authorTitle: audio.author?.title, lang: audio.lang,
              channels: audio.channels, authorId: audio.author?.id, typeId: audio.type?.id,
              typeShortTitle: audio.type?.shortTitle)
  }

  /// The same track, remembered under the stream's name.
  public func named(_ renditionName: String) -> AudioTrackDescriptor {
    var copy = self
    copy.renditionName = renditionName
    return copy
  }
}

public enum AudioTrackLabel {

  /// «Многоголосый · Дохалов (rus, 5.1)»; missing parts are left out.
  public static func text(_ track: AudioTrackDescriptor) -> String {
    let parts = [track.typeTitle, track.authorTitle].compactMap { $0 }.filter { !$0.isEmpty }
    var details = [String]()
    if !track.lang.isEmpty { details.append(track.lang) }
    if let layout = channelLayout(track.channels) { details.append(layout) }
    let main = parts.joined(separator: " · ")
    let tail = details.isEmpty ? "" : "(\(details.joined(separator: ", ")))"
    return [main, tail].filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// What a person tells dubs of one language apart by, the studio first: «LostFilm · Многоголосый»; nil when the API
  /// knows neither.
  public static func voice(_ track: AudioTrackDescriptor) -> String? {
    let parts = [track.authorTitle, track.typeTitle].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// A stream's own name without its number and language: «01. Дубляж (RUS)» is «Дубляж».
  public static func bareName(_ renditionName: String) -> String {
    let bare = renditionName
      .replacingOccurrences(of: #"^\s*\d+\.\s*"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\s*\([A-Za-z]{2,3}\)(?=\s|$)"#, with: "", options: .regularExpression)
    return bare.isEmpty ? renditionName : bare
  }

  /// What a stream's name says after the language: «AC3» of «09. Многоголосый. TVShows (RUS) AC3».
  public static func format(_ renditionName: String) -> String? {
    guard let language = renditionName.range(of: #"\([A-Za-z]{2,3}\)\s+(?=\S)"#, options: .regularExpression) else { return nil }
    return renditionName[language.upperBound...].trimmingCharacters(in: .whitespaces)
  }

  public static func channelLayout(_ channels: Int) -> String? {
    switch channels {
    case ..<1: return nil
    case 1: return "1.0"
    case 2: return "2.0"
    case 6: return "5.1"
    case 8: return "7.1"
    default: return "\(channels)ch"
    }
  }

  /// Finds the track a stream rendition ("01. Многоголосый, закадровый (RUS)") belongs to:
  /// 0. a descriptor stored under that very name (a download's);
  /// 1. the leading number of the name, when it equals a track's `index`;
  /// 2. the position, when the stream has as many tracks as the API: tracks in `index` order (the API does not
  ///    promise its own order, the master lists them by index);
  /// 3. otherwise nil.
  public static func match(renditionName: String, position: Int, of total: Int, in tracks: [AudioTrackDescriptor]) -> AudioTrackDescriptor? {
    if let stored = tracks.first(where: { $0.renditionName == renditionName }) { return stored }
    let digits = renditionName.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
    if !digits.isEmpty, let number = Int(digits), renditionName.trimmingCharacters(in: .whitespaces).dropFirst(digits.count).hasPrefix("."),
       let byIndex = tracks.first(where: { $0.index == number }) {
      return byIndex
    }
    let ordered = tracks.sorted { $0.index < $1.index }
    return total == ordered.count && ordered.indices.contains(position) ? ordered[position] : nil
  }

  /// What a download keeps of the API's tracks: those of `names` (the tracks it fetches) that match, matched against
  /// the whole master (`master`: its NAMEs in order) and stored under their names, since the downloaded copy's own
  /// playlist lists fewer tracks and positions no longer agree.
  public static func stored(names: [String], master: [String], tracks: [AudioTrackDescriptor]) -> [AudioTrackDescriptor] {
    names.compactMap { name in
      guard let position = master.firstIndex(of: name) else { return nil }
      return match(renditionName: name, position: position, of: master.count, in: tracks)?.named(name)
    }
  }

  /// Which rule `match` used, for the journal: "name", "number", "position" or nil.
  public static func matchLevel(renditionName: String, position: Int, of total: Int, in tracks: [AudioTrackDescriptor]) -> String? {
    if tracks.contains(where: { $0.renditionName == renditionName }) { return "name" }
    guard let found = match(renditionName: renditionName, position: position, of: total, in: tracks) else { return nil }
    let digits = renditionName.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
    return Int(digits) == found.index && !digits.isEmpty ? "number" : "position"
  }
}
