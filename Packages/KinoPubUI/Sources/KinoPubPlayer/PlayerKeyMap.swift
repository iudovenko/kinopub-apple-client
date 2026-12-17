//
//  PlayerKeyMap.swift
//  KinoPubPlayer
//
//  Keyboard → player commands (docs/specs/mac.md §5). Pure logic, no UI framework: the Mac player window feeds it
//  key presses; the Apple TV remote can map its buttons to the same commands.
//

import Foundation

/// A key the player reacts to.
public enum PlayerKey: Equatable, Sendable {
  case space, left, right, up, down, escape
  /// A letter, matched case-insensitively.
  case character(Character)
}

public struct PlayerKeyModifiers: OptionSet, Sendable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }
  public static let shift = PlayerKeyModifiers(rawValue: 1 << 0)
  public static let command = PlayerKeyModifiers(rawValue: 1 << 1)
  public static let option = PlayerKeyModifiers(rawValue: 1 << 2)
  public static let control = PlayerKeyModifiers(rawValue: 1 << 3)
}

/// What the player does.
public enum PlayerCommand: Equatable, Sendable {
  case togglePlay
  /// Seconds, negative backwards.
  case seek(TimeInterval)
  /// Volume step, negative quieter.
  case volume(Float)
  case toggleFullScreen
  case exitFullScreen
  case togglePictureInPicture
  case toggleEpisodes
  case nextEpisode
  case previousEpisode
}

public enum PlayerKeyMap {
  public static let shortSeek: TimeInterval = 10
  public static let longSeek: TimeInterval = 30
  public static let volumeStep: Float = 0.1

  /// The command for a key press, or nil when the player leaves the key to the system (⌘W, ⌘Q…).
  public static func command(for key: PlayerKey, modifiers: PlayerKeyModifiers = []) -> PlayerCommand? {
    switch (key, modifiers) {
    case (.space, []): return .togglePlay
    case (.left, []): return .seek(-shortSeek)
    case (.right, []): return .seek(shortSeek)
    case (.left, .shift): return .seek(-longSeek)
    case (.right, .shift): return .seek(longSeek)
    case (.left, .command): return .previousEpisode
    case (.right, .command): return .nextEpisode
    case (.up, []): return .volume(volumeStep)
    case (.down, []): return .volume(-volumeStep)
    case (.escape, []): return .exitFullScreen
    case (.character(let c), let mods):
      switch (c.lowercased(), mods) {
      case ("f", []), ("f", [.control, .command]): return .toggleFullScreen
      case ("e", []): return .toggleEpisodes
      case ("p", [.option, .command]): return .togglePictureInPicture
      default: return nil
      }
    default: return nil
    }
  }
}
