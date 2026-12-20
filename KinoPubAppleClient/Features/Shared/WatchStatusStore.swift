//
//  WatchStatusStore.swift
//  KinoPubAppleClient
//
//  Feeds the poster marks (`CardStatusOverlay`) from what is already on the device: the saved "Continue" shelf,
//  the marks each title page saw last time, the downloads. Never asks the server and never waits for it.
//  Coverage is partial on purpose (old watched titles stay unmarked): a missing mark claims nothing.
//

import Foundation
import KinoPubUI
import Observation
import KinoPubBackend
import KinoPubKit

extension Notification.Name {
  /// Something a poster mark is built from has changed (Continue shelf saved, a download finished or was removed).
  static let watchStatusSourcesChanged = Notification.Name("watchStatusSourcesChanged")
}

@MainActor
@Observable
final class WatchStatusStore {

  static let shared = WatchStatusStore()
  static let enabledKey = "cards.showWatchStatus"

  private(set) var index: [Int: WatchStatus] = [:]
  @ObservationIgnored private var facts: [Int: TitleWatchFact] = [:]
  @ObservationIgnored private let factsCache = SnapshotCache<[Int: TitleWatchFact]>(name: "watchFacts", maxAge: 180 * 24 * 3600)
  @ObservationIgnored private let continueCache = SnapshotCache<[ContinueItem]>(name: "continue", maxAge: 3 * 24 * 3600)
  @ObservationIgnored var downloadsDatabase: DownloadedFilesDatabase<DownloadMeta>?
  @ObservationIgnored private var observer: NSObjectProtocol?

  private init() {
    facts = factsCache.load(accountKey: RecoAccountEpoch.current())?.value ?? [:]
    observer = NotificationCenter.default.addObserver(forName: .watchStatusSourcesChanged, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.reload() }
    }
  }

  /// What a poster shows for `id`; nil when nothing is known. (The Profile switch is applied at the root.)
  func status(for id: Int) -> WatchStatus? { index[id] }

  /// Called by the title page after it read the marks from the server: it knows the whole title.
  func record(id: Int, fact: TitleWatchFact) {
    guard facts[id].map({ $0.watchedEpisodes != fact.watchedEpisodes || $0.totalEpisodes != fact.totalEpisodes || $0.watched != fact.watched }) ?? true else { return }
    facts[id] = fact
    factsCache.save(facts, accountKey: RecoAccountEpoch.current())
    reload()
  }

  func reload() {
    let account = RecoAccountEpoch.current()
    var inProgress: [Int: Double?] = [:]
    for item in continueCache.load(accountKey: account)?.value ?? [] where !item.isNext {
      inProgress[item.id] = item.progress
    }
    let downloaded = Set((downloadsDatabase?.readData() ?? [])
      .filter { FileManager.default.fileExists(atPath: $0.localFileURL.path) }
      .map(\.metadata.id)) // DownloadMeta.id is the title's id
    var built = WatchStatusIndex.build(inProgress: inProgress, facts: facts, downloaded: downloaded)
    #if DEBUG
    built.merge(DesignFixtures.statuses()) { _, fixture in fixture }
    #endif
    if built != index { index = built }
  }

  /// Logout / account switch: marks belong to one login.
  func wipe() {
    facts = [:]
    index = [:]
  }
}

extension WatchStatusStore: WatchStatusSource {}
