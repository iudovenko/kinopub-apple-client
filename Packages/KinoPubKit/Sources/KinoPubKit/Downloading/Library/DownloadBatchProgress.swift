//
//  DownloadBatchProgress.swift
//  KinoPubKit
//

import Foundation

/// One progress for everything downloaded together: finished downloads leave the manager's list but still count, so the
/// line does not jump back when one of several episodes is done.
public struct DownloadBatchProgress {
  private var parts: [String: Double] = [:]

  public init() {}

  /// 0...1.
  public var fraction: Double { parts.isEmpty ? 0 : parts.values.reduce(0, +) / Double(parts.count) }

  /// Everything of the batch arrived (a cancelled download leaves it instead and does not count).
  public var isComplete: Bool { !parts.isEmpty && fraction >= 0.98 }

  /// `all`: progress of every unfinished download by id; `running`: those being transferred now.
  public mutating func update(all: [String: Double], running: Set<String>) {
    for (id, old) in parts where all[id] == nil {
      // Gone with everything fetched: finished. Otherwise it was cancelled.
      parts[id] = old >= 0.98 ? 1 : nil
    }
    for id in Set(parts.keys).union(running) {
      if let progress = all[id] { parts[id] = min(max(progress, 0), 1) }
    }
  }
}
