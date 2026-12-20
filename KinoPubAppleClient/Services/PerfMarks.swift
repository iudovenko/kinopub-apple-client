//
//  PerfMarks.swift
//  KinoPubAppleClient
//

import Foundation
import OSLog
import KinoPubLogging

/// `home.firstShelves`: from the app context's creation (the first thing the app builds) to the first Home shelf on
/// screen, once per launch (docs/specs/swiftui-review-round1.md, step 0.5). Called on the main thread only.
enum FirstShelvesMark {
  nonisolated(unsafe) private static var state: OSSignpostIntervalState?
  nonisolated(unsafe) private static var done = false

  static func begin() {
    guard state == nil, !done else { return }
    state = Perf.signposter.beginInterval("home.firstShelves", id: Perf.signposter.makeSignpostID())
  }

  static func end() {
    guard let state, !done else { return }
    done = true
    self.state = nil
    Perf.signposter.endInterval("home.firstShelves", state)
  }
}
