//
//  UnauthorizedStreak.swift
//  KinoPubBackend
//
//  Counts 401 answers in a row. A single stray 401 happens (the client retries it); several different calls turned
//  down with no success in between mean the session itself is gone, and the app must check it once instead of
//  showing «Сервер не отвечает» on every shelf.
//

import Foundation

public actor UnauthorizedStreak {
  private let threshold: Int
  private var count = 0
  private var fired = false
  private var handler: (@Sendable () -> Void)?

  public init(threshold: Int = 3) {
    self.threshold = threshold
  }

  public func setHandler(_ handler: (@Sendable () -> Void)?) {
    self.handler = handler
  }

  /// The status of one answer (not of the token calls). Fires once per streak; a success or `reset()` re-arms it.
  public func record(status: Int?) {
    guard let status else { return }
    if status == 401 {
      count += 1
      if count >= threshold, !fired {
        fired = true
        handler?()
      }
    } else if (200..<300).contains(status) {
      count = 0
      fired = false
    }
  }

  /// After the session was checked (a new token): count again from zero.
  public func reset() {
    count = 0
    fired = false
  }

  public var hasFired: Bool { fired }
}
