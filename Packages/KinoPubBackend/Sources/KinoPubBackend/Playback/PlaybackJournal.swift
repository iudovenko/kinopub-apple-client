//
//  PlaybackJournal.swift
//  KinoPubBackend
//
//  A device-local journal of playback positions: the player starts from it at once instead of waiting for a slow
//  server, and positions reached offline are not lost. It is not the account: nothing here is sent anywhere by itself.
//

import Foundation

/// What a position belongs to: a movie / an episode (`season` + `video`), the same key the watch marks use.
public struct PlaybackKey: Hashable, Codable, Sendable {
  public let id: Int
  public let season: Int?
  public let video: Int?

  public init(id: Int, season: Int?, video: Int?) {
    self.id = id
    self.season = season
    self.video = video
  }

  var storageKey: String { "\(id):\(season.map(String.init) ?? "-"):\(video.map(String.init) ?? "-")" }
}

public struct JournalEntry: Codable, Equatable, Sendable {
  public var seconds: TimeInterval
  public var duration: TimeInterval?
  public var savedAt: Date
  /// Set by «Start over»: a server position older than this is stale.
  public var startedOverAt: Date?
  public var finished: Bool
  /// The server has this position (or a later one).
  public var synced: Bool

  public init(seconds: TimeInterval, duration: TimeInterval? = nil, savedAt: Date, startedOverAt: Date? = nil,
              finished: Bool = false, synced: Bool = false) {
    self.seconds = seconds
    self.duration = duration
    self.savedAt = savedAt
    self.startedOverAt = startedOverAt
    self.finished = finished
    self.synced = synced
  }
}

public struct PlaybackJournal: Codable, Equatable, Sendable {
  public static let currentVersion = 1
  public static let maxEntries = 500

  public private(set) var version = PlaybackJournal.currentVersion
  public let accountKey: String
  public private(set) var entries: [String: JournalEntry] = [:]

  public init(accountKey: String) { self.accountKey = accountKey }

  public func entry(for key: PlaybackKey) -> JournalEntry? { entries[key.storageKey] }

  /// Stores the position reached while playing; it is not on the server yet.
  public mutating func record(_ key: PlaybackKey, seconds: TimeInterval, duration: TimeInterval?, now: Date) {
    guard seconds.isFinite, seconds >= 0 else { return }
    var entry = entries[key.storageKey] ?? JournalEntry(seconds: seconds, savedAt: now)
    entry.seconds = seconds
    if let duration, duration.isFinite, duration > 0 { entry.duration = duration }
    entry.savedAt = now
    entry.finished = false
    entry.synced = false
    entries[key.storageKey] = entry
    trim()
  }

  public mutating func markFinished(_ key: PlaybackKey, duration: TimeInterval?, now: Date) {
    var entry = entries[key.storageKey] ?? JournalEntry(seconds: 0, savedAt: now)
    if let duration, duration.isFinite, duration > 0 { entry.duration = duration; entry.seconds = duration }
    entry.finished = true
    entry.savedAt = now
    entry.synced = false
    entries[key.storageKey] = entry
    trim()
  }

  /// «Start over»: position 0, remembered with the time so an older server position is not taken back.
  public mutating func startOver(_ key: PlaybackKey, now: Date) {
    var entry = entries[key.storageKey] ?? JournalEntry(seconds: 0, savedAt: now)
    entry.seconds = 0
    entry.savedAt = now
    entry.startedOverAt = now
    entry.finished = false
    entry.synced = false
    entries[key.storageKey] = entry
    trim()
  }

  public mutating func markSynced(_ key: PlaybackKey, ifSavedAt savedAt: Date) {
    guard var entry = entries[key.storageKey], entry.savedAt == savedAt else { return }
    entry.synced = true
    entries[key.storageKey] = entry
  }

  /// Positions the server has not been told about, oldest first.
  public func unsynced() -> [(key: String, entry: JournalEntry)] {
    entries.filter { !$0.value.synced }.map { (key: $0.key, entry: $0.value) }.sorted { $0.entry.savedAt < $1.entry.savedAt }
  }

  private mutating func trim() {
    guard entries.count > Self.maxEntries else { return }
    let drop = entries.sorted { $0.value.savedAt < $1.value.savedAt }.prefix(entries.count - Self.maxEntries)
    for (key, _) in drop { entries[key] = nil }
  }
}

/// Reads and writes the journal file (atomic). A file of another account or version reads as an empty journal.
public struct PlaybackJournalFile: Sendable {
  public let url: URL

  public init(url: URL) { self.url = url }

  public func load(accountKey: String) -> PlaybackJournal {
    guard let data = try? Data(contentsOf: url),
          let journal = try? JSONDecoder().decode(PlaybackJournal.self, from: data),
          journal.version == PlaybackJournal.currentVersion, journal.accountKey == accountKey
    else { return PlaybackJournal(accountKey: accountKey) }
    return journal
  }

  public func save(_ journal: PlaybackJournal) {
    guard let data = try? JSONEncoder().encode(journal) else { return }
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: .atomic)
  }

  public func wipe() { try? FileManager.default.removeItem(at: url) }
}
