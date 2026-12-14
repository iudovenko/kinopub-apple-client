//
//  BackgroundGate.swift
//  KinoPubBackend
//

import Foundation

/// At most `limit` background requests at a time: the backend answers bursts with 502/504 and user requests need
/// room. User-initiated requests never pass through here.
public actor BackgroundGate {
  private let limit: Int
  private var running = 0
  private var waiting: [CheckedContinuation<Void, Never>] = []

  public init(limit: Int = 2) { self.limit = limit }

  public func run<T: Sendable>(_ work: @Sendable () async throws -> T) async rethrows -> T {
    await acquire()
    defer { release() }
    return try await work()
  }

  private func acquire() async {
    if running < limit { running += 1; return }
    await withCheckedContinuation { waiting.append($0) }
  }

  private func release() {
    if waiting.isEmpty { running -= 1 } else { waiting.removeFirst().resume() }
  }
}
