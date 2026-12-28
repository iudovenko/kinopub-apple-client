//
//  UpNextProposal.swift
//  KinoPubPlayer
//
//  When the Apple TV player offers the system «Up Next» card (AVContentProposal) and what it says. The card comes at
//  the same moment as the countdown offer (the last `leadTime` seconds), only for a series episode with a next one.
//

import Foundation

public struct UpNextProposalInput: Equatable, Sendable {
  public var isEpisode: Bool
  public var hasNextEpisode: Bool
  /// The item's own duration once known.
  public var duration: TimeInterval?
  /// The countdown's lead time (`NextEpisodeCountdown.leadTime`).
  public var leadTime: TimeInterval
  public var isPictureInPictureActive: Bool
  /// The «end of episode» sleep timer: the person wants playback to stop there.
  public var sleepTimerBlocksAutoplay: Bool

  public init(isEpisode: Bool, hasNextEpisode: Bool, duration: TimeInterval?, leadTime: TimeInterval,
              isPictureInPictureActive: Bool = false, sleepTimerBlocksAutoplay: Bool = false) {
    self.isEpisode = isEpisode
    self.hasNextEpisode = hasNextEpisode
    self.duration = duration
    self.leadTime = leadTime
    self.isPictureInPictureActive = isPictureInPictureActive
    self.sleepTimerBlocksAutoplay = sleepTimerBlocksAutoplay
  }
}

public struct UpNextProposalPlan: Equatable, Sendable {
  /// Seconds into the item when the card comes up.
  public let transitionTime: TimeInterval
}

public enum UpNextProposalPolicy {
  /// nil: no card (a movie or trailer, the last episode, an unknown or too short duration — clips and broken
  /// durations get no countdown either —, Picture in Picture, or the sleep timer stopping at the end).
  public static func plan(_ input: UpNextProposalInput) -> UpNextProposalPlan? {
    guard input.isEpisode, input.hasNextEpisode, !input.isPictureInPictureActive, !input.sleepTimerBlocksAutoplay,
          input.leadTime > 0, let duration = input.duration, duration.isFinite,
          duration >= input.leadTime * 3 else { return nil }
    return UpNextProposalPlan(transitionTime: duration - input.leadTime)
  }

  /// «С2 · Э5 · Шторм»; without a name «С2 · Э5»; without a season the name, or `fallback` («Серия 5»).
  public static func title(episodeLabel: String?, name: String, fallback: String) -> String {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = [episodeLabel, name.isEmpty ? nil : name].compactMap { $0 }
    return parts.isEmpty ? fallback : parts.joined(separator: " · ")
  }
}
