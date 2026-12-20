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

  /// Why a download ended in `.failed`.
  public enum FailureReason: Equatable {
    /// No connection / the connection kept dropping.
    case network
    /// The server kept answering with this HTTP status.
    case server(status: Int)
    /// The device ran out of space.
    case diskFull
    /// Files could not be written.
    case fileSystem
    /// The playlists could not be loaded or understood.
    case playlist
    /// Downloaded files kept disappearing during the final check.
    case incomplete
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
  /// Set while `state == .failed`.
  @Published public internal(set) var failureReason: FailureReason?
  /// Current speed (bytes / s) while transferring; `nil` until enough was observed.
  @Published public internal(set) var bytesPerSecond: Double?

  /// Estimated seconds left at the current speed; `nil` when unknown.
  public var estimatedTimeRemaining: TimeInterval? {
    guard state == .inProgress else { return nil }
    return rateEstimator.timeRemaining(forRemainingBytes: totalBytes - writtenBytes)
  }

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
  var rateEstimator = TransferRateEstimator()
  weak var manager: DownloadManager<Meta>?

  init(manifest: HLSDownloadManifest<Meta>, directory: URL, manager: DownloadManager<Meta>?) {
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

  /// Starts measuring the speed from the bytes present now (on start / resume / relaunch).
  func restartRateMeasurement(at time: Date = Date()) {
    rateEstimator.reset()
    rateEstimator.record(totalBytes: writtenBytes, at: time)
    bytesPerSecond = nil
  }

  func recordRateSample(at time: Date = Date()) {
    rateEstimator.record(totalBytes: writtenBytes, at: time)
    bytesPerSecond = rateEstimator.bytesPerSecond
  }

  func stopRateMeasurement() {
    rateEstimator.reset()
    bytesPerSecond = nil
  }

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

// MARK: - Fixtures (DEBUG launch arguments of the app)

@_spi(Fixtures) public extension Download {
  /// A download no manager runs: nothing is fetched or written; `advanceFixture(by:)` moves it. `-fixtureDownloadProgress`.
  static func fixture(id: String, metadata: Meta, totalBytes: Int64) -> Download {
    let manifest = HLSDownloadManifest(id: id, masterURL: URL(string: "https://fixture.invalid/\(id).m3u8")!,
                                       selection: HLSDownloadSelection(quality: 1080), metadata: metadata,
                                       createdAt: Date(timeIntervalSince1970: 1_765_000_000), isPaused: false)
    let download = Download(manifest: manifest, directory: FileManager.default.temporaryDirectory.appending(path: id),
                            manager: nil)
    download.state = .inProgress
    download.totalBytes = totalBytes
    return download
  }

  /// One step (publishes like a real transfer). Wraps around at 100 %: the download never finishes.
  func advanceFixture(by step: Float) {
    progress = progress + step >= 1 ? 0 : progress + step
    writtenBytes = Int64(Double(totalBytes) * Double(progress))
    bytesPerSecond = 8_400_000
  }
}
