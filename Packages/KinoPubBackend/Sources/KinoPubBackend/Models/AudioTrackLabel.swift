//
//  AudioTrackLabel.swift
//  KinoPubBackend
//

import Foundation

/// What the API says about one audio track, independent of the episode / video model it came from.
public struct AudioTrackDescriptor: Hashable, Sendable {
  public let index: Int
  public let typeTitle: String?
  public let authorTitle: String?
  public let lang: String
  public let channels: Int

  public init(index: Int, typeTitle: String?, authorTitle: String?, lang: String, channels: Int) {
    self.index = index
    self.typeTitle = typeTitle
    self.authorTitle = authorTitle
    self.lang = lang
    self.channels = channels
  }

  public init(_ audio: EpisodeAudio) {
    self.init(index: audio.index, typeTitle: audio.type?.title, authorTitle: audio.author?.title, lang: audio.lang, channels: audio.channels)
  }

  public init(_ audio: VideoAudio) {
    self.init(index: audio.index, typeTitle: audio.type?.title, authorTitle: audio.author?.title, lang: audio.lang, channels: audio.channels)
  }
}

public enum AudioTrackLabel {

  /// «Дохалов · Многоголосый (rus, 5.1)»: worded as in the player's menu; missing parts are left out.
  public static func text(_ track: AudioTrackDescriptor) -> String {
    var details = [String]()
    if !track.lang.isEmpty { details.append(track.lang) }
    if let layout = channelLayout(track.channels) { details.append(layout) }
    let main = voice(track) ?? ""
    let tail = details.isEmpty ? "" : "(\(details.joined(separator: ", ")))"
    return [main, tail].filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// What a person tells dubs of one language apart by, the studio first: «LostFilm · Многоголосый»; nil when the API
  /// knows neither.
  public static func voice(_ track: AudioTrackDescriptor) -> String? {
    let parts = [track.authorTitle, track.typeTitle].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// Every voiceover of these tracks once, in the order they come: «LostFilm · Многоголосый». Languages other than
  /// Russian are named too («Оригинал · Английский»); a track without a studio and a kind is its language alone.
  public static func voices(_ tracks: [AudioTrackDescriptor], languageName: (String) -> String) -> [String] {
    var seen = Set<String>()
    return tracks.compactMap { track -> String? in
      let isRussian = track.lang.lowercased().hasPrefix("ru")
      let language = track.lang.isEmpty ? nil : languageName(track.lang)
      guard let voice = voice(track) else { return language }
      return isRussian ? voice : [voice, language].compactMap { $0 }.joined(separator: " · ")
    }.filter { seen.insert($0).inserted }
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

  /// Finds the track a stream rendition ("01. Многоголосый, закадровый (RUS)") belongs to: by its leading number when
  /// that equals a track index, otherwise by position when both lists are equally long; nil when neither applies.
  public static func match(renditionName: String, position: Int, of total: Int, in tracks: [AudioTrackDescriptor]) -> AudioTrackDescriptor? {
    let digits = renditionName.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }
    if !digits.isEmpty, let number = Int(digits), renditionName.dropFirst(digits.count).hasPrefix("."),
       let byIndex = tracks.first(where: { $0.index == number }) {
      return byIndex
    }
    return total == tracks.count && tracks.indices.contains(position) ? tracks[position] : nil
  }
}
