//
//  Download.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation

/// One HLS download (an episode or a movie) as seen by the UI. All transfer logic lives in `DownloadManager`;
/// this object holds the per-download bookkeeping and publishes progress. Main thread only.
public final class Download<Meta: Codable & Equatable>: ObservableObject, Identifiable {
  public enum State: String {
    /// Waiting for the playlists / the first segments.
    case queued
    case inProgress
    /// Paused by the user (persisted across launches).
    case paused
    /// Retries are exhausted; `resume()` continues with the missing segments.
    case failed
  }

  /// Stable id, also the directory name in Documents/Downloads.
  public let id: String

  @Published public internal(set) var state: State
  /// Finished files / all files (0...1).
  @Published public internal(set) var progress: Float = 0
  /// Bytes of the finished files.
  @Published public internal(set) var writtenBytes: Int64 = 0
  /// Estimated total size: extrapolated from the finished files, or BANDWIDTH * duration before that.
  @Published public internal(set) var totalBytes: Int64 = 0

  public var metadata: Meta { manifest.metadata }
  public var masterURL: URL { manifest.masterURL }
  public var selection: HLSDownloadSelection { manifest.selection }

  // MARK: Bookkeeping (used by the manager)

  var manifest: HLSDownloadManifest<Meta>
  let directory: URL
  /// File id -> its running transfer.
  var inFlight: [String: URLSessionTask] = [:]
  /// File id -> failed attempts so far.
  var attempts: [String: Int] = [:]
  var isPreparing = false
  var isFinalizing = false
  var lastPlanRefresh: Date?
  var validationRounds = 0
  var saveScheduled = false
  weak var manager: DownloadManager<Meta>?

  init(manifest: HLSDownloadManifest<Meta>, directory: URL, manager: DownloadManager<Meta>) {
    self.manifest = manifest
    self.directory = directory
    self.manager = manager
    self.id = manifest.id
    self.state = manifest.isPaused ? .paused : .queued
    updateProgress()
  }

  // MARK: Control

  /// Stops the running transfers; finished segments stay on disk.
  public func pause() { manager?.pause(self) }

  /// Continues with the missing segments (also the "retry" of a failed download).
  public func resume() { manager?.resume(self) }

  /// Stops the download and deletes everything downloaded so far.
  public func cancel() { manager?.removeDownload(id: id) }

  func updateProgress() {
    let total = manifest.files?.count ?? 0
    let done = manifest.completedSizes.count
    let bytes = manifest.completedSizes.values.reduce(0, +)
    writtenBytes = bytes
    progress = total > 0 ? Float(done) / Float(total) : 0
    if done > 0, total > 0 {
      totalBytes = Int64(Double(bytes) * Double(total) / Double(done))
    } else {
      totalBytes = manifest.estimatedBytes
    }
  }
}
