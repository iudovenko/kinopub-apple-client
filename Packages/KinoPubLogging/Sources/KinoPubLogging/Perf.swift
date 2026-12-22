//
//  Perf.swift
//  KinoPubLogging
//

import Foundation
import OSLog

/// Signposts of the performance baseline (docs/specs/swiftui-review-round1.md, step 0.5): intervals
/// `home.firstShelves`, `shelf.load`, `title.open`, `player.open` and the event `downloads.regroup`. Always on: a
/// signpost costs next to nothing when nobody records.
public enum Perf {
  public static let subsystem = Bundle.main.bundleIdentifier ?? "com.iudovenko.kinopub"
  public static let category = "perf"
  public static let signposter = OSSignposter(subsystem: subsystem, category: category)
}
