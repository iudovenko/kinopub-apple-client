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
      let audible = try? await item.asset.loadMediaSelectionGroup(for: .audible)
      let legible = try? await item.asset.loadMediaSelectionGroup(for: .legible)
      var names: [String] = []
      if let audible { names = AudioVoice.titles(await AudioVoice.voices(of: audible, descriptors: descriptors)) }
      guard let self, self.player.currentItem === item, self.selectionObserver == nil else { return }

      if let group = audible, let choice = memory.audio, let option = Self.option(matching: choice, in: group) {
        item.select(option, in: group)
      }
      if let group = legible, let choice = memory.subtitle {
        if choice.isOff {
          if group.allowsEmptySelection { item.select(nil, in: group) }
        } else if let option = Self.option(matching: choice, in: group) {
          item.select(option, in: group)
        }
      }

      self.audibleGroup = audible
      self.audioNames = names
      self.legibleGroup = legible
      self.selectionRevision += 1
      self.observeMediaSelection(of: item, titleId: titleId)
    }
  }

  /// What the API says about the audio tracks of what is playing (studio, kind, channels).
  private var audioDescriptors: [AudioTrackDescriptor] {
    if let episode = playItem as? Episode { return episode.audios.map(AudioTrackDescriptor.init) }
    if let item = playItem as? MediaItem { return item.videos?.first?.audios.map(AudioTrackDescriptor.init) ?? [] }
    return []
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
    if let audible, let option = selection.selectedMediaOption(in: audible) {
      selectionMemory.remember(audio: Self.choice(for: option), forTitle: titleId)
    }
    if let legible {
      let option = selection.selectedMediaOption(in: legible)
      // Forced-only subtitles are what AVKit shows for "Off": remember that as off.
      if let option, !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) {
        selectionMemory.remember(subtitle: Self.choice(for: option), forTitle: titleId)
      } else {
        selectionMemory.remember(subtitle: .off, forTitle: titleId)
      }
    }
  }

  static func choice(for option: AVMediaSelectionOption) -> MediaSelectionChoice {
    MediaSelectionChoice(language: option.extendedLanguageTag ?? option.locale?.identifier, name: option.displayName)
  }

  static func option(matching choice: MediaSelectionChoice, in group: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
    let candidates = group.options.map {
      MediaSelectionCandidate(language: $0.extendedLanguageTag ?? $0.locale?.identifier,
                              name: $0.displayName,
                              isForced: $0.hasMediaCharacteristic(.containsOnlyForcedSubtitles))
    }
    return MediaSelectionMatcher.bestMatch(for: choice, in: candidates).map { group.options[$0] }
  }
}
