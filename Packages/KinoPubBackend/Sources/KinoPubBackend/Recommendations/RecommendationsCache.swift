//
//  RecommendationsCache.swift
//  KinoPubBackend
//

import Foundation

/// The last computed recommendation shelves, written to disk so the next launch can show them at once while the
/// slow computation runs again in the background.
public struct RecommendationsSnapshot<Shelf: Codable>: Codable {
  public static var currentVersion: Int { 1 }
  public var version: Int
  /// Random id of the signed-in session (not derived from the account). A different value means another login.
  public var accountKey: String
  public var savedAt: Date
  public var shelves: [Shelf]

  public init(version: Int = Self.currentVersion, accountKey: String, savedAt: Date, shelves: [Shelf]) {
    self.version = version; self.accountKey = accountKey; self.savedAt = savedAt; self.shelves = shelves
  }
}

public protocol RecommendationsCacheStorage {
  func read() -> Data?
  func write(_ data: Data) throws
  func remove()
}

/// `Caches/Recommendations/snapshot.json`: the system may clear it, which only costs one slow launch.
public struct FileRecommendationsCacheStorage: RecommendationsCacheStorage {
  private let url: URL

  public init(url: URL = FileRecommendationsCacheStorage.defaultURL) { self.url = url }

  public static var defaultURL: URL {
    URL.cachesDirectory.appending(path: "Recommendations", directoryHint: .isDirectory).appending(path: "snapshot.json")
  }

  public func read() -> Data? { try? Data(contentsOf: url) }

  public func write(_ data: Data) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
  }

  public func remove() { try? FileManager.default.removeItem(at: url) }
}

public final class InMemoryRecommendationsCacheStorage: RecommendationsCacheStorage {
  public var data: Data?
  public init(data: Data? = nil) { self.data = data }
  public func read() -> Data? { data }
  public func write(_ data: Data) throws { self.data = data }
  public func remove() { data = nil }
}

public struct RecommendationsCache<Shelf: Codable> {
  public static var maxAge: TimeInterval { 7 * 24 * 3600 }

  private let storage: RecommendationsCacheStorage

  public init(storage: RecommendationsCacheStorage) { self.storage = storage }

  /// The saved shelves, or nil when there is nothing usable: no file, damaged data, another version, another login,
  /// or older than a week. A file that cannot be used is removed.
  public func load(accountKey: String, now: Date = .now) -> RecommendationsSnapshot<Shelf>? {
    guard let data = storage.read() else { return nil }
    guard let snapshot = try? JSONDecoder().decode(RecommendationsSnapshot<Shelf>.self, from: data),
          snapshot.version == RecommendationsSnapshot<Shelf>.currentVersion else {
      storage.remove()
      return nil
    }
    guard snapshot.accountKey == accountKey, now.timeIntervalSince(snapshot.savedAt) <= Self.maxAge else {
      return nil
    }
    return snapshot
  }

  public static func encode(_ shelves: [Shelf], accountKey: String, now: Date = .now) -> Data? {
    try? JSONEncoder().encode(RecommendationsSnapshot(accountKey: accountKey, savedAt: now, shelves: shelves))
  }

  public func save(_ shelves: [Shelf], accountKey: String, now: Date = .now) {
    guard let data = Self.encode(shelves, accountKey: accountKey, now: now) else { return }
    try? storage.write(data)
  }

  public func clear() { storage.remove() }
}

public enum RecommendationsCachePolicy {
  /// A snapshot this young is shown and the launch recomputation is skipped.
  public static let freshFor: TimeInterval = 2 * 3600

  public static func needsRecompute(savedAt: Date, now: Date = .now) -> Bool {
    now.timeIntervalSince(savedAt) >= freshFor
  }
}
