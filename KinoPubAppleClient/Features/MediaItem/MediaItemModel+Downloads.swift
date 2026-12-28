//
//  MediaItemModel+Downloads.swift
//  KinoPubAppleClient
//
//  Downloads of the movie / episodes.
//

import Foundation
import Observation
import KinoPubBackend
import OSLog
import KinoPubLogging
import KinoPubKit
import Combine

extension MediaItemModel {
  // MARK: - Downloads

  /// The download entry of an episode (the one the download sheet lists).
  func downloadable(for episode: Episode) -> DownloadableMediaItem? {
    downloadables.first { $0.watchingMetadata.season == episode.seasonNumber && $0.watchingMetadata.video == episode.number }
  }

  func isDownloaded(episode: Episode) -> Bool {
    guard let item = downloadable(for: episode) else { return false }
    return downloadedIDs.contains(item.id)
  }

  /// Recomputes the downloaded badges (reads the downloads database once for all items).
  func refreshDownloaded() {
    let running = downloadManager.activeDownloads.values
      .filter { $0.metadata.id == mediaItemId }
      .sorted { ($0.metadata.metadata.season ?? 0, $0.metadata.metadata.video ?? 0) < ($1.metadata.metadata.season ?? 0, $1.metadata.metadata.video ?? 0) }
    if running.map(\.id) != activeDownloads.map(\.id) { activeDownloads = running }
    guard !downloadables.isEmpty else {
      if !downloadedIDs.isEmpty { downloadedIDs = [] }
      return
    }
    let stored = downloadedFilesDatabase?.readData() ?? []
    let active = downloadManager.activeDownloads.values.map(\.metadata)
    let ids = Set(downloadables.filter { item in
      stored.contains { $0.metadata.id == item.mediaItem.id && $0.metadata.metadata == item.watchingMetadata }
        || active.contains { $0.id == item.mediaItem.id && $0.metadata == item.watchingMetadata }
    }.map(\.id))
    if ids != downloadedIDs { downloadedIDs = ids }
  }

  func makeDownloadables() -> [DownloadableMediaItem] {
    if hasSeasons { return mediaItem.downloadableItems }
    return [DownloadableMediaItem(name: mediaItem.localizedTitle,
                                  files: mediaItem.files,
                                  mediaItem: mediaItem,
                                  watchingMetadata: WatchingMetadata(id: mediaItem.id, video: nil, season: nil))]
  }

  /// Lists the qualities / audio tracks / subtitles of an item's HLS stream (the same for every episode).
  func inspectDownload(_ item: DownloadableMediaItem) async throws -> HLSStreamInfo {
    guard let url = Self.masterURL(of: item) else { throw APIClientError.urlError }
    return try await downloadManager.inspect(masterURL: url)
  }

  /// Starts the HLS downloads of the chosen episodes (or the movie) with one quality / track choice for all.
  /// `masterAudioNames`: every audio track of the master, in its order (to tell which of the API's tracks were picked).
  func startDownloads(_ items: [DownloadableMediaItem], selection: HLSDownloadSelection, masterAudioNames: [String] = []) {
    for item in items {
      guard let url = Self.masterURL(of: item) else {
        errorHandler.setError(APIClientError.urlError)
        continue
      }
      let meta = DownloadMeta.make(from: item, audioNames: selection.audioNames, masterAudioNames: masterAudioNames)
      downloadManager.startDownload(id: meta.downloadID, masterURL: url, selection: selection, metadata: meta)
    }
    refreshDownloaded()
  }

  /// The HLS master playlist (`hls4`) is the same for every quality of a file.
  static func masterURL(of item: DownloadableMediaItem) -> URL? {
    item.files.lazy.compactMap { URL(string: $0.url.hls4) }.first { $0.scheme?.hasPrefix("http") == true }
  }
}
