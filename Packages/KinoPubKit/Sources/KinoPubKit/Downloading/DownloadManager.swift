//
//  DownloadManager.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import Network
import OSLog
import KinoPubLogging

/// Downloads HLS streams for offline playback with our own segment downloader (AVAssetDownloadURLSession does
/// not work in the simulator). The direct mp4 links can not be used: the CDN hangs on any range past 256 MiB.
///
/// Flow: `inspect` (what the stream offers) -> `startDownload` (fetch playlists, make a plan, write the local
/// playlists) -> one background download task per file -> validate -> database entry.
///
/// Layout of Documents/Downloads/<id>/:
///   master.m3u8          local master (only the chosen audio / subtitles), played with AVPlayer(url:)
///   manifest.json        plan + finished files, deleted when the download is complete
///   video/index.m3u8     + 00000.ts ...
///   audio_N/index.m3u8   + segments, sub_N/index.m3u8 + segments
///
/// Public API and all bookkeeping are main-thread only; URLSession delegate calls only move files and hop to main.
///
/// "Wi-Fi only": a background session configuration can not change after creation, so the session itself allows
/// every network and each segment REQUEST carries `allowsCellularAccess` / `allowsExpensiveNetworkAccess` from the
/// current setting (request flags can only narrow the configuration). With `waitsForConnectivity` the system holds
/// such requests until an allowed network appears. Changing the setting restarts the running transfers so they
/// pick up the new flags (finished segments are kept). `isOnMeteredNetwork` lets the UI say "waiting for Wi-Fi".
public class DownloadManager<Meta: Codable & Equatable>: NSObject, URLSessionDownloadDelegate {

  public static var sessionIdentifier: String { "com.kinopub.backgroundDownloadSession" }

  @Published public private(set) var activeDownloads: [String: Download<Meta>] = [:]

  /// UserDefaults key of the "download only over Wi-Fi" setting (default off).
  public static var wifiOnlyDefaultsKey: String { "downloads.wifiOnly" }

  /// Download only over Wi-Fi / Ethernet (no cellular, no personal hotspot). Applies to the running downloads
  /// right away (their transfers are restarted with the new network policy).
  public var isWiFiOnly: Bool {
    get { UserDefaults.standard.bool(forKey: Self.wifiOnlyDefaultsKey) }
    set {
      guard newValue != isWiFiOnly else { return }
      UserDefaults.standard.set(newValue, forKey: Self.wifiOnlyDefaultsKey)
      restartTransfersForNetworkPolicy()
    }
  }

  /// Downloads the user let go over cellular despite `isWiFiOnly` («Скачать сейчас»). Kept until the app quits.
  @Published public private(set) var cellularAllowed: Set<String> = []

  /// «Скачать сейчас»: this one download goes over cellular now; the Wi-Fi only setting stays on for the rest.
  public func downloadNow(id: String) {
    guard let download = activeDownloads[id] else { return }
    cellularAllowed.insert(id)
    cancelTransfers(of: download)
    enqueueMissing(download)
  }

  /// The device is online over cellular / a personal hotspot. With `isWiFiOnly` the transfers wait.
  @Published public private(set) var isOnMeteredNetwork = false

  /// Set by the app delegate when the system relaunches the app to deliver finished background transfers.
  public var backgroundCompletionHandler: (() -> Void)?

  /// Attempts per file before the whole download is reported as failed.
  var maxAttempts = 5
  /// Base of the exponential retry delay, in seconds.
  var retryBaseDelay: TimeInterval = 2

  private let fileSaver: FileSaving
  private let database: DownloadedFilesDatabase<Meta>
  private let configuration: URLSessionConfiguration
  private let loader: HLSPlanLoader
  /// Serial queue of the delegate calls; `moveResults` is only touched there.
  private let delegateQueue: OperationQueue = {
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 1
    return queue
  }()
  private var moveResults: [Int: TaskOutcome] = [:]
  private var pathMonitor: NWPathMonitor?

  /// Documents/Downloads.
  let rootDirectory: URL

  /// The system handed over everything that finished while the app was not running.
  private var hasDeliveredBackgroundEvents = false

  private enum TaskOutcome {
    case saved(Int64)
    case failed(status: Int?)
    case diskFull
    case cancelled
  }

  lazy var session = URLSession(configuration: configuration, delegate: self, delegateQueue: delegateQueue)

  // MARK: - Init

  public convenience init(fileSaver: FileSaving, database: DownloadedFilesDatabase<Meta>) {
    self.init(fileSaver: fileSaver, database: database,
              configuration: Self.backgroundConfiguration(),
              playlistSession: URLSession(configuration: .ephemeral))
    // Downloaded streams are played through the loopback server; start it early so playback never waits.
    LocalHLSServer.shared.start()
    startNetworkMonitoring()
  }

  /// `configuration` / `playlistSession` are injectable for tests (a background configuration ignores
  /// `URLProtocol` stubs).
  public init(fileSaver: FileSaving, database: DownloadedFilesDatabase<Meta>,
              configuration: URLSessionConfiguration, playlistSession: URLSession) {
    self.fileSaver = fileSaver
    self.database = database
    self.configuration = configuration
    self.loader = HLSPlanLoader(session: playlistSession)
    self.rootDirectory = fileSaver.getDocumentsDirectoryURL(forFilename: "Downloads")
    super.init()
    restore()
  }

  public static func backgroundConfiguration() -> URLSessionConfiguration {
    let config = URLSessionConfiguration.background(withIdentifier: sessionIdentifier)
    config.waitsForConnectivity = true
    config.sessionSendsLaunchEvents = true
    config.isDiscretionary = false
    // A segment that receives nothing for this long fails and is retried (covers stalled connections).
    config.timeoutIntervalForRequest = 60
    config.httpMaximumConnectionsPerHost = 4
    return config
  }

  // MARK: - Public API

  /// Fetches the master playlist and lists what can be downloaded.
  public func inspect(masterURL: URL) async throws -> HLSStreamInfo {
    try await loader.inspect(masterURL: masterURL)
  }

  /// Starts downloading the stream at `masterURL`. `id` must be stable for the item (it names the directory and
  /// prevents duplicates). Returns `nil` when this item is already downloaded.
  @discardableResult
  public func startDownload(id rawID: String, masterURL: URL, selection: HLSDownloadSelection,
                            metadata: Meta) -> Download<Meta>? {
    let id = Self.sanitize(rawID)
    if let existing = activeDownloads[id] {
      if existing.state == .paused || existing.state == .failed { resume(existing) }
      return existing
    }
    let localPath = "Downloads/\(id)/\(HLSLocalPlan.masterFilename)"
    if database.readData()?.contains(where: { $0.localFilename == localPath }) == true { return nil }

    let directory = rootDirectory.appendingPathComponent(id, isDirectory: true)
    try? FileManager.default.removeItem(at: directory)   // leftovers of an earlier, cancelled attempt
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let manifest = HLSDownloadManifest(id: id, masterURL: masterURL, selection: selection, metadata: metadata,
                                       createdAt: Date(), isPaused: false)
    try? manifest.save(to: directory)
    let download = Download(manifest: manifest, directory: directory, manager: self)
    activeDownloads[id] = download
    Logger.kit.info("[DOWNLOAD] start \(id)")
    prepare(download)
    return download
  }

  /// Cancels the download and deletes its directory.
  public func removeDownload(id: String) {
    guard let download = activeDownloads[id] else { return }
    cancelTransfers(of: download)
    activeDownloads[id] = nil
    try? FileManager.default.removeItem(at: download.directory)
    Logger.kit.info("[DOWNLOAD] removed \(id)")
  }

  /// Pauses every running / queued download.
  public func pauseAll() {
    for download in activeDownloads.values { pause(download) }
  }

  /// Resumes every paused download and retries the failed ones.
  public func resumeAll() {
    for download in activeDownloads.values { resume(download) }
  }

  func pause(_ download: Download<Meta>) {
    guard download.state == .inProgress || download.state == .queued else { return }
    download.state = .paused
    download.stopRateMeasurement()
    download.manifest.isPaused = true
    cancelTransfers(of: download)
    saveManifest(download)
  }

  func resume(_ download: Download<Meta>) {
    guard download.state == .paused || download.state == .failed else { return }
    let wasFailed = download.state == .failed
    download.manifest.isPaused = false
    download.failureReason = nil
    download.attempts = [:]
    download.validationRounds = 0
    download.state = .queued
    saveManifest(download)
    // After a failure the signed segment URLs may have expired: fetch fresh playlists first.
    if download.manifest.files == nil || wasFailed {
      prepare(download)
    } else {
      enqueueMissing(download)
    }
  }

  // MARK: - Planning

  /// Fetches the playlists, makes (or refreshes) the plan and starts the transfers.
  private func prepare(_ download: Download<Meta>) {
    guard !download.isPreparing else { return }
    download.isPreparing = true
    download.lastPlanRefresh = Date()
    let masterURL = download.masterURL
    let selection = download.selection
    let loader = loader
    Task { @MainActor in
      let result: Result<HLSLocalPlan, Error>
      do {
        result = .success(try await loader.makePlan(masterURL: masterURL, selection: selection))
      } catch {
        result = .failure(error)
      }
      download.isPreparing = false
      defer { self.releaseBackgroundEventsIfIdle() }
      guard self.activeDownloads[download.id] === download else { return }   // cancelled meanwhile
      switch result {
      case .success(let plan):
        self.apply(plan, to: download)
      case .failure(let error):
        Logger.kit.error("[DOWNLOAD] could not prepare \(download.id): \(error)")
        if download.state != .paused { self.fail(download, reason: error is URLError ? .network : .playlist) }
      }
    }
  }

  /// Writes the local playlists, stores the plan and continues with the missing files.
  private func apply(_ plan: HLSLocalPlan, to download: Download<Meta>) {
    let fm = FileManager.default
    if let old = download.manifest.files, old.map(\.id) != plan.files.map(\.id) {
      // The stream changed (other segment count): files with the same names may hold other content.
      Logger.kit.info("[DOWNLOAD] plan of \(download.id) changed, starting over")
      cancelTransfers(of: download)
      for item in (try? fm.contentsOfDirectory(at: download.directory, includingPropertiesForKeys: nil)) ?? []
      where item.lastPathComponent != HLSDownloadManifest<Meta>.filename {
        try? fm.removeItem(at: item)
      }
    }
    do {
      for (path, text) in plan.playlists {
        let url = download.directory.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
      }
    } catch {
      Logger.kit.error("[DOWNLOAD] could not write playlists for \(download.id): \(error)")
      fail(download, reason: Self.isOutOfSpace(error) ? .diskFull : .fileSystem)
      return
    }
    download.manifest.files = plan.files
    download.manifest.estimatedBytes = plan.estimatedBytes
    download.manifest.reconcile(withDiskAt: download.directory)
    download.updateProgress()
    saveManifest(download)
    if download.state != .paused { enqueueMissing(download) }
  }

  // MARK: - Transfers

  private func enqueueMissing(_ download: Download<Meta>) {
    guard let files = download.manifest.files, download.state != .paused, !download.isFinalizing else { return }
    if download.state != .inProgress { download.restartRateMeasurement() }
    download.state = .inProgress
    for file in files where download.manifest.completedSizes[file.id] == nil && download.inFlight[file.id] == nil {
      startTask(for: file, of: download)
    }
    finalizeIfComplete(download)
  }

  private func startTask(for file: HLSRemoteFile, of download: Download<Meta>, delay: TimeInterval = 0) {
    let wifiOnly = isWiFiOnly && !cellularAllowed.contains(download.id)
    let task = session.downloadTask(with: Self.request(for: file.url, wifiOnly: wifiOnly))
    task.taskDescription = "\(download.id)/\(file.id)"
    // Honoured by background sessions even while the app is suspended (unlike a timer).
    if delay > 0 { task.earliestBeginDate = Date().addingTimeInterval(delay) }
    download.inFlight[file.id] = task
    task.resume()
  }

  private func cancelTransfers(of download: Download<Meta>) {
    download.inFlight.values.forEach { $0.cancel() }
    download.inFlight = [:]
  }

  /// A file finished, failed or was cancelled (main thread).
  private func handle(_ outcome: TaskOutcome, downloadID: String, fileID: String, task: URLSessionTask) {
    guard let download = activeDownloads[downloadID] else { return }
    let isCurrent = download.inFlight[fileID] === task
    if isCurrent { download.inFlight[fileID] = nil }

    switch outcome {
    case .saved(let size):
      download.manifest.completedSizes[fileID] = size
      download.attempts[fileID] = nil
      download.updateProgress()
      if download.state == .inProgress { download.recordRateSample() }
      scheduleManifestSave(download)
      finalizeIfComplete(download)

    case .cancelled where !isCurrent:
      break   // cancelled by us (pause / cancel / replaced)

    case .diskFull:
      guard download.state == .inProgress else { return }
      Logger.kit.error("[DOWNLOAD] out of space while storing \(fileID) of \(download.id)")
      fail(download, reason: .diskFull)

    case .cancelled, .failed:
      guard isCurrent, download.state == .inProgress,
            let file = download.manifest.files?.first(where: { $0.id == fileID }) else { return }
      var status: Int?
      if case .failed(let code) = outcome { status = code }
      // Signed URLs expire: fetch fresh playlists, at most once a minute.
      if let status, [401, 403, 410].contains(status),
         Date().timeIntervalSince(download.lastPlanRefresh ?? .distantPast) > 60 {
        Logger.kit.info("[DOWNLOAD] \(status) for \(download.id), refreshing playlists")
        cancelTransfers(of: download)
        prepare(download)
        return
      }
      let attempt = (download.attempts[fileID] ?? 0) + 1
      download.attempts[fileID] = attempt
      guard attempt < maxAttempts else {
        Logger.kit.error("[DOWNLOAD] giving up on \(download.id) after \(attempt) attempts for \(fileID)")
        if let status, status > 0 {
          fail(download, reason: .server(status: status))
        } else {
          fail(download, reason: .network)
        }
        return
      }
      let delay = min(retryBaseDelay * pow(2, Double(attempt - 1)), 60)
      Logger.kit.info("[DOWNLOAD] retry \(attempt) of \(fileID) in \(delay)s (status \(String(describing: status)))")
      startTask(for: file, of: download, delay: delay)
    }
  }

  /// Ends the download in `.failed` (finished segments stay; `resume()` retries).
  private func fail(_ download: Download<Meta>, reason: Download<Meta>.FailureReason) {
    download.state = .failed
    download.failureReason = reason
    download.stopRateMeasurement()
    cancelTransfers(of: download)
    saveManifest(download)
  }

  // MARK: - Network policy

  /// A segment request honouring the Wi-Fi only setting.
  static func request(for url: URL, wifiOnly: Bool) -> URLRequest {
    var request = URLRequest(url: url)
    request.allowsCellularAccess = !wifiOnly
    request.allowsExpensiveNetworkAccess = !wifiOnly
    return request
  }

  /// Running transfers keep the network flags they were created with: start them again with the current ones.
  private func restartTransfersForNetworkPolicy() {
    for download in activeDownloads.values where download.state == .inProgress && !download.inFlight.isEmpty {
      cancelTransfers(of: download)
      enqueueMissing(download)
    }
  }

  private func startNetworkMonitoring() {
    let monitor = NWPathMonitor()
    monitor.pathUpdateHandler = { [weak self] path in
      let metered = path.status == .satisfied && path.isExpensive
      DispatchQueue.main.async {
        guard let self, self.isOnMeteredNetwork != metered else { return }
        self.isOnMeteredNetwork = metered
      }
    }
    monitor.start(queue: DispatchQueue(label: "kinopub.downloads.path-monitor", qos: .utility))
    pathMonitor = monitor
  }

  static func isOutOfSpace(_ error: Error) -> Bool {
    let nsError = error as NSError
    if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteOutOfSpaceError { return true }
    if nsError.domain == NSPOSIXErrorDomain && nsError.code == Int(ENOSPC) { return true }
    if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error { return isOutOfSpace(underlying) }
    return false
  }

  // MARK: - Completion

  /// When every file is there: validate on a background queue, record the entry, forget the download.
  private func finalizeIfComplete(_ download: Download<Meta>) {
    guard let files = download.manifest.files, !download.isFinalizing, download.inFlight.isEmpty,
          download.manifest.completedSizes.count >= files.count else { return }
    download.isFinalizing = true
    let directory = download.directory
    DispatchQueue.global(qos: .utility).async {
      let missing = HLSDownloadManifest<Meta>.missingFiles(files, in: directory)
      let size = missing.isEmpty ? HLSDownloadManifest<Meta>.directorySize(directory) : 0
      DispatchQueue.main.async {
        download.isFinalizing = false
        defer { self.releaseBackgroundEventsIfIdle() }
        guard self.activeDownloads[download.id] === download else { return }
        if missing.isEmpty {
          self.complete(download, size: size)
        } else {
          // Something vanished from disk: fetch it again (a few rounds at most).
          download.validationRounds += 1
          missing.forEach { download.manifest.completedSizes[$0] = nil }
          download.updateProgress()
          if download.validationRounds < 3 {
            self.enqueueMissing(download)
          } else {
            self.fail(download, reason: .incomplete)
          }
        }
      }
    }
  }

  private func complete(_ download: Download<Meta>, size: Int64) {
    let info = DownloadedFileInfo(originalURL: download.masterURL,
                                  localFilename: "Downloads/\(download.id)/\(HLSLocalPlan.masterFilename)",
                                  downloadDate: Date(), metadata: download.metadata, sizeOnDisk: size)
    database.save(fileInfo: info)
    // Only after the entry exists: a crash in between must not leave an invisible, undeletable directory.
    try? FileManager.default.removeItem(at: download.directory.appendingPathComponent(HLSDownloadManifest<Meta>.filename))
    activeDownloads[download.id] = nil
    Logger.kit.info("[DOWNLOAD] finished \(download.id), \(size) bytes")
  }

  /// Lets the system suspend the app again, but not in the middle of the last check of a finished download (it would only
  /// be recorded the next time the app is opened) or while playlists are fetched anew.
  private func releaseBackgroundEventsIfIdle() {
    guard hasDeliveredBackgroundEvents,
          !activeDownloads.values.contains(where: { $0.isFinalizing || $0.isPreparing }) else { return }
    hasDeliveredBackgroundEvents = false
    activeDownloads.values.forEach(saveManifest)
    backgroundCompletionHandler?()
    backgroundCompletionHandler = nil
  }

  // MARK: - Persistence

  private func saveManifest(_ download: Download<Meta>) {
    guard activeDownloads[download.id] === download else { return }
    do { try download.manifest.save(to: download.directory) } catch {
      Logger.kit.error("[DOWNLOAD] could not save manifest of \(download.id): \(error)")
    }
  }

  /// Progress saves are batched: losing the last ones is harmless (the disk is reconciled on launch).
  private func scheduleManifestSave(_ download: Download<Meta>) {
    guard !download.saveScheduled else { return }
    download.saveScheduled = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak download] in
      guard let self, let download else { return }
      download.saveScheduled = false
      self.saveManifest(download)
    }
  }

  /// Loads the unfinished downloads and re-attaches to transfers that survived the app's termination.
  private func restore() {
    cleanUpLegacyChunkDownloads()
    let fm = FileManager.default
    let directories = (try? fm.contentsOfDirectory(at: rootDirectory, includingPropertiesForKeys: nil)) ?? []
    let finished = Set(database.readData()?.map(\.localFilename) ?? [])
    for directory in directories {
      guard var manifest = HLSDownloadManifest<Meta>.load(from: directory) else { continue }
      if finished.contains("Downloads/\(manifest.id)/\(HLSLocalPlan.masterFilename)") {
        // Completed, but the app stopped before the manifest was removed.
        try? fm.removeItem(at: directory.appendingPathComponent(HLSDownloadManifest<Meta>.filename))
        continue
      }
      manifest.reconcile(withDiskAt: directory)
      activeDownloads[manifest.id] = Download(manifest: manifest, directory: directory, manager: self)
    }
    session.getAllTasks { [weak self] tasks in
      DispatchQueue.main.async { self?.reattach(tasks) }
    }
  }

  private func reattach(_ tasks: [URLSessionTask]) {
    for task in tasks {
      guard let (downloadID, fileID) = Self.parse(task.taskDescription),
            let download = activeDownloads[downloadID],
            download.state != .paused, download.manifest.files != nil,
            download.manifest.completedSizes[fileID] == nil, download.inFlight[fileID] == nil else {
        task.cancel()   // belongs to a paused / cancelled / finished download
        continue
      }
      download.inFlight[fileID] = task
    }
    for download in activeDownloads.values where download.state != .paused {
      if download.manifest.files == nil { prepare(download) } else { enqueueMissing(download) }
    }
  }

  /// The former mp4 chunk downloader left `.part` files (up to ~250 MB each), its own list of active downloads and
  /// UserDefaults keys behind. Its background tasks have no `taskDescription` and are cancelled by `reattach`.
  private func cleanUpLegacyChunkDownloads() {
    let defaults = UserDefaults.standard
    let doneKey = "download.legacyChunkCleanupDone"
    guard !defaults.bool(forKey: doneKey) else { return }
    defaults.set(true, forKey: doneKey)
    for key in defaults.dictionaryRepresentation().keys
    where key.hasPrefix("download.total.") || key.hasPrefix("download.paused.") {
      defaults.removeObject(forKey: key)
    }
    let documents = rootDirectory.deletingLastPathComponent()
    DispatchQueue.global(qos: .utility).async {
      let fm = FileManager.default
      for file in (try? fm.contentsOfDirectory(at: documents, includingPropertiesForKeys: nil)) ?? []
      where file.pathExtension == "part" || file.lastPathComponent == "activeDownloads.plist" {
        try? fm.removeItem(at: file)
      }
    }
  }

  // MARK: - Helpers

  static func sanitize(_ id: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
    let cleaned = String(id.unicodeScalars.map { allowed.contains($0) && $0.isASCII ? Character($0) : "_" })
    return cleaned.isEmpty ? "download" : cleaned
  }

  /// "<downloadID>/<fileID>" -> parts (the download id never contains "/").
  static func parse(_ description: String?) -> (String, String)? {
    guard let description, let slash = description.firstIndex(of: "/") else { return nil }
    return (String(description[..<slash]), String(description[description.index(after: slash)...]))
  }

  // MARK: - URLSessionDownloadDelegate (delegate queue)

  public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                         didFinishDownloadingTo location: URL) {
    guard let (downloadID, fileID) = Self.parse(downloadTask.taskDescription) else { return }
    let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
    let size = HLSDownloadManifest<Meta>.fileSize(location)
    // Never store an error page: only a non-empty 2xx body counts.
    guard (200..<300).contains(status), size > 0 else {
      moveResults[downloadTask.taskIdentifier] = .failed(status: status)
      return
    }
    // The temp file disappears when this method returns, so the move must happen right here.
    let destination = rootDirectory.appendingPathComponent(downloadID).appendingPathComponent(fileID)
    let fm = FileManager.default
    do {
      // No intermediate directories are created: a missing folder means the download was cancelled.
      guard fm.fileExists(atPath: destination.deletingLastPathComponent().path) else {
        moveResults[downloadTask.taskIdentifier] = .cancelled
        return
      }
      if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
      try fm.moveItem(at: location, to: destination)
      moveResults[downloadTask.taskIdentifier] = .saved(size)
    } catch {
      Logger.kit.error("[DOWNLOAD] could not store \(fileID): \(error)")
      moveResults[downloadTask.taskIdentifier] = Self.isOutOfSpace(error) ? .diskFull : .failed(status: nil)
    }
  }

  public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let (downloadID, fileID) = Self.parse(task.taskDescription) else { return }
    let stored = moveResults.removeValue(forKey: task.taskIdentifier)
    let outcome: TaskOutcome
    if let error {
      outcome = (error as? URLError)?.code == .cancelled ? .cancelled : .failed(status: nil)
      if case .failed = outcome { Logger.kit.error("[DOWNLOAD] \(fileID) failed: \(error.localizedDescription)") }
    } else {
      outcome = stored ?? .failed(status: nil)
    }
    DispatchQueue.main.async {
      self.handle(outcome, downloadID: downloadID, fileID: fileID, task: task)
    }
  }

  public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    DispatchQueue.main.async {
      self.hasDeliveredBackgroundEvents = true
      self.releaseBackgroundEventsIfIdle()
    }
  }
}
