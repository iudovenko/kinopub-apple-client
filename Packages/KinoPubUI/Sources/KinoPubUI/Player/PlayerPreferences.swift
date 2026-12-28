//
//  PlayerPreferences.swift
//  KinoPubUI
//
//  Pure, Foundation-only player logic (selection memory, speed, resume and next-episode timing),
//  kept here so it can be unit tested without AVFoundation or the app target.
//

import Foundation
import KinoPubBackend

// MARK: - Audio / subtitle selection memory

/// A remembered audio track or subtitle choice. `isOff` means "subtitles explicitly turned off".
/// Version 1.2 stored only `language`, `name` (then the system's `displayName`, «Русский») and `isOff`: the other
/// fields are optional, so such a record still reads (as nil) and is rewritten on the next explicit pick.
public struct MediaSelectionChoice: Codable, Equatable, Sendable {
  public var language: String?
  /// The stream's own name of the track («02. Многоголосый (RUS)»).
  public var name: String?
  public var isOff: Bool
  /// Who voiced it («LostFilm», `author` in the API) and how («Многоголосый», `type`): the same in every episode,
  /// while the stream numbers its tracks anew in each.
  public var studio: String?
  public var studioId: Int?
  public var kind: String?
  public var kindId: Int?

  public init(language: String?, name: String?, isOff: Bool = false, studio: String? = nil, studioId: Int? = nil,
              kind: String? = nil, kindId: Int? = nil) {
    self.language = language
    self.name = name
    self.isOff = isOff
    self.studio = studio
    self.studioId = studioId
    self.kind = kind
    self.kindId = kindId
  }

  public static let off = MediaSelectionChoice(language: nil, name: nil, isOff: true)

  /// It knows who voiced the track: a choice without that must not replace it.
  public var hasStudio: Bool { studioId != nil || MediaSelectionMatcher.normalizedName(studio) != nil }
}

/// A media selection option as offered by the stream, reduced to the fields used for matching.
public struct MediaSelectionCandidate: Equatable, Sendable {
  public var language: String?
  public var name: String
  public var isForced: Bool
  public var studio: String?
  public var studioId: Int?
  public var kind: String?
  public var kindId: Int?

  public init(language: String?, name: String, isForced: Bool = false, studio: String? = nil, studioId: Int? = nil,
              kind: String? = nil, kindId: Int? = nil) {
    self.language = language
    self.name = name
    self.isForced = isForced
    self.studio = studio
    self.studioId = studioId
    self.kind = kind
    self.kindId = kindId
  }
}

public enum MediaSelectionMatcher {

  /// Index of the candidate that best matches a remembered choice, or `nil` when nothing fits (the caller then keeps
  /// the stream's own default). The studio and the kind compare by id when both sides have one, else by title.
  /// Every level but 5 needs the language to match:
  /// 1. studio + kind + name (stereo and 5.1 of one studio differ by name);
  /// 2. studio + kind; 3. studio;
  /// 4. name + language, 5. name alone: only when the name points to exactly one track (a stream that names its
  ///    tracks by language alone calls five dubs «Russian», and level 6 would never be reached);
  /// 6. kind + language (the studio is gone, «Многоголосый» is not);
  /// 7. language, never a forced track;
  /// 8. nil.
  public static func bestMatch(for choice: MediaSelectionChoice, in candidates: [MediaSelectionCandidate]) -> Int? {
    guard !choice.isOff, !candidates.isEmpty else { return nil }
    let name = normalizedName(choice.name)
    let language = primaryLanguage(choice.language)

    func nameMatches(_ candidate: MediaSelectionCandidate) -> Bool {
      guard let name else { return false }
      return normalizedName(candidate.name) == name
    }
    /// Both without a language (an original the stream did not tag) count as the same.
    func languageMatches(_ candidate: MediaSelectionCandidate) -> Bool {
      primaryLanguage(candidate.language) == language
    }
    func sameStudio(_ candidate: MediaSelectionCandidate) -> Bool {
      same(id: choice.studioId, title: choice.studio, as: candidate.studioId, candidate.studio) && languageMatches(candidate)
    }
    func sameKind(_ candidate: MediaSelectionCandidate) -> Bool {
      same(id: choice.kindId, title: choice.kind, as: candidate.kindId, candidate.kind) && languageMatches(candidate)
    }
    func unique(_ test: (MediaSelectionCandidate) -> Bool) -> Int? {
      let found = candidates.indices.filter { test(candidates[$0]) }
      return found.count == 1 ? found[0] : nil
    }

    if let index = candidates.firstIndex(where: { sameStudio($0) && sameKind($0) && nameMatches($0) }) { return index }
    if let index = candidates.firstIndex(where: { sameStudio($0) && sameKind($0) }) { return index }
    if let index = candidates.firstIndex(where: { sameStudio($0) }) { return index }
    if let index = unique({ nameMatches($0) && languageMatches($0) }) { return index }
    if let index = unique({ nameMatches($0) }) { return index }
    if let index = candidates.firstIndex(where: { sameKind($0) }) { return index }
    if language != nil, let index = candidates.firstIndex(where: { !$0.isForced && languageMatches($0) }) { return index }
    return nil
  }

  /// By id when both have one, else by title; nothing known on the choice's side matches nothing.
  static func same(id: Int?, title: String?, as otherId: Int?, _ otherTitle: String?) -> Bool {
    if let id, let otherId { return id == otherId }
    guard let title = normalizedName(title) else { return false }
    return normalizedName(otherTitle) == title
  }

  static func normalizedName(_ name: String?) -> String? {
    guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
    return trimmed.lowercased()
  }

  /// "ru-RU", "ru_RU" and "RU" all become "ru".
  static func primaryLanguage(_ tag: String?) -> String? {
    guard let tag = tag?.trimmingCharacters(in: .whitespacesAndNewlines), !tag.isEmpty else { return nil }
    let primary = tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? tag
    return primary.lowercased()
  }
}

/// When a track the player plays is written to the memory.
public enum MediaSelectionWritePolicy {
  /// `selected`: the option on now; `applied`: the one the player itself put on (the restored choice, a fallback of
  /// it, or the stream's default), both as indices in their group. Only another option is a person's pick: a fallback
  /// in an episode without the remembered studio must not replace the choice, nor must an automatic change of the
  /// other group (forced subtitles after a new dub). A track the API knows nothing about (an old download) does not
  /// replace a record that knows the studio.
  public static func shouldRemember(selected: Int?, applied: Int?, hasDescriptor: Bool, stored: MediaSelectionChoice?) -> Bool {
    guard selected != applied else { return false }
    if !hasDescriptor, stored?.hasStudio == true { return false }
    return true
  }
}

/// Audio and subtitle choice remembered for one title.
public struct TitleMediaSelection: Codable, Equatable, Sendable {
  public var audio: MediaSelectionChoice?
  public var subtitle: MediaSelectionChoice?

  public init(audio: MediaSelectionChoice? = nil, subtitle: MediaSelectionChoice? = nil) {
    self.audio = audio
    self.subtitle = subtitle
  }
}

/// Per-title (all episodes of a series share one entry) audio / subtitle memory in `UserDefaults`.
public struct MediaSelectionMemory {
  public static let keyPrefix = "player.mediaSelection."
  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  public func selection(forTitle titleId: Int) -> TitleMediaSelection {
    guard let data = defaults.data(forKey: Self.key(titleId)),
          let selection = try? JSONDecoder().decode(TitleMediaSelection.self, from: data) else {
      return TitleMediaSelection()
    }
    return selection
  }

  public func remember(audio: MediaSelectionChoice, forTitle titleId: Int) {
    var selection = selection(forTitle: titleId)
    selection.audio = audio
    store(selection, titleId: titleId)
  }

  public func remember(subtitle: MediaSelectionChoice, forTitle titleId: Int) {
    var selection = selection(forTitle: titleId)
    selection.subtitle = subtitle
    store(selection, titleId: titleId)
  }

  private func store(_ selection: TitleMediaSelection, titleId: Int) {
    guard let data = try? JSONEncoder().encode(selection) else { return }
    defaults.set(data, forKey: Self.key(titleId))
  }

  static func key(_ titleId: Int) -> String { keyPrefix + String(titleId) }
}

// MARK: - Playback speed

public enum PlaybackSpeedPreference {
  public static let defaultsKey = "player.playbackSpeed"
  /// Speeds offered in the player menu.
  public static let speeds: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2]

  /// The offered speed equal (within rounding) to `rate`, or `nil` for any other rate (e.g. 0 = paused).
  public static func normalized(_ rate: Float) -> Float? {
    speeds.first { abs($0 - rate) < 0.01 }
  }

  public static func load(from defaults: UserDefaults = .standard) -> Float {
    guard defaults.object(forKey: defaultsKey) != nil else { return 1 }
    return normalized(defaults.float(forKey: defaultsKey)) ?? 1
  }

  /// Stores `rate` if it is one of the offered speeds; returns whether it was stored.
  @discardableResult
  public static func save(_ rate: Float, to defaults: UserDefaults = .standard) -> Bool {
    guard let speed = normalized(rate) else { return false }
    defaults.set(speed, forKey: defaultsKey)
    return true
  }
}

// MARK: - Resume

public enum ResumePolicy {
  /// Positions closer than this to the start are not worth resuming.
  public static let minimumPosition: TimeInterval = 10
  /// Positions in the last part of the video (credits) start over instead.
  public static let endMargin: TimeInterval = 30
  public static let endFraction: Double = WatchedThreshold.episodeFraction

  /// Where to resume from, or `nil` to start at the beginning. `duration` may be unknown (nil / 0 / NaN).
  /// A movie in its last 10 % (`WatchedThreshold`) is watched: it starts over.
  public static func resumeTime(saved: TimeInterval?, duration: TimeInterval?, isMovie: Bool = false) -> TimeInterval? {
    guard let saved, saved.isFinite, saved >= minimumPosition else { return nil }
    if let duration, duration.isFinite, duration > 0 {
      if saved >= duration - endMargin || WatchedThreshold.isWatched(position: saved, duration: duration, isMovie: isMovie) {
        return nil
      }
    }
    return saved
  }
}

// MARK: - Where playback starts

/// How the player was asked to start an item.
public enum PlaybackStart: Equatable, Sendable {
  /// «Продолжить»: from the saved position (and «С начала» is offered).
  case resume
  /// Any other start (an episode card, «Случайная серия», the next episode, the episodes panel): from 0:00, with
  /// «Продолжить с X» offered for a few seconds when the episode has a position worth resuming.
  case beginning
  /// «Смотреть с начала»: from 0:00, nothing offered.
  case startOver
}

/// The «Продолжить с X» offer of a start from the beginning.
public enum ResumeOfferPolicy {
  /// Seconds of playback the offer stays for (VoiceOver users get longer to reach it).
  public static let window: TimeInterval = 8
  public static let voiceOverWindow: TimeInterval = 20
  /// The offer goes once the playhead is this close to the saved position: there is nothing left to skip.
  public static let margin: TimeInterval = 10

  /// The position to offer, or `nil`: none saved, too early, in the credits (`ResumePolicy`), or already reached.
  public static func offer(saved: TimeInterval?, duration: TimeInterval?, position: TimeInterval,
                           isMovie: Bool = false) -> TimeInterval? {
    guard let time = ResumePolicy.resumeTime(saved: saved, duration: duration, isMovie: isMovie) else { return nil }
    if position.isFinite, position >= time - margin { return nil }
    return time
  }

  /// `true` once the offer has been on screen for `window` seconds of playback (pauses do not count) or the
  /// playhead got near the offered position.
  public static func isOver(offer: TimeInterval, shownAt: TimeInterval, position: TimeInterval,
                            window: TimeInterval = window) -> Bool {
    position - shownAt >= window || position >= offer - margin
  }
}

// MARK: - Closing the player

/// What the player stores when it is closed.
public enum PlayerClosePolicy {
  /// Closing an episode past this fraction counts as having watched it (a movie: `WatchedThreshold.movieFraction`).
  public static let finishedFraction: Double = WatchedThreshold.episodeFraction
  /// Earlier positions are not stored on close (an accidental open must not overwrite a real position).
  public static let minimumSavedPosition: TimeInterval = 60

  /// `true` when closing counts as having watched the item to its end: the "next episode" countdown is on screen
  /// or the playhead is in the last 5 % (a movie: the last 10 %, its credits).
  public static func isFinished(position: TimeInterval, duration: TimeInterval?, countdownVisible: Bool,
                                isMovie: Bool = false) -> Bool {
    if countdownVisible { return true }
    return WatchedThreshold.isWatched(position: position, duration: duration, isMovie: isMovie)
  }

  /// Whether `position` is stored on close. After "start over" every position is stored, 0 included,
  /// so the server forgets the old one.
  public static func shouldSavePosition(_ position: TimeInterval, startedOver: Bool) -> Bool {
    guard position.isFinite, position >= 0 else { return false }
    return startedOver || position > minimumSavedPosition
  }
}

// MARK: - Skipping to the next episode

/// The «Следующая серия» button in the player: skipping near the end (or after it, or while the countdown is up)
/// counts the current episode as watched, like the countdown card; skipping mid-episode only stores its position.
public enum EpisodeSkipPolicy {
  public static func marksFinished(position: TimeInterval, duration: TimeInterval?, countdownVisible: Bool,
                                   ended: Bool) -> Bool {
    ended || PlayerClosePolicy.isFinished(position: position, duration: duration, countdownVisible: countdownVisible)
  }

  /// A second tap within this time after a skip is ignored: the next-of-next is already resolved by then, so it
  /// would skip two episodes.
  public static let repeatGuard: TimeInterval = 1
}

// MARK: - Next episode card

/// When the "next episode" card is visible: during the last `leadTime` seconds of an episode.
public struct NextEpisodeCountdown: Equatable, Sendable {
  public static let defaultLeadTime: TimeInterval = 25
  public let leadTime: TimeInterval

  public init(leadTime: TimeInterval = NextEpisodeCountdown.defaultLeadTime) {
    self.leadTime = leadTime
  }

  /// Seconds left until the end while the card should be shown, otherwise `nil`.
  /// Videos shorter than three lead times (clips, broken durations) never show the card.
  public func remaining(currentTime: TimeInterval, duration: TimeInterval) -> TimeInterval? {
    guard currentTime.isFinite, duration.isFinite, currentTime >= 0, duration >= leadTime * 3 else { return nil }
    let remaining = duration - currentTime
    guard remaining <= leadTime else { return nil }
    return max(0, remaining)
  }

  /// Fraction of the countdown ring still filled (1 when the card appears, 0 at the end).
  public func progress(remaining: TimeInterval) -> Double {
    guard leadTime > 0 else { return 0 }
    return min(1, max(0, remaining / leadTime))
  }

  /// A dismissed card comes back only after the user seeks clearly out of the window.
  public func shouldRearm(currentTime: TimeInterval, duration: TimeInterval) -> Bool {
    guard currentTime.isFinite, duration.isFinite else { return false }
    return duration - currentTime > leadTime + 5
  }
}
