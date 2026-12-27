//
//  PlayerManager+Settings.swift
//  KinoPubAppleClient
//
//  What the single settings menu of the player reads and sets: audio tracks, subtitles and speed.
//

import Foundation
import AVFoundation
import KinoPubKit
import KinoPubUI
import KinoPubPlayer

extension PlayerManager {
  /// Audio tracks of the current stream, by studio and kind (the system's own names say only the language).
  var audioOptions: [PlayerAudioTrack] {
    _ = selectionRevision
    return AudioVoice.tracks(audioVoices)
  }

  /// Index of the audio track playing now.
  var selectedAudio: Int? {
    _ = selectionRevision
    guard let group = audibleGroup, let item = player.currentItem,
          let option = item.currentMediaSelection.selectedMediaOption(in: group) else { return nil }
    return group.options.firstIndex(of: option)
  }

  /// Subtitles a person can pick (forced-only tracks are what «off» shows, so they are left out).
  var subtitleOptions: [PlayerSubtitleTrack] {
    _ = selectionRevision
    return legibleGroup.map { Self.subtitleTracks(of: $0, details: subtitleDetails) } ?? []
  }

  /// The languages of the device first, then Russian and English.
  static func subtitleTracks(of group: AVMediaSelectionGroup, details: [Int: String] = [:]) -> [PlayerSubtitleTrack] {
    let options = group.options.enumerated().filter { !$0.element.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
    var preferred: [String] = []
    for wanted in preferredSubtitleLanguages {
      for (_, option) in options where languageCode(of: option) == wanted && !preferred.contains(languageName(of: option)) {
        preferred.append(languageName(of: option))
      }
    }
    return PlayerSubtitleTrack.list(options.map { ($0.offset, languageName(of: $0.element), details[$0.offset]) },
                                    preferred: preferred)
  }

  /// Three-letter codes.
  static var preferredSubtitleLanguages: [String] {
    (Locale.preferredLanguages.map { Locale(identifier: $0).language.languageCode } + [.russian, .english])
      .compactMap { $0?.identifier(.alpha3) }
  }

  static func languageCode(of option: AVMediaSelectionOption) -> String? {
    option.locale?.language.languageCode?.identifier(.alpha3)
  }

  /// `displayName` is «ENG #08 - English» for a language of the device. Tracks without a name in the stream are the
  /// system's own (translated ones): it words those itself.
  private static func languageName(of option: AVMediaSelectionOption) -> String {
    let titles = AVMetadataItem.metadataItems(from: option.commonMetadata, withKey: AVMetadataKey.commonKeyTitle, keySpace: .common)
    guard !titles.isEmpty, let tag = option.extendedLanguageTag,
          let name = Locale.current.localizedString(forIdentifier: tag), !name.isEmpty else { return option.displayName }
    return name.prefix(1).uppercased() + name.dropFirst()
  }

  /// By option index: «для слабослышащих», «неполные» or the translator, for languages with several tracks.
  private var subtitleDetails: [Int: String] {
    guard let group = legibleGroup, !subtitleSurveys.isEmpty else { return [:] }
    var details: [Int: String] = [:]
    for (index, name) in subtitleNames.enumerated() where group.options.indices.contains(index) {
      guard let name, let survey = subtitleSurveys[name] else { continue }
      let siblings = subtitleNames.enumerated().compactMap { other, name -> SubtitleSurvey? in
        guard let name, group.options[other].extendedLanguageTag == group.options[index].extendedLanguageTag else { return nil }
        return subtitleSurveys[name]
      }
      switch survey.trait(among: siblings) {
      case .captions: details[index] = String(localized: "Player_Subtitles_SDH")
      case .partial: details[index] = String(localized: "Player_Subtitles_Partial")
      case nil: details[index] = survey.author
      }
    }
    return details
  }

  /// Index of the shown subtitles; `nil` when they are off.
  var selectedSubtitle: Int? {
    _ = selectionRevision
    guard let group = legibleGroup, let item = player.currentItem,
          let option = item.currentMediaSelection.selectedMediaOption(in: group),
          !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) else { return nil }
    return group.options.firstIndex(of: option)
  }

  func selectAudio(_ index: Int) {
    guard let group = audibleGroup, group.options.indices.contains(index) else { return }
    player.currentItem?.select(group.options[index], in: group)
    selectionRevision += 1
  }

  /// `nil` turns subtitles off (forced subtitles, if the stream has them, stay as AVKit would show them).
  func selectSubtitle(_ index: Int?) {
    guard let group = legibleGroup, let item = player.currentItem else { return }
    if let index, group.options.indices.contains(index) {
      item.select(group.options[index], in: group)
    } else if group.allowsEmptySelection {
      item.select(nil, in: group)
    } else if let forced = group.options.first(where: { $0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }) {
      item.select(forced, in: group)
    }
    selectionRevision += 1
  }

  /// Picked in the menu: playing goes on at that speed, a paused player starts at it. It is remembered through
  /// the rate observers.
  func setPlaybackSpeed(_ rate: Float) {
    player.defaultRate = rate
    if player.rate > 0 { player.rate = rate }
    playbackSpeed = rate
  }

  static func speedName(_ rate: Float) -> String {
    rate.formatted(.number.precision(.fractionLength(0...2))) + "×"
  }
}
