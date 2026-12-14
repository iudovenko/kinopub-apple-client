//
//  ServerHealth.swift
//  KinoPubBackend
//

import Foundation

/// A rolling picture of how the backend is doing, from the requests the app makes anyway.
public actor ServerHealth {

  public enum Status: Sendable, Equatable { case ok, slow, sick }

  private struct Sample { let at: Date; let duration: TimeInterval; let failed: Bool }

  private var samples: [Sample] = []
  private let window: Int
  /// Consecutive failures (5xx, timeouts, lost connection) that make the server «sick».
  private let sickAfter: Int
  /// How long background work stays quiet after the last failure of a sick server.
  private let quietFor: TimeInterval
  private let slowMedian: TimeInterval

  public init(window: Int = 20, sickAfter: Int = 3, quietFor: TimeInterval = 45, slowMedian: TimeInterval = 4) {
    self.window = window; self.sickAfter = sickAfter; self.quietFor = quietFor; self.slowMedian = slowMedian
  }

  public func record(duration: TimeInterval, failed: Bool, now: Date = .now) {
    samples.append(Sample(at: now, duration: duration, failed: failed))
    if samples.count > window { samples.removeFirst(samples.count - window) }
  }

  public func status(now: Date = .now) -> Status {
    guard let last = samples.last else { return .ok }
    let trailingFailures = samples.reversed().prefix { $0.failed }.count
    if trailingFailures >= sickAfter, now.timeIntervalSince(last.at) < quietFor { return .sick }
    let ok = samples.filter { !$0.failed }.map(\.duration).sorted()
    if ok.count >= 3, ok[ok.count / 2] > slowMedian { return .slow }
    return .ok
  }

  /// Background work does not start while the server is sick; a user-initiated request always may (and, when it
  /// succeeds, ends the quiet period).
  public func allowsBackground(now: Date = .now) -> Bool { status(now: now) != .sick }

  public func reset() { samples.removeAll() }
}
