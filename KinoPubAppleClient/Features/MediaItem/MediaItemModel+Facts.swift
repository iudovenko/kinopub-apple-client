//
//  MediaItemModel+Facts.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend

/// What the title page states about an item: qualities, subtitles, voiceovers, running time.
extension MediaItemModel {

  /// Files of the movie, or of every episode of a series (a series has no files of its own).
  private var allFiles: [FileInfo] {
    hasSeasons ? orderedEpisodes.flatMap(\.files) : mediaItem.files
  }

  /// "4K, 1080p, 720p": every quality there is, best first.
  var qualities: [String] {
    var seen = Set<String>()
    return allFiles.map(\.quality).filter { !$0.isEmpty && seen.insert($0).inserted }
      .sorted { Self.resolution(of: $0) > Self.resolution(of: $1) }
  }

  /// «Русский, английский…» in order, empty when there are no subtitles.
  var subtitleNames: [String] {
    let subtitles = hasSeasons ? orderedEpisodes.flatMap(\.subtitles) : (mediaItem.videos?.first?.subtitles ?? [])
    var seen = Set<String>()
    let codes = subtitles.map(\.lang).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    // Russian and English first; a long list ends with «и ещё N» (the facts card keeps each value to two lines).
    // Codes come as «rus», «ru», «ru-RU»…; the rest follow in alphabetical order of their names.
    func rank(_ code: String) -> Int {
      let c = code.lowercased()
      return c.hasPrefix("ru") ? 0 : (c.hasPrefix("en") ? 1 : 2)
    }
    func name(_ code: String) -> String {
      let localized = Locale.current.localizedString(forLanguageCode: code) ?? code
      return localized.capitalized(with: .current)
    }
    let ranked: [(rank: Int, name: String)] = codes.map { (rank: rank($0), name: name($0)) }
    let names: [String] = ranked.sorted { lhs, rhs in
      if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
      return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }.map(\.name)
    return names
  }

  /// Ways to write a list, longest first: «А, б и ещё 3», then «А и ещё 4» (the facts card takes the first that
  /// fits in two lines). `sentence` writes the names after the first in lower case (languages, genres).
  static func listVariants(_ names: [String], sentence: Bool, upTo: Int = 2) -> [String] {
    guard !names.isEmpty else { return [] }
    return (1...min(upTo, names.count)).reversed().map { count in
      let head = Array(names.prefix(count))
      let shown = sentence ? sentenceList(head) : head.joined(separator: ", ")
      return names.count > count ? shown + " " + String(format: String(localized: "MediaItem_AndMore %lld"), names.count - count) : shown
    }
  }

  /// «Русский, английский»: the first name capitalized, the rest in lower case (names of languages and genres; not
  /// for countries).
  static func sentenceList(_ names: [String]) -> String {
    names.enumerated().map { index, name in
      index == 0 ? name.prefix(1).uppercased() + name.dropFirst() : name.lowercased(with: Locale(identifier: "ru_RU"))
    }.joined(separator: ", ")
  }

  /// Every voiceover the server has, worded as in the player: the audio tracks of the movie, or of all the episodes.
  /// Without tracks, what the item itself says.
  var voiceovers: [String] {
    let tracks = hasSeasons ? orderedEpisodes.flatMap(\.audios).map(AudioTrackDescriptor.init)
                            : (mediaItem.videos ?? []).flatMap(\.audios).map(AudioTrackDescriptor.init)
    let voices = AudioTrackLabel.voices(tracks) { code in
      let name = Locale.current.localizedString(forLanguageCode: code) ?? code
      return name.prefix(1).uppercased() + name.dropFirst()
    }
    return voices.isEmpty ? describedVoiceovers : voices
  }

  /// "Дубляж. Red Head Sound": the item's own line without the leading language.
  private var describedVoiceovers: [String] {
    let raw = (mediaItem.voice ?? "").components(separatedBy: ", ")
    var seen = Set<String>()
    return raw.map { part -> String in
      let trimmed = part.trimmingCharacters(in: .whitespaces)
      guard let dot = trimmed.range(of: ". "), trimmed[..<dot.lowerBound].split(separator: " ").count == 1 else { return trimmed }
      return String(trimmed[dot.upperBound...])
    }
    .filter { !$0.isEmpty && seen.insert($0).inserted }
  }

  /// "2160" for "4K", "1080" for "1080p"; 0 when it cannot be read.
  private static func resolution(of quality: String) -> Int {
    let lower = quality.lowercased()
    if lower.contains("4k") || lower.contains("2160") { return 2160 }
    return Int(lower.filter(\.isNumber)) ?? 0
  }
}

extension MediaItem {
  /// "2 сезона", or `nil` for a movie.
  var seasonsSummary: String? {
    guard let seasons, !seasons.isEmpty else { return nil }
    return String(localized: "MediaItem_SeasonsCount \(seasons.count)")
  }

  /// "Серия ≈ 52 мин": the average episode.
  var episodeRuntime: String? {
    guard let seasons, !seasons.isEmpty else { return nil }
    let durations = seasons.flatMap(\.episodes).map(\.duration).filter { $0 > 0 }
    let average = durations.isEmpty ? duration.average : Double(durations.reduce(0, +)) / Double(durations.count)
    guard average >= 60 else { return nil }
    return String(localized: "MediaItem_EpisodeRuntime \(Int((average / 60).rounded()))")
  }

  /// "1 ч 52 мин" for a movie.
  var movieRuntime: String? {
    let videoSeconds = TimeInterval(videos?.first?.duration ?? 0)
    let seconds = videoSeconds > 0 ? videoSeconds : duration.total
    guard seconds >= 60 else { return nil }
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.hour, .minute]
    formatter.unitsStyle = .abbreviated
    return formatter.string(from: (seconds / 60).rounded() * 60)
  }
}
