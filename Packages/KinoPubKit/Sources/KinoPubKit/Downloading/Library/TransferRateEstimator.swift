//
//  TransferRateEstimator.swift
//
//  Download speed and time left, from the bytes observed over a sliding window.
//

import Foundation

/// Speed over the last `window` seconds. Samples arrive when segments finish (bursty with parallel transfers),
/// so the rate spans several of them. Values are only reported once enough time was observed.
public struct TransferRateEstimator: Equatable {
  struct Sample: Equatable {
    let time: Date
    let bytes: Int64
  }

  /// Samples older than this (relative to the newest) are dropped.
  public var window: TimeInterval
  /// Nothing is reported before the samples span at least this long.
  public var minimumSpan: TimeInterval
  private(set) var samples: [Sample] = []

  public init(window: TimeInterval = 30, minimumSpan: TimeInterval = 8) {
    self.window = window
    self.minimumSpan = minimumSpan
  }

  /// Records the total of bytes received so far. A total that went down (files dropped) restarts the estimate.
  public mutating func record(totalBytes: Int64, at time: Date) {
    if let last = samples.last, totalBytes < last.bytes || time < last.time { samples.removeAll() }
    samples.append(Sample(time: time, bytes: totalBytes))
    // Keep one sample just outside the window so the span stays close to `window`.
    while samples.count > 2, time.timeIntervalSince(samples[1].time) >= window {
      samples.removeFirst()
    }
  }

  public mutating func reset() {
    samples.removeAll()
  }

  /// Bytes per second, or `nil` while there is too little data.
  public var bytesPerSecond: Double? {
    guard let first = samples.first, let last = samples.last else { return nil }
    let span = last.time.timeIntervalSince(first.time)
    guard span >= minimumSpan, span > 0 else { return nil }
    return Double(last.bytes - first.bytes) / span
  }

  /// Seconds until `remainingBytes` arrive at the current rate; `nil` when unknown (or nothing is moving).
  public func timeRemaining(forRemainingBytes remainingBytes: Int64) -> TimeInterval? {
    guard let rate = bytesPerSecond, rate > 0, remainingBytes > 0 else { return nil }
    return Double(remainingBytes) / rate
  }

  /// Whole minutes for display, rounded up (anything left is at least one minute).
  public static func displayMinutes(_ seconds: TimeInterval) -> Int {
    max(1, Int((seconds / 60).rounded(.up)))
  }
}
