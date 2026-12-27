//
//  SubtitleSurvey.swift
//  KinoPubKit
//
//  Tells subtitles of one language apart. A stream names them only «RUS #04» and «RUS #05», so their text is looked at:
//  one describes sounds, another covers a part of the lines, a third is signed by who made it.
//

import Foundation

public struct SubtitleSurvey: Equatable, Sendable {
  public enum Trait: Equatable, Sendable {
    /// Describes sounds and music (SDH).
    case captions
    /// Far fewer lines than its neighbour has: signs and foreign speech, or an unfinished translation.
    case partial
  }

  public let cues: Int
  /// Cues that describe a sound: «[музыка]», «(смеётся)», «♪».
  public let soundCues: Int
  /// Who translated them, from the closing line («Перевод субтитров: …»).
  public let author: String?

  /// nil: nothing sets it apart from the other tracks of its language.
  public func trait(among siblings: [SubtitleSurvey]) -> Trait? {
    let longest = siblings.map(\.cues).max() ?? cues
    if cues * 5 < longest * 2 { return .partial }
    return cues >= 20 && soundCues * 25 >= cues ? .captions : nil
  }

  public init(cues: Int, soundCues: Int, author: String? = nil) {
    self.cues = cues
    self.soundCues = soundCues
    self.author = author
  }

  /// From the text of WebVTT files.
  public init(webVTT texts: [String]) {
    let blocks = texts.flatMap { text in
      text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n").compactMap { block -> String? in
        let lines = block.components(separatedBy: "\n")
        guard let timing = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
        return lines[(timing + 1)...].joined(separator: " ")
      }
    }
    let sound = #"\[[^\]]{2,}\]|\([^)]{2,}\)|[♪♫]"#
    self.init(cues: blocks.count,
              soundCues: blocks.filter { $0.range(of: sound, options: .regularExpression) != nil }.count,
              author: blocks.reversed().lazy.compactMap(Self.author).first)
  }

  private static func author(in cue: String) -> String? {
    let plain = cue.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    let credit = #"^(перевод субтитров|субтитры|переводчик|subtitles? (translation )?by|translated by)\s*:?\s*"#
    guard let head = plain.range(of: credit, options: [.regularExpression, .caseInsensitive]) else { return nil }
    let isRussian = plain.first?.isASCII == false
    // «Субтитры» may also just begin a line of speech.
    if isRussian, !plain[head].contains(":") { return nil }
    let name = plain[head.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " .,"))
    return (3...40).contains(name.count) ? name : nil
  }
}

/// Reads the subtitle tracks of a stream that share a language.
public enum SubtitleSurveyor {
  /// Enough of a track cut in many pieces; the same pieces of each, so their counts compare.
  private static let mostPieces = 12

  /// By the name the stream gives a track («RUS #05»); only languages in `wanted` (tags as the stream writes them)
  /// that have several tracks. Whatever does not load is left out.
  public static func survey(master: URL, wanted: Set<String>, session: URLSession = .shared) async -> [String: SubtitleSurvey] {
    guard let text = await text(master, session),
          let playlist = try? HLSPlaylist.parseMaster(text, baseURL: master) else { return [:] }
    let tracks = playlist.subtitleRenditions.filter { $0.attributes["FORCED"]?.uppercased() != "YES" }
    let repeated = Dictionary(grouping: tracks) { $0.language ?? "" }.filter { wanted.contains($0.key) && $0.value.count > 1 }
    return await withTaskGroup(of: (String, SubtitleSurvey?).self) { group in
      for track in repeated.values.joined() {
        guard let url = track.url else { continue }
        group.addTask { (track.name, await survey(track: url, session)) }
      }
      var found: [String: SubtitleSurvey] = [:]
      for await (name, survey) in group { found[name] = survey }
      return found
    }
  }

  private static func survey(track url: URL, _ session: URLSession) async -> SubtitleSurvey? {
    guard let list = await text(url, session), let media = try? HLSPlaylist.parseMedia(list, baseURL: url) else { return nil }
    let step = max(1, media.segments.count / mostPieces)
    var texts: [String] = []
    for index in stride(from: 0, to: media.segments.count, by: step) {
      guard !Task.isCancelled, let piece = await text(media.segments[index].url, session) else { return nil }
      texts.append(piece)
    }
    return SubtitleSurvey(webVTT: texts)
  }

  static func text(_ url: URL, _ session: URLSession) async -> String? {
    guard let (data, response) = try? await session.data(from: url),
          (response as? HTTPURLResponse).map({ $0.statusCode < 400 }) ?? true else { return nil }
    return String(data: data, encoding: .utf8)
  }
}
