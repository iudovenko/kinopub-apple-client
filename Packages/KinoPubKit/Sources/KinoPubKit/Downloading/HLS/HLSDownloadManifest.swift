//
//  HLSDownloadManifest.swift
//
//  The persisted state of one unfinished download: Downloads/<id>/manifest.json.
//

import Foundation

struct HLSDownloadManifest<Meta: Codable & Equatable>: Codable, Equatable {
  static var filename: String { "manifest.json" }

  var formatVersion = 1
  let id: String
  var masterURL: URL
  let selection: HLSDownloadSelection
  let metadata: Meta
  let createdAt: Date
  /// The user paused the download; it must not continue by itself after a relaunch.
  var isPaused: Bool
  /// The files to fetch; `nil` until the playlists were fetched and the plan was made.
  var files: [HLSRemoteFile]?
  /// Finished file id -> size in bytes. A hint for fast progress; the files on disk are the truth.
  var completedSizes: [String: Int64] = [:]
  /// BANDWIDTH * duration, shown as the total until real sizes are known.
  var estimatedBytes: Int64 = 0

  // MARK: Disk

  static func load(from directory: URL) -> HLSDownloadManifest? {
    guard let data = try? Data(contentsOf: directory.appendingPathComponent(filename)) else { return nil }
    return try? JSONDecoder().decode(HLSDownloadManifest.self, from: data)
  }

  func save(to directory: URL) throws {
    let data = try JSONEncoder().encode(self)
    try data.write(to: directory.appendingPathComponent(Self.filename), options: .atomic)
  }

  /// Makes `completedSizes` match the files really present (a crash may have lost the last saves, or a file may
  /// have been removed). Files are moved into place atomically, so any non-empty file is complete.
  mutating func reconcile(withDiskAt directory: URL) {
    guard let files else { completedSizes = [:]; return }
    var sizes: [String: Int64] = [:]
    for file in files {
      let size = Self.fileSize(directory.appendingPathComponent(file.id))
      if size > 0 { sizes[file.id] = size }
    }
    completedSizes = sizes
  }

  /// Ids of planned files that are missing or empty on disk.
  static func missingFiles(_ files: [HLSRemoteFile], in directory: URL) -> [String] {
    files.map(\.id).filter { fileSize(directory.appendingPathComponent($0)) <= 0 }
  }

  static func fileSize(_ url: URL) -> Int64 {
    ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? 0
  }

  /// Total size of a directory tree.
  static func directorySize(_ url: URL) -> Int64 {
    guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
    var total: Int64 = 0
    for case let file as URL in enumerator {
      total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    return total
  }
}
