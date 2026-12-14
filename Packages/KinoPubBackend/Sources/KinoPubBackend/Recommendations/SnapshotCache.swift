//
//  SnapshotCache.swift
//  KinoPubBackend
//

import Foundation

/// The last answer of a slow request, kept on disk so the next launch can show it in the first frame while the real
/// request runs again. One JSON file per `name`; it belongs to one login (`accountKey`) and is dropped when it is too
/// old, was written by another version, or cannot be read.
public struct SnapshotCache<Value: Codable> {

  struct Envelope: Codable {
    var version: Int
    var accountKey: String
    var savedAt: Date
    var value: Value
  }

  public struct Loaded {
    public let value: Value
    public let savedAt: Date
  }

  public static var directory: URL { URL.cachesDirectory.appending(path: "Snapshots", directoryHint: .isDirectory) }

  private let url: URL
  private let version: Int
  private let maxAge: TimeInterval

  public init(name: String, version: Int = 1, maxAge: TimeInterval, directory: URL = SnapshotCache<Value>.directory) {
    self.url = directory.appending(path: "\(name).json")
    self.version = version
    self.maxAge = maxAge
  }

  public func load(accountKey: String, now: Date = .now) -> Loaded? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data), envelope.version == version else {
      try? FileManager.default.removeItem(at: url)
      return nil
    }
    guard envelope.accountKey == accountKey, now.timeIntervalSince(envelope.savedAt) <= maxAge else { return nil }
    return Loaded(value: envelope.value, savedAt: envelope.savedAt)
  }

  public func save(_ value: Value, accountKey: String, now: Date = .now) {
    guard let data = try? JSONEncoder().encode(Envelope(version: version, accountKey: accountKey, savedAt: now, value: value)) else { return }
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: .atomic)
  }

  public func clear() { try? FileManager.default.removeItem(at: url) }

  /// Signed out: every snapshot goes.
  public static func clearAll(directory: URL = SnapshotCache<Value>.directory) {
    try? FileManager.default.removeItem(at: directory)
  }
}
