//
//  DownloadsCatalog.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 8.08.2023.
//

import Foundation
import Observation
import KinoPubBackend
import KinoPubLogging
import KinoPubKit
import OSLog
import Combine
import KinoPubUI

@MainActor
@Observable
class DownloadsCatalog {

  private var downloadsDatabase: DownloadedFilesDatabase<DownloadMeta>
  private var downloadManager: DownloadManager<DownloadMeta>

  public var downloadedItems: [DownloadedFileInfo<DownloadMeta>] = [] {
    // Regrouped only when the finished downloads change, not on every progress tick (review step G).
    didSet { regroup() }
  }
  public var activeDownloads: [Download<DownloadMeta>] = []
  /// Bytes used by the finished downloads.
  public var usedBytes: Int64 = 0
  /// Bumped whenever an active download finishes (drives the success haptic).
  public private(set) var completedCount = 0
  /// Bumped whenever a running download reports progress, so views that read totals re-render.
  public private(set) var progressTick = 0
  /// Free / total space of the device (`nil` until measured).
  public private(set) var availableBytes: Int64?
  public private(set) var totalCapacity: Int64?
  /// "Download only over Wi-Fi" (stored in UserDefaults by the manager).
  public private(set) var isWiFiOnly: Bool
  /// Online over cellular / a hotspot.
  public private(set) var isOnMeteredNetwork = false

  private var downloadBag = [AnyCancellable]()
  private var managerBag = Set<AnyCancellable>()

  var isEmpty: Bool {
    downloadedItems.isEmpty && activeDownloads.isEmpty
  }

  init(downloadsDatabase: DownloadedFilesDatabase<DownloadMeta>, downloadManager: DownloadManager<DownloadMeta>) {
    self.downloadsDatabase = downloadsDatabase
    self.downloadManager = downloadManager
    self.isWiFiOnly = downloadManager.isWiFiOnly
    downloadManager.$isOnMeteredNetwork
      .receive(on: DispatchQueue.main)
      .sink { [weak self] in self?.isOnMeteredNetwork = $0 }
      .store(in: &managerBag)
    // The setting can also change in Profile: follow the stored value instead of the snapshot taken here.
    NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.syncWiFiOnly() }
      .store(in: &managerBag)
    // Downloads that start, finish or get cancelled (the publisher also emits the current value right away).
    downloadManager.$activeDownloads
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.refresh() }
      .store(in: &managerBag)
  }

  /// Finished downloads, episodes grouped by show (kept in step with `downloadedItems`).
  private(set) var libraryEntries: [DownloadLibraryEntry<DownloadMeta>] = []

  private func regroup() {
    Perf.signposter.emitEvent("downloads.regroup")
    libraryEntries = DownloadLibrary.group(downloadedItems)
  }

  /// Finished downloads plus what the unfinished ones already hold.
  var storageSummary: DownloadStorageSummary {
    _ = progressTick
    return DownloadStorageSummary(appBytes: usedBytes + activeDownloads.reduce(0) { $0 + $1.writtenBytes },
                           availableBytes: availableBytes, totalBytes: totalCapacity)
  }

  /// Transfers are held back until a Wi-Fi network appears.
  var isWaitingForWiFi: Bool { isWiFiOnly && isOnMeteredNetwork }

  /// This download waits for Wi-Fi (the user has not sent it over cellular with «Скачать сейчас»).
  func isWaitingForWiFi(_ download: Download<DownloadMeta>) -> Bool {
    isWaitingForWiFi && !cellularAllowed.contains(download.id)
  }

  /// Mirror of the manager's set, so the rows redraw when it changes.
  private(set) var cellularAllowed: Set<String> = []

  /// «Скачать сейчас»: only this one goes over cellular.
  func downloadNow(_ download: Download<DownloadMeta>) {
    downloadManager.downloadNow(id: download.id)
    cellularAllowed = downloadManager.cellularAllowed
  }

  var canPauseAll: Bool { activeDownloads.contains { $0.state == .inProgress || $0.state == .queued } }
  var canResumeAll: Bool { activeDownloads.contains { $0.state == .paused || $0.state == .failed } }

  func refresh() {
    #if DEBUG
    if let fixture = DesignFixtures.downloads() {
      downloadedItems = fixture
      activeDownloads = DesignFixtures.progressDownload.map { [$0] } ?? []
      observeProgress()
      DesignFixtures.startProgressTicker()
      usedBytes = fixture.reduce(0) { $0 + ($1.sizeOnDisk ?? 0) }
      availableBytes = 41_000_000_000
      totalCapacity = 128_000_000_000
      return
    }
    #endif
    let previousIDs = Set(activeDownloads.map(\.id))
    downloadedItems = downloadsDatabase.readData() ?? []
    activeDownloads = downloadManager.activeDownloads.values.sorted { $0.id < $1.id }
    // A download that left the active list and now has an entry has finished (not been cancelled).
    let gone = previousIDs.subtracting(activeDownloads.map(\.id))
    if downloadedItems.contains(where: { gone.contains($0.storagePath.replacingOccurrences(of: "Downloads/", with: "")) }) {
      completedCount += 1
    }
    observeProgress()
    checkStorage()
  }

  /// Re-render the rows when a download's progress changes.
  private func observeProgress() {
    downloadBag = activeDownloads.map {
      $0.objectWillChange.sink { [weak self] in self?.progressTick &+= 1 }
    }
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
      let (broken, total, capacity) = await Task.detached(priority: .utility) {
        let (broken, total) = Self.inspect(entries)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return (broken, total, DownloadStorageSummary.volumeCapacity(at: documents))
      }.value
      availableBytes = capacity.available
      totalCapacity = capacity.total
      if !broken.isEmpty {
        var purged: [DownloadMeta] = []
        for info in downloadsDatabase.readData() ?? [] where broken.contains(info.localFilename) {
          Logger.app.info("[DOWNLOAD] purging broken entry \(info.localFilename)")
          downloadsDatabase.remove(fileInfo: info)
          purged.append(info.metadata)
        }
        unpinPosters(of: purged)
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
    unpinPosters(of: [item.metadata])
    refresh()
  }

  /// Deletes finished downloads and cancels active ones by id (finished: `localFilename` or a "show:<id>" group;
  /// active: the download id). Used by the multi-select edit mode.
  func delete(selection ids: Set<String>) {
    var removed: [DownloadMeta] = []
    for download in activeDownloads where ids.contains(download.id) {
      downloadManager.removeDownload(id: download.id)
      removed.append(download.metadata)
    }
    for item in DownloadLibrary.items(for: ids, in: libraryEntries) {
      downloadsDatabase.remove(fileInfo: item)
      removed.append(item.metadata)
    }
    unpinPosters(of: removed)
    refresh()
  }

  /// Deletes all downloaded episodes of a show.
  func delete(group: DownloadShowGroup<DownloadMeta>) {
    group.episodes.forEach { downloadsDatabase.remove(fileInfo: $0) }
    unpinPosters(of: group.episodes.map(\.metadata))
    refresh()
  }

  func setWiFiOnly(_ value: Bool) {
    downloadManager.isWiFiOnly = value
    syncWiFiOnly()
  }

  private func syncWiFiOnly() {
    let value = downloadManager.isWiFiOnly
    if value != isWiFiOnly { isWiFiOnly = value }
  }

  func pauseAll() {
    downloadManager.pauseAll()
  }

  func resumeAll() {
    downloadManager.resumeAll()
  }

  func deleteActiveDownload(at indexSet: IndexSet) {
    let removed = indexSet.map { activeDownloads[$0] }
    for download in removed {
      downloadManager.removeDownload(id: download.id)
    }
    unpinPosters(of: removed.map(\.metadata))
  }

  func toggle(download: Download<DownloadMeta>) {
    switch download.state {
    case .inProgress, .queued: download.pause()
    case .paused, .failed: download.resume()   // failed = retry
    }
  }

  func cancel(download: Download<DownloadMeta>) {
    downloadManager.removeDownload(id: download.id)
    unpinPosters(of: [download.metadata])
  }

  // MARK: - Pinned posters

  /// Posters no download (finished or running) uses any more leave permanent storage, in every size.
  /// Episodes of a show share the poster: it stays while one of them is still on the device.
  private func unpinPosters(of removed: [DownloadMeta]) {
    guard !removed.isEmpty else { return }
    let remaining = (downloadsDatabase.readData() ?? []).map(\.metadata.imageUrl)
      + downloadManager.activeDownloads.values.map(\.metadata.imageUrl)
    for poster in PosterURLVariants.orphaned(removed: removed.map(\.imageUrl), remaining: remaining) {
      if let url = URL(string: poster) { ImagePipeline.shared.unpinPoster(url) }
    }
  }
}
