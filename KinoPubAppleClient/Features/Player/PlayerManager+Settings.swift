//
//  PlayerManager+Settings.swift
//  KinoPubAppleClient
//
//  What the single settings menu of the player reads and sets: audio tracks, subtitles and speed.
//

import Foundation
import AVFoundation
import KinoPubUI
import KinoPubPlayer

extension PlayerManager {
  /// Audio tracks of the current stream by studio and kind, under their languages (the system's own names say only
  /// the language).
  var audioOptions: [PlayerAudioTrack] {
    _ = selectionRevision
    guard let group = audibleGroup, audioVoices.count == group.options.count else { return [] }
    return AudioVoice.tracks(audioVoices)
  }

  /// Index of the audio track playing now.
  var selectedAudio: Int? {
    _ = selectionRevision
    guard let group = audibleGroup, let item = player.currentItem,
          let option = item.currentMediaSelection.selectedMediaOption(in: group) else { return nil }
    return group.options.firstIndex(of: option)
  }

  /// Subtitles a person can pick. Forced-only tracks are what «off» shows, and «Скрытые субтитры» (closed captions)
  /// is a placeholder AVFoundation adds to any master without `CLOSED-CAPTIONS=NONE`: kino.pub's streams carry no
  /// captions, so picking it showed nothing. Both are left out.
  var subtitleOptions: [PlayerSubtitleTrack] {
    _ = selectionRevision
    guard let group = legibleGroup else { return [] }
    return group.options.enumerated()
      .filter { Self.isPickableSubtitle($0.element) }
      .map { PlayerSubtitleTrack(id: $0.offset, title: $0.element.displayName) }
  }

  /// Index of the shown subtitles; `nil` when they are off.
  var selectedSubtitle: Int? {
    _ = selectionRevision
    guard let group = legibleGroup, let item = player.currentItem,
          let option = item.currentMediaSelection.selectedMediaOption(in: group),
          Self.isPickableSubtitle(option) else { return nil }
    return group.options.firstIndex(of: option)
  }

  /// Not forced-only and not the closed-captions placeholder.
  static func isPickableSubtitle(_ option: AVMediaSelectionOption) -> Bool {
    !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) && option.mediaType != .closedCaption
  }

  /// Picked in our menu: plays it and remembers it for the title at once (the system's notification then finds it
  /// applied and writes nothing more).
  func selectAudio(_ index: Int) {
    guard let group = audibleGroup, group.options.indices.contains(index), let item = player.currentItem else { return }
    let option = group.options[index]
    item.select(option, in: group)
    if watchMode == .media { rememberAudio(option, in: group, titleId: Self.watchMetadata(of: playItem).id) }
    selectionRevision += 1
  }

  /// `nil` turns subtitles off (forced subtitles, if the stream has them, stay as AVKit would show them). Picked in
  /// our menu (⚙ or the Apple TV bar): the system's selection notification remembers it for the title, as a pick in
  /// AVKit's own button (`rememberMediaSelection`), so nothing is written here.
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
