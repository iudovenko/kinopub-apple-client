//
//  TaskCoalescer.swift
//  KinoPubBackend
//

import Foundation

/// Hands every caller that asks for the same key the same running request, and can keep the answer for a short
/// time. On a slow server three screens asking for the same history would otherwise send it three times.
public actor TaskCoalescer<Key: Hashable, Value> {

  private struct Memo { let value: Value; let at: Date }

  private var memo: [Key: Memo] = [:]
  private var running: [Key: Task<Value, Error>] = [:]

  public init() {}

  /// `ttl` > 0 returns an answer younger than that without calling `work`. A caller that is cancelled does not
  /// cancel the shared request.
  public func value(for key: Key, ttl: TimeInterval = 0, now: Date = .now,
                    _ work: @escaping @Sendable () async throws -> Value) async throws -> Value {
    if ttl > 0, let saved = memo[key], now.timeIntervalSince(saved.at) < ttl { return saved.value }
    if let task = running[key] { return try await task.value }
    let task = Task { try await work() }
    running[key] = task
    defer { running[key] = nil }
    let result = try await task.value
    if ttl > 0 { memo[key] = Memo(value: result, at: .now) }
    return result
  }

  /// Forgets saved answers (all of them, or one key). A running request is left alone.
  public func invalidate(_ key: Key? = nil) {
    if let key { memo[key] = nil } else { memo.removeAll() }
  }
}
