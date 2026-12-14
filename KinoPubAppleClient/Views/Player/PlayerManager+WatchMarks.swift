//
//  PlayerManager+WatchMarks.swift
//  KinoPubAppleClient
//
//  Watch mark and finished-item bookkeeping.
//

import Foundation
import SwiftUI
import Combine
import KinoPubBackend
import KinoPubKit
import KinoPubUI
import AVFoundation
import KinoPubPlayer
import KinoPubLogging
import OSLog

extension PlayerManager {
  // MARK: - Watch marks

  /// Saves `time` for the item playing right now. The metadata is read here, on the main thread, so a save that
  /// is still in flight after an episode switch cannot land on the next episode; the task does not retain `self`.
  func saveWatchMark(time: TimeInterval) {
    guard watchMode == .media, time.isFinite else { return }
    let meta = Self.watchMetadata(of: playItem)
    let service = actionsService
    Task(priority: .utility) {
      do {
        try await service.markWatch(id: meta.id, time: Int(time), video: meta.video, season: meta.season)
      } catch {
        Logger.app.error("Failed to save watch mark: \(error)")
      }
    }
  }

  func saveCurrentPosition() {
    let position = player.currentTime().seconds
    guard PlayerClosePolicy.shouldSavePosition(position, startedOver: startedOver) else { return }
    saveWatchMark(time: position)
  }

  /// The watch-data entry of the played video (matched by season / number, falling back to the first one).
  static func entry(in data: WatchData, for meta: WatchingMetadata) -> WatchData.WatchDataVideoItem? {
    if let seasons = data.item.seasons, !seasons.isEmpty {
      let season = seasons.first { $0.number == meta.season } ?? seasons.first
      return season?.episodes.first { $0.number == meta.video } ?? season?.episodes.first
    }
    let videos = data.item.videos
    return videos?.first { $0.number == meta.video } ?? videos?.first
  }
}
