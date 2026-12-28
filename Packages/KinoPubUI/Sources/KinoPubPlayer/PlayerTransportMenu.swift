//
//  PlayerTransportMenu.swift
//  KinoPubPlayer
//
//  What the player offers in its menus and prompts, as plain data (docs/specs/tvos.md §1.5). The Apple TV transport
//  bar draws it with UIMenu / UIAction, one level deep (AVKit does not nest menus there); other players may adopt it.
//  Titles are semantic, so the rules are tested without a locale.
//

import Foundation

/// A dub or the original of the current stream.
public struct PlayerAudioTrack: Identifiable, Equatable, Sendable {
  /// Index in the stream's selection group.
  public let id: Int
  /// «LostFilm · Многоголосый».
  public let title: String
  /// «Русский»: the heading it stands under.
  public let language: String

  public init(id: Int, title: String, language: String) {
    self.id = id
    self.title = title
    self.language = language
  }
}

/// Subtitles a person can pick (forced-only tracks are left out: they are what «off» shows).
public struct PlayerSubtitleTrack: Identifiable, Equatable, Sendable {
  /// Index in the stream's selection group.
  public let id: Int
  /// The stream's name for them («Русские»).
  public let title: String

  public init(id: Int, title: String) {
    self.id = id
    self.title = title
  }
}

/// The player's state the menus are built from. No running counters (seconds left), so equal states give equal
/// menus and the transport bar is not rebuilt on every tick.
public struct PlayerMenuInput: Equatable, Sendable {
  public var qualities: [String]
  public var selectedQuality: String?
  public var speeds: [Float]
  public var speed: Float
  /// The player shows no speed control of its own (the system one covers it otherwise).
  public var includesSpeed: Bool
  public var sleepTimer: SleepTimerOption?
  public var isEpisode: Bool
  public var hasEpisodes: Bool
  public var hasNextEpisode: Bool
  public var autoplayNext: Bool
  /// Names and the pick only (no AVFoundation objects), so a late restore rebuilds the bar only when they change.
  public var audioTracks: [PlayerAudioTrack]
  public var selectedAudio: Int?
  public var subtitleTracks: [PlayerSubtitleTrack]
  /// nil: off.
  public var selectedSubtitle: Int?

  public init(qualities: [String] = [], selectedQuality: String? = nil, speeds: [Float] = [], speed: Float = 1,
              includesSpeed: Bool = false, sleepTimer: SleepTimerOption? = nil, isEpisode: Bool = false,
              hasEpisodes: Bool = false, hasNextEpisode: Bool = false, autoplayNext: Bool = true,
              audioTracks: [PlayerAudioTrack] = [], selectedAudio: Int? = nil,
              subtitleTracks: [PlayerSubtitleTrack] = [], selectedSubtitle: Int? = nil) {
    self.qualities = qualities
    self.selectedQuality = selectedQuality
    self.speeds = speeds
    self.speed = speed
    self.includesSpeed = includesSpeed
    self.sleepTimer = sleepTimer
    self.isEpisode = isEpisode
    self.hasEpisodes = hasEpisodes
    self.hasNextEpisode = hasNextEpisode
    self.autoplayNext = autoplayNext
    self.audioTracks = audioTracks
    self.selectedAudio = selectedAudio
    self.subtitleTracks = subtitleTracks
    self.selectedSubtitle = selectedSubtitle
  }
}

public enum PlayerMenuAction: Hashable, Sendable {
  /// nil: automatic.
  case quality(String?)
  case speed(Float)
  /// nil: off.
  case sleepTimer(SleepTimerOption?)
  case showEpisodes
  case nextEpisode
  case autoplay(Bool)
  /// Index of the track in the stream's group.
  case audio(Int)
  /// Index of the subtitles in the stream's group; nil: off.
  case subtitle(Int?)
}

public enum PlayerMenuTitle: Hashable, Sendable {
  case quality, speed, sleepTimer, episodes
  case qualityAuto, qualityLabel(String)
  case speedValue(Float)
  case sleepMinutes(Int), sleepEndEpisode, sleepEndMovie, sleepOff
  case allEpisodes, nextEpisode, autoplay
  case audio, audioTrack(String)
  case subtitles, subtitlesOff, subtitleTrack(String)
}

public struct PlayerMenuItem: Equatable, Sendable, Identifiable {
  public var id: PlayerMenuAction { action }
  public let title: PlayerMenuTitle
  public let isChecked: Bool
  public let isDestructive: Bool
  public let action: PlayerMenuAction
  /// The heading it stands under; items of one heading follow each other.
  public var section: PlayerMenuSection? = nil
}

public enum PlayerMenuSection: Hashable, Sendable {
  /// «Русский».
  case language(String)
}

/// One menu of the transport bar; it holds items only.
public struct PlayerMenuGroup: Equatable, Sendable {
  public enum Kind: Hashable, Sendable { case audio, subtitles, quality, speed, sleepTimer, episodes }
  public let kind: Kind
  public let title: PlayerMenuTitle
  /// Something in it is on (a running sleep timer).
  public let isActive: Bool
  public let items: [PlayerMenuItem]
}

public enum PlayerTransportMenu {
  public static let sleepMinutes = [10, 15, 20, 30, 60]

  public static func groups(for input: PlayerMenuInput) -> [PlayerMenuGroup] {
    var groups: [PlayerMenuGroup] = []
    if input.audioTracks.count > 1 { groups.append(audioGroup(input)) }
    // Off first, then the tracks in the stream's order; one track is already a choice (on or off).
    if !input.subtitleTracks.isEmpty {
      let items = [item(.subtitlesOff, checked: input.selectedSubtitle == nil, .subtitle(nil))]
        + input.subtitleTracks.map { item(.subtitleTrack($0.title), checked: input.selectedSubtitle == $0.id, .subtitle($0.id)) }
      groups.append(PlayerMenuGroup(kind: .subtitles, title: .subtitles, isActive: false, items: items))
    }
    if !input.qualities.isEmpty {
      let items = [item(.qualityAuto, checked: input.selectedQuality == nil, .quality(nil))]
        + input.qualities.map { item(.qualityLabel($0), checked: input.selectedQuality == $0, .quality($0)) }
      groups.append(PlayerMenuGroup(kind: .quality, title: .quality, isActive: false, items: items))
    }
    if input.includesSpeed, !input.speeds.isEmpty {
      let items = input.speeds.map { item(.speedValue($0), checked: $0 == input.speed, .speed($0)) }
      groups.append(PlayerMenuGroup(kind: .speed, title: .speed, isActive: false, items: items))
    }
    var sleep = sleepMinutes.map { item(.sleepMinutes($0), checked: input.sleepTimer == .minutes($0), .sleepTimer(.minutes($0))) }
    sleep.append(item(input.isEpisode ? .sleepEndEpisode : .sleepEndMovie, checked: input.sleepTimer == .endOfItem,
                      .sleepTimer(.endOfItem)))
    if input.sleepTimer != nil {
      sleep.append(PlayerMenuItem(title: .sleepOff, isChecked: false, isDestructive: true, action: .sleepTimer(nil)))
    }
    groups.append(PlayerMenuGroup(kind: .sleepTimer, title: .sleepTimer, isActive: input.sleepTimer != nil, items: sleep))
    if input.hasEpisodes {
      var items = [item(.allEpisodes, checked: false, .showEpisodes)]
      if input.hasNextEpisode { items.append(item(.nextEpisode, checked: false, .nextEpisode)) }
      items.append(item(.autoplay, checked: input.autoplayNext, .autoplay(!input.autoplayNext)))
      groups.append(PlayerMenuGroup(kind: .episodes, title: .episodes, isActive: false, items: items))
    }
    return groups
  }

  /// The tracks under their languages, in the stream's order; one language needs no heading.
  private static func audioGroup(_ input: PlayerMenuInput) -> PlayerMenuGroup {
    var languages: [String] = []
    for track in input.audioTracks where !languages.contains(track.language) { languages.append(track.language) }
    let items = languages.flatMap { language in
      input.audioTracks.filter { $0.language == language }.map { track in
        var item = item(.audioTrack(track.title), checked: input.selectedAudio == track.id, .audio(track.id))
        item.section = languages.count > 1 ? .language(language) : nil
        return item
      }
    }
    return PlayerMenuGroup(kind: .audio, title: .audio, isActive: false, items: items)
  }

  private static func item(_ title: PlayerMenuTitle, checked: Bool, _ action: PlayerMenuAction) -> PlayerMenuItem {
    PlayerMenuItem(title: title, isChecked: checked, isDestructive: false, action: action)
  }
}

/// The player's state behind its one-off prompts.
public struct PlayerPromptInput: Equatable, Sendable {
  public var resumedFrom: TimeInterval?
  /// «Продолжить с X» of a start from the beginning.
  public var resumeOffer: TimeInterval?
  public var hasNextOffer: Bool
  public var playbackEnded: Bool
  public var hasNextEpisode: Bool
  public var isPictureInPictureActive: Bool

  public init(resumedFrom: TimeInterval? = nil, hasNextOffer: Bool = false, playbackEnded: Bool = false,
              hasNextEpisode: Bool = false, isPictureInPictureActive: Bool = false, resumeOffer: TimeInterval? = nil) {
    self.resumedFrom = resumedFrom
    self.resumeOffer = resumeOffer
    self.hasNextOffer = hasNextOffer
    self.playbackEnded = playbackEnded
    self.hasNextEpisode = hasNextEpisode
    self.isPictureInPictureActive = isPictureInPictureActive
  }
}

/// At most one prompt at a time: the end card, then the next-episode offer, then «Продолжить с X», then
/// «Начать сначала?».
public enum PlayerPrompt: Equatable, Sendable {
  case endCard(canPlayNext: Bool)
  case nextEpisode
  case resumeOffer(TimeInterval)
  case startOver
}

public enum PlayerPrompts {
  public static func current(_ input: PlayerPromptInput) -> PlayerPrompt? {
    if input.playbackEnded, !input.isPictureInPictureActive { return .endCard(canPlayNext: input.hasNextEpisode) }
    if input.hasNextOffer { return .nextEpisode }
    if let offer = input.resumeOffer, !input.isPictureInPictureActive { return .resumeOffer(offer) }
    if input.resumedFrom != nil { return .startOver }
    return nil
  }
}
