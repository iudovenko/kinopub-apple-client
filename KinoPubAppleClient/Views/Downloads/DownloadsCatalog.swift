//
//  DownloadsCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 8.08.2023.
//

import Foundation
import KinoPubBackend
import KinoPubLogging
import KinoPubKit
import OSLog
import Combine

@MainActor
class DownloadsCatalog: ObservableObject {

  private var downloadsDatabase: DownloadedFilesDatabase<DownloadMeta>
  private var downloadManager: DownloadManager<DownloadMeta>

  @Published public var downloadedItems: [DownloadedFileInfo<DownloadMeta>] = []
  @Published public var activeDownloads: [Download<DownloadMeta>] = []
  /// Bytes used by the finished downloads.
  @Published public var usedBytes: Int64 = 0
  /// Bumped whenever an active download finishes (drives the success haptic).
  @Published public private(set) var completedCount = 0

  private var downloadBag = [AnyCancellable]()
  private var managerBag = Set<AnyCancellable>()

  var isEmpty: Bool {
    downloadedItems.isEmpty && activeDownloads.isEmpty
  }

  init(downloadsDatabase: DownloadedFilesDatabase<DownloadMeta>, downloadManager: DownloadManager<DownloadMeta>) {
    self.downloadsDatabase = downloadsDatabase
    self.downloadManager = downloadManager
    // Downloads that start, finish or get cancelled (the publisher also emits the current value right away).
    downloadManager.$activeDownloads
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.refresh() }
      .store(in: &managerBag)
  }

  func refresh() {
    let previousIDs = Set(activeDownloads.map(\.id))
    downloadedItems = downloadsDatabase.readData() ?? []
    activeDownloads = downloadManager.activeDownloads.values.sorted { $0.id < $1.id }
    // A download that left the active list and now has an entry has finished (not been cancelled).
    let gone = previousIDs.subtracting(activeDownloads.map(\.id))
    if downloadedItems.contains(where: { gone.contains($0.storagePath.replacingOccurrences(of: "Downloads/", with: "")) }) {
      completedCount += 1
    }
    // Re-render the rows when a download's progress changes.
    downloadBag = activeDownloads.map {
      $0.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }
    checkStorage()
  }

  // MARK: - Storage check (off the main thread)

  private struct StoredEntry: Sendable {
    let localFilename: String
    let relativePath: String
    let storagePath: String
    let isPackage: Bool
    let knownSize: Int64?
  }

  /// Drops entries whose files are gone or are obviously not a video (old versions saved server error pages,
  /// e.g. "504 Gateway Time-out", as finished mp4 downloads) and sums the used space.
  private func checkStorage() {
    let entries = downloadedItems.map {
      StoredEntry(localFilename: $0.localFilename, relativePath: $0.relativePath, storagePath: $0.storagePath,
                  isPackage: $0.isPackage, knownSize: $0.sizeOnDisk)
    }
    Task {
      let (broken, total) = await Task.detached(priority: .utility) { Self.inspect(entries) }.value
      if !broken.isEmpty {
        for info in downloadsDatabase.readData() ?? [] where broken.contains(info.localFilename) {
          Logger.app.info("[DOWNLOAD] purging broken entry \(info.localFilename)")
          downloadsDatabase.remove(fileInfo: info)
        }
        downloadedItems = downloadsDatabase.readData() ?? []
      }
      usedBytes = total
    }
  }

  private nonisolated static func inspect(_ entries: [StoredEntry]) -> (broken: Set<String>, total: Int64) {
    let fm = FileManager.default
    let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let minimumVideoSize: Int64 = 100_000
    var broken = Set<String>()
    var total: Int64 = 0
    for entry in entries {
      let file = documents.appending(path: entry.relativePath)
      if entry.isPackage {
        // HLS: the local master must exist; the size was measured when the download finished.
        guard fm.fileExists(atPath: file.path) else { broken.insert(entry.localFilename); continue }
        total += entry.knownSize ?? directorySize(documents.appending(path: entry.storagePath))
      } else {
        let size = ((try? fm.attributesOfItem(atPath: file.path)[.size]) as? NSNumber)?.int64Value ?? 0
        if size < minimumVideoSize { broken.insert(entry.localFilename) } else { total += size }
      }
    }
    return (broken, total)
  }

  private nonisolated static func directorySize(_ url: URL) -> Int64 {
    let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
    var total: Int64 = 0
    while let file = enumerator?.nextObject() as? URL {
      total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    return total
  }

  // MARK: - Actions

  /// Deletes a finished download (its whole directory, or the legacy mp4 file).
  func delete(_ item: DownloadedFileInfo<DownloadMeta>) {
    downloadsDatabase.remove(fileInfo: item)
    refresh()
  }

  func deleteActiveDownload(at indexSet: IndexSet) {
    for index in indexSet {
      downloadManager.removeDownload(id: activeDownloads[index].id)
    }
  }

  func toggle(download: Download<DownloadMeta>) {
    switch download.state {
    case .inProgress, .queued: download.pause()
    case .paused, .failed: download.resume()   // failed = retry
    }
  }

  func cancel(download: Download<DownloadMeta>) {
    downloadManager.removeDownload(id: download.id)
  }
}
