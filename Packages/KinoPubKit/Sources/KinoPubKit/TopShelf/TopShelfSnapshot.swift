//
//  TopShelfSnapshot.swift
//  KinoPubKit
//
//  What the Apple TV Top Shelf shows: «Продолжить», «Новые серии» and the first bookmark folder as the app last saw
//  them. The app writes it to the shared App Group container; the Top Shelf extension reads it (no network, no
//  account there). Version 1 held «Продолжить» only and still loads.
//

import Foundation

public struct TopShelfSnapshot: Codable, Equatable, Sendable {
  /// 2: `newEpisodes` and `bookmarks` next to `continueItems`.
  public static let currentVersion = 2
  /// Per row: the Top Shelf shows a handful, and the file stays small.
  public static let maxItems = 10

  public var version: Int
  public var savedAt: Date
  public var continueItems: [Item]
  /// Own shows with episodes not watched yet; each item's season / episode is the next one to watch.
  public var newEpisodes: [Item]
  /// The first bookmark folder with titles in it.
  public var bookmarks: Folder?

  public init(savedAt: Date = Date(), continueItems: [Item], newEpisodes: [Item] = [], bookmarks: Folder? = nil) {
    self.version = Self.currentVersion
    self.savedAt = savedAt
    self.continueItems = Array(continueItems.prefix(Self.maxItems))
    self.newEpisodes = Array(newEpisodes.prefix(Self.maxItems))
    self.bookmarks = bookmarks.map { Folder(title: $0.title, items: $0.items) }
  }

  private enum CodingKeys: String, CodingKey {
    case version, savedAt, continueItems, newEpisodes, bookmarks
  }

  /// A version 1 file has no `newEpisodes` / `bookmarks`: they read as empty.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    version = try container.decode(Int.self, forKey: .version)
    savedAt = try container.decode(Date.self, forKey: .savedAt)
    continueItems = try container.decode([Item].self, forKey: .continueItems)
    newEpisodes = try container.decodeIfPresent([Item].self, forKey: .newEpisodes) ?? []
    bookmarks = try container.decodeIfPresent(Folder.self, forKey: .bookmarks)
  }

  /// A bookmark folder: its own name titles the row.
  public struct Folder: Codable, Equatable, Sendable {
    public let title: String
    public let items: [Item]

    public init(title: String, items: [Item]) {
      self.title = title
      self.items = Array(items.prefix(TopShelfSnapshot.maxItems))
    }
  }

  public struct Item: Codable, Equatable, Sendable, Identifiable {
    public let id: Int
    public let title: String
    public let subtitle: String?
    public let imageURL: URL?
    public let progress: Double?
    public let season: Int?
    public let episode: Int?

    public init(id: Int, title: String, subtitle: String? = nil, imageURL: URL? = nil, progress: Double? = nil,
                season: Int? = nil, episode: Int? = nil) {
      self.id = id
      self.title = title
      self.subtitle = subtitle
      self.imageURL = imageURL
      self.progress = progress.map { min(max($0, 0), 1) }
      self.season = season
      self.episode = episode
    }

    /// Select on the Top Shelf: the title page. Play: playback where it stopped.
    public var displayURL: URL { DeepLink.item(id: id).url }
    public var playURL: URL { DeepLink.play(id: id, season: season, episode: episode).url }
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
          (1...TopShelfSnapshot.currentVersion).contains(snapshot.version) else {
      // Unreadable or from a newer version: drop it rather than show something wrong.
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
