//
//  SessionGate.swift
//  KinoPubBackend
//
//  Requests wait while the session's token is being refreshed. The app refreshes the token at every launch, and Home
//  asked for its shelves at the same moment with the old token: the server turned those down, and a shelf that ran
//  out of attempts first («Сейчас смотрят») showed «Сервер не отвечает» on every first start.
//

import Foundation

public actor SessionGate {
  private var closed: Bool
  private var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]
  /// Nobody waits longer than this, whatever the refresh does (a hung refresh must not hang the app).
  private let maxWait: TimeInterval

  /// `closed`: requests wait from the start (a stored token is about to be refreshed).
  public init(closed: Bool = false, maxWait: TimeInterval = 20) {
    self.closed = closed
    self.maxWait = maxWait
  }

  public var isClosed: Bool { closed }

  public func close() { closed = true }

  public func open() {
    closed = false
    let pending = waiters.values
    waiters.removeAll()
    pending.forEach { $0.resume() }
  }

  /// Returns at once when open; otherwise when opened or after `maxWait`.
  public func wait() async {
    guard closed else { return }
    let id = UUID()
    let limit = maxWait
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      waiters[id] = continuation
      Task { [weak self] in
        try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
        await self?.timeOut(id)
      }
    }
  }

  private func timeOut(_ id: UUID) {
    waiters.removeValue(forKey: id)?.resume()
  }
}
