//
//  ResumeReconciler.swift
//  KinoPubBackend
//
//  The player starts from the local journal at once; when the server's mark arrives later, this decides whether
//  to leave things alone or ask the user (the server may know a position from another device).
//

import Foundation

public enum ResumeDecision: Equatable, Sendable {
  /// Stay where we are.
  case keep
  /// The server is far ahead (probably another device): offer to continue there. Never a silent jump.
  case ask(server: TimeInterval)
}

public enum ResumeReconciler {
  /// Differences below this are noise (the server mark is written every few seconds).
  public static let noiseSeconds: TimeInterval = 60
  public static let noiseFraction: Double = 0.03
  /// The user already watched this long since the start: never touch the position.
  public static let settledSeconds: TimeInterval = 15
  /// Same meaning as `PlayerClosePolicy.finishedFraction` in KinoPubUI (which cannot be imported here).
  public static let finishedFraction: Double = 0.95

  /// - Parameters:
  ///   - local: the journal entry this playback started from (nil: it started without one).
  ///   - server: the position of the server mark, nil when unknown (offline, failed, no mark).
  ///   - serverFinished: the server says the item is watched (`status == 1`).
  ///   - serverLastSeen: when the title was last seen according to the history (only for recent titles).
  public static func decide(local: JournalEntry?, server: TimeInterval?, serverFinished: Bool = false,
                            serverLastSeen: Date? = nil, duration: TimeInterval?,
                            playedSinceStart: TimeInterval, userScrubbed: Bool) -> ResumeDecision {
    guard !userScrubbed, playedSinceStart < settledSeconds else { return .keep }
    guard let server, server.isFinite else { return .keep }
    let localSeconds = local?.seconds ?? 0
    let tolerance = max(noiseSeconds, (duration ?? 0) * noiseFraction)

    if serverFinished || isFinished(server, duration: duration) {
      // The server says it is watched; locally it is not (or it was started over): ask, never rewind silently.
      return local?.finished == true ? .keep : .ask(server: server)
    }
    if abs(server - localSeconds) < tolerance { return .keep }

    if let startedOver = local?.startedOverAt, server > localSeconds {
      // «Start over» is not known to the server yet unless it was seen after that moment.
      guard let seen = serverLastSeen, seen > startedOver else { return .keep }
      return .ask(server: server)
    }
    if server > localSeconds { return .ask(server: server) }
    // The server is behind us: our position is the newer one unless the title was restarted elsewhere.
    if local?.synced == false { return .keep }
    if let seen = serverLastSeen, let saved = local?.savedAt, seen > saved { return .ask(server: server) }
    return .keep
  }

  /// Where to start from the journal, or nil to start at the beginning / wait for the server.
  /// `resumeTime` applies the same rules as `ResumePolicy` (no tiny positions, no credits).
  public static func startPosition(local: JournalEntry?, duration: TimeInterval?,
                                   resumeTime: (TimeInterval?, TimeInterval?) -> TimeInterval?) -> TimeInterval? {
    guard let local, !local.finished else { return nil }
    return resumeTime(local.seconds, duration ?? local.duration)
  }

  private static func isFinished(_ position: TimeInterval, duration: TimeInterval?) -> Bool {
    guard let duration, duration.isFinite, duration > 0 else { return false }
    return position >= duration * finishedFraction
  }
}
