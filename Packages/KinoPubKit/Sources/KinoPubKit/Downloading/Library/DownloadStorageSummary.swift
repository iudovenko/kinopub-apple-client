//
//  DownloadStorageSummary.swift
//
//  "KinoPub uses X · Y free on the device" plus the shares for the storage bar.
//

import Foundation

public struct DownloadStorageSummary: Equatable, Sendable {
  /// Bytes used by the downloads (finished + the parts of the unfinished ones).
  public var appBytes: Int64
  /// Free space usable for important data (`volumeAvailableCapacityForImportantUsage`); `nil` when unknown.
  public var availableBytes: Int64?
  /// Size of the volume; `nil` when unknown.
  public var totalBytes: Int64?

  public init(appBytes: Int64, availableBytes: Int64?, totalBytes: Int64?) {
    self.appBytes = appBytes
    self.availableBytes = availableBytes
    self.totalBytes = totalBytes
  }

  /// Share of the volume used by the downloads (0...1); `nil` when the volume size is unknown.
  public var appFraction: Double? {
    guard let totalBytes, totalBytes > 0 else { return nil }
    return Self.clamp(Double(max(appBytes, 0)) / Double(totalBytes))
  }

  /// Share used by everything else (0...1, never overlapping `appFraction`).
  public var otherFraction: Double? {
    guard let totalBytes, totalBytes > 0, let availableBytes, let appFraction else { return nil }
    let used = Double(max(totalBytes - max(availableBytes, 0), 0)) / Double(totalBytes)
    return Self.clamp(min(used - appFraction, 1 - appFraction))
  }

  /// Free space is short: less than 2 GB or 5% of the volume.
  public var isLowOnSpace: Bool {
    guard let availableBytes else { return false }
    let fivePercent = (totalBytes ?? 0) / 20
    return availableBytes < max(2_000_000_000, fivePercent)
  }

  private static func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }

  /// Free / total space of the volume holding `url`.
  public static func volumeCapacity(at url: URL) -> (available: Int64?, total: Int64?) {
#if os(tvOS)
    // No downloads on a TV; the plain free space is enough for anything that asks.
    let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey])
    return (values?.volumeAvailableCapacity.map(Int64.init), values?.volumeTotalCapacity.map(Int64.init))
#else
    let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey,
                                                   .volumeTotalCapacityKey])
    return (values?.volumeAvailableCapacityForImportantUsage, values?.volumeTotalCapacity.map(Int64.init))
#endif
  }
}
