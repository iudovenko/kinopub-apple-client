import Foundation

/// "Skip intro" without server markers: a button offered early in an episode that jumps ahead by a fixed amount,
/// or to the spot the user skipped to in a previous episode of the same show.
public struct IntroSkipPolicy: Equatable, Sendable {
  public var window: ClosedRange<TimeInterval>
  public var jump: TimeInterval
  /// Never jump closer than this to the end.
  public var endMargin: TimeInterval

  public init(window: ClosedRange<TimeInterval> = 5...180, jump: TimeInterval = 85, endMargin: TimeInterval = 30) {
    self.window = window
    self.jump = jump
    self.endMargin = endMargin
  }

  public func isOffered(position: TimeInterval, duration: TimeInterval?, isEpisode: Bool,
                        alreadySkipped: Bool, resumedFrom: TimeInterval?) -> Bool {
    guard isEpisode, !alreadySkipped, window.contains(position) else { return false }
    if let resumedFrom, resumedFrom > window.upperBound { return false }
    if let duration, duration < window.upperBound + endMargin { return false }
    return true
  }

  public func target(from position: TimeInterval, duration: TimeInterval?, remembered: TimeInterval?) -> TimeInterval {
    var target = position + jump
    if let remembered, window.contains(remembered) || remembered <= window.upperBound + jump {
      target = max(target, remembered)
    }
    if let duration { target = min(target, max(duration - endMargin, position)) }
    return target
  }
}

/// Where the user last skipped to, per show.
public struct IntroSkipMemory {
  private let defaults: UserDefaults
  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
  private func key(_ id: Int) -> String { "introSkip.target.\(id)" }

  public func rememberedTarget(forShow id: Int) -> TimeInterval? {
    let value = defaults.double(forKey: key(id))
    return value > 0 ? value : nil
  }

  public func remember(target: TimeInterval, forShow id: Int) {
    defaults.set(target, forKey: key(id))
  }
}
