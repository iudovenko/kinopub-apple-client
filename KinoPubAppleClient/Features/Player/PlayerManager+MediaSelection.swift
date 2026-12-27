//
//  PlayerManager+MediaSelection.swift
//  KinoPubAppleClient
//
//  Remembered audio track / subtitles per title.
//

import Foundation
import SwiftUI
import Combine
import KinoPubBackend
import KinoPubKit
import KinoPubUI
import AVFoundation
import KinoPubPlayer
import KinoPubLogging
import OSLog

extension PlayerManager {
  // MARK: - Audio / subtitle memory

  /// Re-applies the audio track / subtitles chosen earlier for this title, then starts recording new choices.
  /// Recording starts only afterwards, so neither the stream's automatic initial pick nor our own restore
  /// overwrite what the user chose.
  func restoreMediaSelection(for item: AVPlayerItem) {
    guard watchMode == .media, selectionObserver == nil else { return }
    let titleId = Self.watchMetadata(of: playItem).id
    let memory = selectionMemory.selection(forTitle: titleId)
    let descriptors = audioDescriptors
    Task { @MainActor [weak self] in
      let audible = await item.asset.selectionTracks(for: .audible)
      let legible = await item.asset.selectionTracks(for: .legible)
      var voices: [AudioVoice] = []
      if let audible { voices = await AudioVoice.voices(of: audible, descriptors: descriptors) }
      guard let self, self.player.currentItem === item, self.selectionObserver == nil else { return }

      if let group = audible, let choice = memory.audio, let index = MediaSelectionMatcher.bestMatch(for: choice, in: voices.map(\.candidate)) {
        item.select(group.options[index], in: group)
      }
      if let group = legible, let choice = memory.subtitle {
        if choice.isOff {
          if group.allowsEmptySelection { item.select(nil, in: group) }
        } else if let option = Self.option(matching: choice, in: group) {
          item.select(option, in: group)
        }
      }

      self.audibleGroup = audible
      self.legibleGroup = legible
      self.audioVoices = voices
      self.appliedAudio = audible.flatMap { item.currentMediaSelection.selectedMediaOption(in: $0) }
      self.appliedSubtitle = legible.flatMap { item.currentMediaSelection.selectedMediaOption(in: $0) }
      self.selectionRevision += 1
      self.observeMediaSelection(of: item, titleId: titleId)
      if let legible { await self.surveySubtitles(legible, of: item) }
    }
  }

  /// Finds out what sets subtitles of one language apart, for the languages the menu lists first.
  @MainActor
  private func surveySubtitles(_ group: AVMediaSelectionGroup, of item: AVPlayerItem) async {
    guard PlatformChrome.playerListsTracks, let url = (item.asset as? AVURLAsset)?.url else { return }
    var names: [String?] = []
    for option in group.options {
      let titles = AVMetadataItem.metadataItems(from: option.commonMetadata, withKey: AVMetadataKey.commonKeyTitle, keySpace: .common)
      names.append(try? await titles.first?.load(.stringValue))
    }
    let preferred = Self.preferredSubtitleLanguages
    let wanted = group.options.filter { Self.languageCode(of: $0).map(preferred.contains) ?? false }.compactMap(\.extendedLanguageTag)
    let surveys = await SubtitleSurveyor.survey(master: url, wanted: Set(wanted))
    guard player.currentItem === item, !surveys.isEmpty else { return }
    subtitleNames = names
    subtitleSurveys = surveys
    selectionRevision += 1
  }

  func observeMediaSelection(of item: AVPlayerItem, titleId: Int) {
    selectionObserver = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.mediaSelectionDidChangeNotification, object: item, queue: .main
    ) { [weak self] notification in
      guard let item = notification.object as? AVPlayerItem else { return }
      self?.rememberMediaSelection(of: item, titleId: titleId)
    }
  }

  func rememberMediaSelection(of item: AVPlayerItem, titleId: Int) {
    guard player.currentItem === item else { return }
    selectionRevision += 1
    let audible = audibleGroup
    let legible = legibleGroup
    let selection = item.currentMediaSelection
    // An episode without the remembered dub plays another one: that must not replace the choice.
    if let audible, let option = selection.selectedMediaOption(in: audible), option != appliedAudio,
       let index = audible.options.firstIndex(of: option), audioVoices.indices.contains(index) {
      appliedAudio = option
      selectionMemory.remember(audio: audioVoices[index].choice, forTitle: titleId)
    }
    if let legible, selection.selectedMediaOption(in: legible) != appliedSubtitle {
      let option = selection.selectedMediaOption(in: legible)
      appliedSubtitle = option
      // Forced-only subtitles are what AVKit shows for "Off": remember that as off.
      if let option, !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) {
        selectionMemory.remember(subtitle: Self.choice(for: option, in: legible), forTitle: titleId)
      } else {
        selectionMemory.remember(subtitle: .off, forTitle: titleId)
      }
    }
  }

  /// What the API says about the tracks of the item playing. A downloaded copy keeps only the stream's names.
  private var audioDescriptors: [AudioTrackDescriptor] {
    if let episode = playItem as? Episode { return episode.audios.map(AudioTrackDescriptor.init) }
    if let item = playItem as? MediaItem { return item.videos?.first?.audios.map(AudioTrackDescriptor.init) ?? [] }
    return []
  }

  static func choice(for option: AVMediaSelectionOption, in group: AVMediaSelectionGroup) -> MediaSelectionChoice {
    let candidate = subtitleCandidates(of: group)[group.options.firstIndex(of: option) ?? 0]
    return MediaSelectionChoice(language: candidate.language, name: candidate.name)
  }

  static func option(matching choice: MediaSelectionChoice, in group: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
    MediaSelectionMatcher.bestMatch(for: choice, in: subtitleCandidates(of: group)).map { group.options[$0] }
  }

  /// Named by language and which one of it they are («rus 2»): the system's names are the same for all tracks of a
  /// language, and the stream's («RUS #05») change from episode to episode.
  private static func subtitleCandidates(of group: AVMediaSelectionGroup) -> [MediaSelectionCandidate] {
    let ordinals = Dictionary(uniqueKeysWithValues: subtitleTracks(of: group).map { ($0.id, $0.ordinal) })
    return group.options.enumerated().map { index, option in
      let language = option.extendedLanguageTag ?? option.locale?.identifier
      let number = ordinals[index].map(String.init) ?? "forced"
      return MediaSelectionCandidate(language: language, name: "\(language ?? option.displayName) \(number)",
                                     isForced: ordinals[index] == nil)
    }
  }
}
