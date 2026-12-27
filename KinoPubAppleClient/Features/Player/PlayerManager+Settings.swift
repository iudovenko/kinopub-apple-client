//
//  PlayerManager+Settings.swift
//  KinoPubAppleClient
//
//  What the single settings menu of the player reads and sets: audio tracks, subtitles and speed.
//

import Foundation
import AVFoundation
import KinoPubUI

/// An audio track or subtitles of the current stream, as the settings menu lists it.
struct PlayerTrackOption: Identifiable, Equatable {
  /// Index in its selection group.
  let id: Int
  let name: String
}

extension PlayerManager {
  /// Audio tracks of the current stream.
  var audioOptions: [PlayerTrackOption] {
    _ = selectionRevision
    guard let group = audibleGroup else { return [] }
    let names = audioNames.count == group.options.count ? audioNames : group.options.map(\.displayName)
    return names.enumerated().map { PlayerTrackOption(id: $0.offset, name: $0.element) }
  }

  /// Index of the audio track playing now.
  var selectedAudio: Int? {
    _ = selectionRevision
    guard let group = audibleGroup, let item = player.currentItem,
          let option = item.currentMediaSelection.selectedMediaOption(in: group) else { return nil }
    return group.options.firstIndex(of: option)
  }

  /// Subtitles a person can pick (forced-only tracks are what «off» shows, so they are left out).
  var subtitleOptions: [PlayerTrackOption] {
    _ = selectionRevision
    guard let group = legibleGroup else { return [] }
    return group.options.enumerated()
      .filter { !$0.element.hasMediaCharacteristic(.containsOnlyForcedSubtitles) }
      .map { PlayerTrackOption(id: $0.offset, name: $0.element.displayName) }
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
