//
//  DownloadActivity.swift
//  KinoPubAppleClient
//
//  Downloads outside the app (iPhone, iPad): a continued processing task keeps the app running while something is being
//  downloaded, and the system shows its progress as a Live Activity (Lock Screen, Dynamic Island). The files themselves
//  belong to a background session, so they keep coming when the system ends the task too; then without the activity.
//  After the fork by Vladimir Anisimov.
//

#if os(iOS) && !targetEnvironment(macCatalyst)
import BackgroundTasks
import Combine
import UIKit
import OSLog
import KinoPubKit
import KinoPubLogging

@MainActor
final class DownloadActivity {
  static let shared = DownloadActivity()

  private var manager: DownloadManager<DownloadMeta>?
  private var task: BGContinuedProcessingTask?
  /// Submitted, not started by the system yet.
  private var pendingIdentifier: String?
  /// The system refused; asked again when the app comes back to the screen, not on every segment.
  private var isRefused = false
  private var batch = DownloadBatchProgress()
  private var managerBag = Set<AnyCancellable>()
  private var progressBag: [AnyCancellable] = []
  private let changes = PassthroughSubject<Void, Never>()
  private var launchAssertion = UIBackgroundTaskIdentifier.invalid

  private init() {}

  func start(manager: DownloadManager<DownloadMeta>) {
    guard self.manager == nil else { return }
    self.manager = manager
    manager.$activeDownloads
      .receive(on: DispatchQueue.main)
      .sink { [weak self] downloads in self?.follow(downloads) }
      .store(in: &managerBag)
    manager.$isOnMeteredNetwork
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.changes.send() }
      .store(in: &managerBag)
    // A segment ends several times a second.
    changes
      .throttle(for: .seconds(1), scheduler: DispatchQueue.main, latest: true)
      .sink { [weak self] in self?.update() }
      .store(in: &managerBag)
    let center = NotificationCenter.default
    center.publisher(for: UIApplication.didBecomeActiveNotification)
      .sink { [weak self] _ in
        self?.isRefused = false
        self?.changes.send()
      }
      .store(in: &managerBag)
    // Last moment to ask: a task can only be submitted by an app on screen.
    center.publisher(for: UIApplication.willResignActiveNotification)
      .sink { [weak self] _ in self?.update() }
      .store(in: &managerBag)
    center.publisher(for: UIApplication.didEnterBackgroundNotification)
      .sink { [weak self] _ in self?.holdForPreparation() }
      .store(in: &managerBag)
  }

  // MARK: - Following the downloads

  private func follow(_ downloads: [String: Download<DownloadMeta>]) {
    progressBag = downloads.values.map { download in
      download.objectWillChange.sink { [weak self] _ in self?.changes.send() }
    }
    changes.send()
  }

  /// What is being transferred now: not paused, not failed, not held until Wi-Fi.
  private var running: [Download<DownloadMeta>] {
    guard let manager else { return [] }
    let waitsForWiFi = manager.isWiFiOnly && manager.isOnMeteredNetwork
    return manager.activeDownloads.values
      .filter { $0.state == .inProgress || $0.state == .queued }
      .filter { !waitsForWiFi || manager.cellularAllowed.contains($0.id) }
      .sorted { $0.id < $1.id }
  }

  private func update() {
    guard let manager else { return }
    let running = running
    batch.update(all: manager.activeDownloads.mapValues { Double($0.progress) }, running: Set(running.map(\.id)))
    guard !running.isEmpty else {
      finish()
      return
    }
    if let task {
      show(running, in: task)
    } else if pendingIdentifier == nil, !isRefused, UIApplication.shared.applicationState != .background {
      submit(running)
    }
  }

  // MARK: - The system's task

  private func submit(_ running: [Download<DownloadMeta>]) {
    guard let bundle = Bundle.main.bundleIdentifier else { return }
    // An identifier takes one handler for the life of the process, so each task has its own.
    let identifier = "\(bundle).downloads.\(UUID().uuidString)"
    let isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
      MainActor.assumeIsolated {
        guard let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: false) }
        DownloadActivity.shared.run(task)
      }
    }
    guard isRegistered else {
      isRefused = true
      Logger.app.error("[DOWNLOAD] the activity's identifier is not permitted")
      return
    }
    let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title(of: running),
                                                   subtitle: subtitle(of: running))
    // Queued rather than refused when the system is busy; a request that never started is cancelled in `finish()`.
    request.strategy = .queue
    do {
      try BGTaskScheduler.shared.submit(request)
      pendingIdentifier = identifier
    } catch {
      isRefused = true
      Logger.app.error("[DOWNLOAD] no activity: \(error)")
    }
  }

  private func run(_ task: BGContinuedProcessingTask) {
    pendingIdentifier = nil
    self.task = task
    task.progress.totalUnitCount = 10_000
    // The system needs its resources back, or the person closed the activity: the background session goes on alone.
    task.expirationHandler = {
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          guard DownloadActivity.shared.task === task else { return }
          Logger.app.info("[DOWNLOAD] the activity ended before the downloads")
          DownloadActivity.shared.task = nil
          task.setTaskCompleted(success: false)
        }
      }
    }
    Logger.app.info("[DOWNLOAD] activity started")
    update()
  }

  private func show(_ running: [Download<DownloadMeta>], in task: BGContinuedProcessingTask) {
    // Never 100 % here: the last check of the files is still ahead.
    task.progress.completedUnitCount = Int64(min(batch.fraction, 0.999) * Double(task.progress.totalUnitCount))
    let title = title(of: running), subtitle = subtitle(of: running)
    if task.title != title || task.subtitle != subtitle { task.updateTitle(title, subtitle: subtitle) }
  }

  /// Nothing runs any more: everything is on the device, or the rest is paused, failed or waits for Wi-Fi.
  private func finish() {
    if let pendingIdentifier {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: pendingIdentifier)
      self.pendingIdentifier = nil
    }
    if let task {
      self.task = nil
      let left = manager.map { Array($0.activeDownloads.values) } ?? []
      // «Скачано» only when everything really arrived: cancelling the last download also empties the list.
      let done = batch.isComplete && left.isEmpty
      if done {
        task.progress.completedUnitCount = task.progress.totalUnitCount
        task.updateTitle(task.title, subtitle: String(localized: "DownloadActivity_Done"))
      }
      // Paused, failed or held until Wi-Fi is not a success.
      task.setTaskCompleted(success: done)
    }
    isRefused = false
    batch = DownloadBatchProgress()
    releaseAssertion()
  }

  // MARK: - Leaving right after «Скачать»

  /// The list of files is still being fetched: a few seconds more, so that all of them get into the background session.
  private func holdForPreparation() {
    guard launchAssertion == .invalid, !running.isEmpty else { return }
    launchAssertion = UIApplication.shared.beginBackgroundTask(withName: "downloads.prepare") {
      MainActor.assumeIsolated { DownloadActivity.shared.releaseAssertion() }
    }
  }

  private func releaseAssertion() {
    guard launchAssertion != .invalid else { return }
    UIApplication.shared.endBackgroundTask(launchAssertion)
    launchAssertion = .invalid
  }

  // MARK: - Texts

  /// «Пацаны · С2 · Э5», or «Загружается · 3».
  private func title(of running: [Download<DownloadMeta>]) -> String {
    guard running.count == 1, let meta = running.first?.metadata else {
      return String(localized: "Downloads_ActiveCount \(running.count)")
    }
    guard let season = meta.metadata.season, let episode = meta.metadata.video else { return meta.groupTitle }
    return "\(meta.groupTitle) · \(EpisodeLabel.short(season: season, episode: episode))"
  }

  /// «1,2 ГБ из 2,7 ГБ»; «Ожидание» before the first file.
  private func subtitle(of running: [Download<DownloadMeta>]) -> String {
    let written = running.reduce(0) { $0 + $1.writtenBytes }
    let total = running.reduce(0) { $0 + max($1.totalBytes, $1.writtenBytes) }
    guard written > 0 else { return String(localized: "Download_Waiting") }
    return String(localized: "DownloadActivity_Size \(format(written)) \(format(total))")
  }

  private func format(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
}
#endif
