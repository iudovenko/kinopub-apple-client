import Foundation

public enum SeekZone: Sendable, Equatable { case back, center, forward }

public enum PlayerGestureLayout {
  /// Thirds of the width: left seeks back, right forward, the middle stays with the system controls.
  public static func zone(x: Double, width: Double) -> SeekZone {
    guard width > 0 else { return .center }
    let fraction = x / width
    if fraction < 1.0 / 3 { return .back }
    if fraction > 2.0 / 3 { return .forward }
    return .center
  }
}

/// A run of double taps in one direction adds up: 10, 20, 30 ... and resets after a pause or a change of side.
public struct SeekAccumulator: Sendable {
  public var step: TimeInterval
  public var resetAfter: TimeInterval
  private var zone: SeekZone?
  private var total: TimeInterval = 0
  private var last: Date = .distantPast

  public init(step: TimeInterval = 10, resetAfter: TimeInterval = 0.8) {
    self.step = step
    self.resetAfter = resetAfter
  }

  /// Returns the signed accumulated shift shown in the HUD; 0 for the center zone.
  public mutating func register(_ zone: SeekZone, now: Date) -> TimeInterval {
    guard zone != .center else { return 0 }
    if self.zone != zone || now.timeIntervalSince(last) > resetAfter { total = 0 }
    self.zone = zone
    last = now
    total += step
    return zone == .back ? -total : total
  }
}

public enum SeekClamp {
  public static func target(_ position: TimeInterval, delta: TimeInterval, duration: TimeInterval?) -> TimeInterval {
    var value = max(position + delta, 0)
    if let duration, duration.isFinite, duration > 0 { value = min(value, duration) }
    return value
  }
}

/// Keeps the temporary 2x of a long press out of the saved playback speed.
public struct SpeedBoostGuard: Equatable, Sendable {
  public private(set) var isBoosting = false
  public private(set) var restoreRate: Float = 1
  public static let boostRate: Float = 2

  public init() {}

  public mutating func begin(currentRate: Float) {
    guard !isBoosting else { return }
    restoreRate = currentRate == 0 ? 1 : currentRate
    isBoosting = true
  }

  public mutating func end() -> Float {
    isBoosting = false
    return restoreRate
  }

  /// Rate changes made while boosting must not be stored as the user's speed.
  public func shouldPersist(rate: Float) -> Bool { !isBoosting }
}
