//
//  TopShelfSnapshot.swift
//  KinoPubKit
//
//  What the Apple TV Top Shelf shows: «Продолжить» as the app last saw it. The app writes it to the shared App Group
//  container; the Top Shelf extension reads it (no network, no account there).
//

import Foundation

public struct TopShelfSnapshot: Codable, Equatable, Sendable {
  public static let currentVersion = 1
  public static let maxItems = 10

  public var version: Int
  public var savedAt: Date
  public var continueItems: [Item]

  public init(savedAt: Date = Date(), continueItems: [Item]) {
    self.version = Self.currentVersion
    self.savedAt = savedAt
    self.continueItems = Array(continueItems.prefix(Self.maxItems))
  }

  public struct Item: Codable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let title: String
    public let subtitle: String?
    public let imageURL: URL?
    public let progress: Double?
    public let season: Int?
    public let episode: Int?
    /// What the full-screen banner says about the title; nil until the app has loaded its page.
    public var details: Details?

    public init(id: Int, title: String, subtitle: String? = nil, imageURL: URL? = nil, progress: Double? = nil,
                season: Int? = nil, episode: Int? = nil, details: Details? = nil) {
      self.id = id
      self.title = title
      self.subtitle = subtitle
      self.imageURL = imageURL
      self.progress = progress.map { min(max($0, 0), 1) }
      self.season = season
      self.episode = episode
      self.details = details
    }

    /// Select on the Top Shelf: the title page. Play: playback where it stopped.
    public var displayURL: URL { DeepLink.item(id: id).url }
    public var playURL: URL { DeepLink.play(id: id, season: season, episode: episode).url }
  }

  public struct Details: Codable, Equatable, Sendable {
    public let summary: String?
    public let genre: String?
    public let year: Int?
    /// Of the movie or one episode, in seconds.
    public let duration: Double?
    public let is4K: Bool
    /// «КП 8,5», «IMDb 8,7».
    public let ratings: [String]

    public init(summary: String?, genre: String?, year: Int?, duration: Double?, is4K: Bool, ratings: [String]) {
      self.summary = summary
      self.genre = genre
      self.year = year
      self.duration = duration
      self.is4K = is4K
      self.ratings = ratings
    }
  }
}

public protocol TopShelfSnapshotStore: Sendable {
  func save(_ snapshot: TopShelfSnapshot)
  func load() -> TopShelfSnapshot?
  func clear()
}

/// Platforms without a Top Shelf.
public struct NoopTopShelfSnapshotStore: TopShelfSnapshotStore {
  public init() {}
  public func save(_ snapshot: TopShelfSnapshot) {}
  public func load() -> TopShelfSnapshot? { nil }
  public func clear() {}
}

/// A JSON file in a directory (the App Group container's caches). No directory (the group is not provisioned): nothing is
/// kept, and the Top Shelf falls back to its static image.
public struct FileTopShelfSnapshotStore: TopShelfSnapshotStore {
  public static let appGroup = "group.com.iudovenko.kinopub"
  private let file: URL?

  public init(directory: URL?) {
    file = directory?.appendingPathComponent("TopShelf", isDirectory: true).appendingPathComponent("snapshot.json")
  }

  /// In the container's caches: a real Apple TV refuses writes anywhere else in it (a simulator does not). The
  /// system may purge caches; the Top Shelf then shows its static image until the app saves again.
  public init(appGroup: String = Self.appGroup) {
    self.init(directory: Self.directory(inContainer:
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)))
  }

  static func directory(inContainer container: URL?) -> URL? {
    container?.appendingPathComponent("Library/Caches", isDirectory: true)
  }

  public func save(_ snapshot: TopShelfSnapshot) {
    guard let file else { return }
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .secondsSince1970
    guard let data = try? encoder.encode(snapshot) else { return }
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: file, options: .atomic)
  }

  public func load() -> TopShelfSnapshot? {
    guard let file, let data = try? Data(contentsOf: file) else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    guard let snapshot = try? decoder.decode(TopShelfSnapshot.self, from: data),
          snapshot.version == TopShelfSnapshot.currentVersion else {
      // Unreadable or from another version: drop it rather than show something wrong.
      try? FileManager.default.removeItem(at: file)
      return nil
    }
    return snapshot
  }

  public func clear() {
    guard let file else { return }
    try? FileManager.default.removeItem(at: file)
  }
}
