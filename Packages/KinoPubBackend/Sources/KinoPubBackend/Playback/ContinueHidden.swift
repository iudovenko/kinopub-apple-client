//
//  ContinueHidden.swift
//  KinoPubBackend
//

import Foundation

/// A snapshot of the history entry at the moment the user hid its «Продолжить» card.
public struct ContinueHiddenMark: Codable, Equatable, Sendable {
  public var lastSeen: Int?
  public var time: Double?
  public var season: Int?
  public var episode: Int?
  public var hiddenAt: Date

  public init(lastSeen: Int?, time: Double?, season: Int?, episode: Int?, hiddenAt: Date) {
    self.lastSeen = lastSeen; self.time = time; self.season = season; self.episode = episode; self.hiddenAt = hiddenAt
  }
}

/// Where the hidden marks live. Hiding never touches the server's history.
public protocol ContinueHiddenStore: AnyObject {
  func marks() -> [Int: ContinueHiddenMark]
  func hide(_ id: Int, _ mark: ContinueHiddenMark)
  func unhide(_ ids: Set<Int>)
  func reset()
}

public enum ContinueHidden {

  /// Watching at least this many seconds more (or another episode) brings a hidden title back.
  public static let threshold: Double = 60

  public static func mark(for entry: HistoryEntry, now: Date) -> ContinueHiddenMark {
    ContinueHiddenMark(lastSeen: entry.lastSeen, time: entry.time, season: entry.media?.snumber, episode: entry.media?.number, hiddenAt: now)
  }

  /// True when the user really watched more since hiding. Merely reopening the title bumps `last_seen` but not the
  /// position, so a newer `last_seen` alone does not count.
  public static func isRevived(_ entry: HistoryEntry, mark: ContinueHiddenMark) -> Bool {
    // An older row (a saved list, another device's mark) says nothing about what came after the hiding.
    if let new = entry.lastSeen, let old = mark.lastSeen, new < old { return false }
    if entry.media?.snumber != mark.season || entry.media?.number != mark.episode { return true }
    return abs((entry.time ?? 0) - (mark.time ?? 0)) >= threshold
  }

  /// Drops hidden entries; `revived` lists ids whose marks should be removed.
  public static func filter(_ entries: [HistoryEntry], marks: [Int: ContinueHiddenMark]) -> (visible: [HistoryEntry], revived: Set<Int>) {
    var visible: [HistoryEntry] = []
    var revived = Set<Int>()
    for entry in entries {
      guard let mark = marks[entry.item.id] else { visible.append(entry); continue }
      if isRevived(entry, mark: mark) { revived.insert(entry.item.id); visible.append(entry) }
    }
    return (visible, revived)
  }
}

public final class InMemoryContinueHiddenStore: ContinueHiddenStore {
  private var storage: [Int: ContinueHiddenMark] = [:]
  public init() {}
  public func marks() -> [Int: ContinueHiddenMark] { storage }
  public func hide(_ id: Int, _ mark: ContinueHiddenMark) { storage[id] = mark }
  public func unhide(_ ids: Set<Int>) { ids.forEach { storage[$0] = nil } }
  public func reset() { storage = [:] }
}

public final class UserDefaultsContinueHiddenStore: ContinueHiddenStore {
  public static let maxMarks = 200
  private let defaults: UserDefaults
  private let key: String

  public init(defaults: UserDefaults = .standard, key: String = "continueHidden.v1") {
    self.defaults = defaults
    self.key = key
  }

  public func marks() -> [Int: ContinueHiddenMark] {
    guard let data = defaults.data(forKey: key),
          let decoded = try? JSONDecoder().decode([String: ContinueHiddenMark].self, from: data) else { return [:] }
    return Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in Int(key).map { ($0, value) } })
  }

  public func hide(_ id: Int, _ mark: ContinueHiddenMark) {
    var all = marks()
    all[id] = mark
    if all.count > Self.maxMarks {
      for (oldest, _) in all.sorted(by: { $0.value.hiddenAt < $1.value.hiddenAt }).prefix(all.count - Self.maxMarks) { all[oldest] = nil }
    }
    save(all)
  }

  public func unhide(_ ids: Set<Int>) {
    guard !ids.isEmpty else { return }
    var all = marks()
    ids.forEach { all[$0] = nil }
    save(all)
  }

  public func reset() { defaults.removeObject(forKey: key) }

  private func save(_ all: [Int: ContinueHiddenMark]) {
    let encoded = Dictionary(uniqueKeysWithValues: all.map { (String($0.key), $0.value) })
    if let data = try? JSONEncoder().encode(encoded) { defaults.set(data, forKey: key) }
  }
}
