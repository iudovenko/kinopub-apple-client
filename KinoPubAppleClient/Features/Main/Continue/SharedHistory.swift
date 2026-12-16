//
//  SharedHistory.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend

/// The first page of the watch history, fetched once for «Продолжить», «Новые серии» and the recommendations (the
/// server needs about ten seconds for it on a bad day). Callers asking at the same time share one request, and the
/// answer is reused for a minute. `fresh` skips the saved answer (pull to refresh, the player just closed).
enum SharedHistory {
  private static let coalescer = TaskCoalescer<Int, [HistoryEntry]>()
  static let lifetime: TimeInterval = 60
  /// Rows per page (the server's default for this app).
  static let pageSize = 40

  static func fetch(content: VideoContentService, fresh: Bool = false) async throws -> [HistoryEntry] {
    if fresh { await coalescer.invalidate() }
    // The screens waiting for it are user-facing whoever asked first: never run it as background work.
    return try await coalescer.value(for: 1, ttl: lifetime) {
      try await RequestPriority.$current.withValue(.userInitiated) { try await content.fetchHistory() }
    }
  }

  /// The second page (rows are per episode: one binge fills the first page), shared the same way. Empty when the
  /// first page was not full.
  static func fetchSecondPage(content: VideoContentService, firstPage: [HistoryEntry]) async throws -> [HistoryEntry] {
    guard firstPage.count >= pageSize else { return [] }
    return try await coalescer.value(for: 2, ttl: lifetime) {
      try await content.fetchHistory(page: 2, perPage: pageSize)
    }
  }

  /// Signed out or the account changed: nothing may leak to the next login.
  static func forget() async { await coalescer.invalidate() }
}
