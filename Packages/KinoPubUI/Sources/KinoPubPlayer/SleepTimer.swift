import Foundation

public enum SleepTimerOption: Hashable, Sendable {
  case minutes(Int)
  /// Stops after the current episode / movie instead of continuing with the next one.
  case endOfItem
}

/// Pure state of the sleep timer: the player asks it what to do on every tick.
public struct SleepTimerState: Equatable, Sendable {
  public private(set) var option: SleepTimerOption?
  public private(set) var deadline: Date?
  /// Real seconds per timer "minute"; tests and the DEBUG launch argument shrink it.
  public var secondsPerMinute: TimeInterval = 60
  public static let fadeDuration: TimeInterval = 10

  public init() {}

  public var isActive: Bool { option != nil }
  public var blocksAutoplay: Bool { option == .endOfItem }

  public mutating func set(_ option: SleepTimerOption?, now: Date) {
    self.option = option
    if case .minutes(let minutes) = option {
      deadline = now.addingTimeInterval(TimeInterval(minutes) * secondsPerMinute)
    } else {
      deadline = nil
    }
  }

  public mutating func clear() { set(nil, now: .distantPast) }

  public func remaining(now: Date) -> TimeInterval? {
    deadline.map { max($0.timeIntervalSince(now), 0) }
  }

  public func shouldFire(now: Date) -> Bool {
    guard let deadline else { return false }
    return now >= deadline
  }

  /// 1 → 0 over the last `fadeDuration` seconds; 1 when no countdown is running.
  public func fadeVolume(now: Date) -> Float {
    guard let remaining = remaining(now: now) else { return 1 }
    if remaining >= Self.fadeDuration { return 1 }
    return Float(max(remaining / Self.fadeDuration, 0))
  }
}
