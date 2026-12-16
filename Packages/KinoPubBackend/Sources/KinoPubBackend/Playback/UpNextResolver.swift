//
//  UpNextResolver.swift
//
//  Picks what a title page's primary "Watch / Resume" button should play.
//

import Foundation

public enum UpNextResolver {

  public enum Kind: Equatable {
    /// Nothing started yet (or everything watched): play from the beginning.
    case start
    /// Left in the middle: continue it.
    case resume
    /// The episode after the furthest watched one (or the first gap once the end is reached).
    case next
  }

  /// Watch mark of one episode, in playback order.
  public struct Mark: Equatable {
    public let isWatched: Bool
    public let inProgress: Bool

    public init(isWatched: Bool, inProgress: Bool) {
      self.isWatched = isWatched
      self.inProgress = inProgress
    }
  }

  /// - Parameter marks: every episode in playback order (across seasons).
  /// - Returns: index of the episode to play and how to label it; nil when there are no episodes.
  public static func resolve(_ marks: [Mark]) -> (index: Int, kind: Kind)? {
    guard !marks.isEmpty else { return nil }
    guard let furthest = marks.lastIndex(where: { $0.isWatched || $0.inProgress }) else {
      return (0, .start)
    }
    if marks[furthest].inProgress { return (furthest, .resume) }
    if furthest + 1 < marks.count { return (furthest + 1, .next) }
    // The last episode is watched: an episode left in the middle comes first (the history's «Продолжить»
    // points there too), then the first one still missing (watched out of order / skipped).
    if let started = marks.lastIndex(where: { $0.inProgress && !$0.isWatched }) {
      return (started, .resume)
    }
    if let gap = marks.firstIndex(where: { !$0.isWatched }) {
      return (gap, marks[gap].inProgress ? .resume : .next)
    }
    return (0, .start)
  }
}
