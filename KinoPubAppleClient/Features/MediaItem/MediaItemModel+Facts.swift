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

  /// "Русский, Английский", or `nil` when there are no subtitles.
  var subtitleLanguages: String? {
    let subtitles = hasSeasons ? orderedEpisodes.flatMap(\.subtitles) : (mediaItem.videos?.first?.subtitles ?? [])
    var seen = Set<String>()
    var codes = subtitles.map(\.lang).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    // Russian and English first; a long list ends with «и ещё N» (the facts card keeps each value to two lines).
    let preferred = ["rus", "ru", "eng", "en"]
    codes.sort { (preferred.firstIndex(of: $0.lowercased()) ?? 99) < (preferred.firstIndex(of: $1.lowercased()) ?? 99) }
    let names = codes.map { code in
      (Locale.current.localizedString(forLanguageCode: code) ?? code).capitalized(with: .current)
    }
    guard !names.isEmpty else { return nil }
    let shown = names.prefix(3).joined(separator: ", ")
    return names.count > 3 ? shown + " " + String(format: String(localized: "MediaItem_AndMore %lld"), names.count - 3) : shown
  }

  /// "Дубляж. Red Head Sound": the item's voiceovers without the leading language.
  var voiceovers: [String] {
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
