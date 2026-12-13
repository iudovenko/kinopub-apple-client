//
//  PlayerManager.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 3.08.2023.
//

import Foundation
import SwiftUI
import Combine
import KinoPubBackend
import KinoPubKit
import AVFoundation
import KinoPubLogging
import OSLog

enum WatchMode {
  case media
  case trailer
}

class PlayerManager: ObservableObject {
  
  @Published var isPlaying: Bool = false
  @Published var watchMark: WatchData?
  @Published var continueTime: TimeInterval?
  @Published var isBuffering: Bool = false
  /// Set once automatic recovery gave up; the UI then offers a manual retry.
  @Published var playbackFailed: Bool = false
  /// `true` while the item being played is a series episode with a successor.
  @Published var hasNextEpisode: Bool = false

  /// Qualities offered by the current stream (empty for trailers / downloaded files / single-quality items).
  @Published var qualities: [String] = []
  /// `nil` means automatic (device + network based) choice.
  @Published var selectedQuality: String?

  static let autoplayDefaultsKey = "autoplayNextEpisode"
  private var endObserver: NSObjectProtocol?

  private var statusObservation: NSKeyValueObservation?
  private var bufferingObservation: NSKeyValueObservation?
  private var stallObserver: NSObjectProtocol?
  private var failObserver: NSObjectProtocol?
  private var retryCount = 0
  private var currentURL: URL?
  /// Seconds of media the player may download ahead of the playhead, to ride out short backend / network hiccups.
  private let forwardBuffer: TimeInterval = 40
  
  lazy var player: AVPlayer = {
    let url = fileURL
    currentURL = url
    hasNextEpisode = (playItem as? Episode)?.nextEpisode != nil
    let player = AVPlayer(playerItem: makeItem(url: url))
    player.automaticallyWaitsToMinimizeStalling = true
    // AirPlay: hand the stream over to the TV / receiver instead of only mirroring the screen.
    // Offline copies are served on this device's loopback, which an AirPlay receiver cannot reach: mirror instead.
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    player.usesExternalPlaybackWhileExternalScreenIsActive = true
    return player
  }()
  private var playerTimeObserver: PlayerTimeObserver?
  private var playItem: any PlayableItem
  private var watchMode: WatchMode
  private var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>
  private var rateObservation: NSKeyValueObservation?
  private var actionsService: UserActionsService
  
  private var fileURL: URL {
    switch watchMode {
    case .media:
      let downloadedFiles = downloadedFilesDatabase.readData()
      // Offline copy: the local HLS master (or a legacy mp4), resolved against the current Documents directory.
      if let file = downloadedFiles?.first(where: { $0.metadata.id == playItem.id && $0.metadata.metadata == playItem.metadata }),
         FileManager.default.fileExists(atPath: file.localFileURL.path),
         let url = file.playbackURL {
        return url
      }
      if let quality = selectedQuality,
         let file = playItem.files.first(where: { $0.quality == quality }),
         let url = URL(string: file.url.hls4) {
        return url
      }
      return URL(string: BestVideoQualityFinder.findBestURL(for: playItem.files)) ?? Self.invalidURL
    case .trailer:
      return URL(string: playItem.trailer?.url ?? "") ?? Self.invalidURL
    }
  }
  
  /// Fallback so a missing stream URL ends in the player's error state instead of a crash.
  private static let invalidURL = URL(string: "about:blank")!

  init(playItem: any PlayableItem,
       watchMode: WatchMode,
       downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>,
       actionsService: UserActionsService) {
    Self.activatePlaybackAudioSession()
    self.playItem = playItem
    self.watchMode = watchMode
    self.actionsService = actionsService
    self.downloadedFilesDatabase = downloadedFilesDatabase
    rateObservation = player.observe(\.rate, options: [.new]) { [weak self] player, _ in
      DispatchQueue.main.async {
        self?.isPlaying = player.rate > 0
      }
    }
    
    observeItem()
    bufferingObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
      DispatchQueue.main.async {
        self?.isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if player.timeControlStatus == .playing { self?.retryCount = 0 }
      }
    }

    playerTimeObserver = PlayerTimeObserver(player: player, period: 10.0, timeUpdateHandler: { [weak self] time in
      self?.saveWatchMark(time: time)
    })
    refreshQualities()
  }

  // MARK: - Quality

  /// Offers a manual quality choice (e.g. 4K, which the automatic pick never selects) for streamed media.
  private func refreshQualities() {
    let isLocal = currentURL?.isFileURL == true || LocalHLSServer.isLocal(currentURL)
    var seen = Set<String>()
    let list = watchMode == .media && !isLocal ? playItem.files.map(\.quality).filter { seen.insert($0).inserted } : []
    qualities = list.count > 1 ? list : []
    if let selectedQuality, !qualities.contains(selectedQuality) { self.selectedQuality = nil }
  }

  /// Switches the stream to the chosen quality (nil = automatic) and keeps the playback position.
  func selectQuality(_ quality: String?) {
    guard quality != selectedQuality else { return }
    selectedQuality = quality
    let position = player.currentTime()
    let url = fileURL
    currentURL = url
    retryCount = 0
    player.replaceCurrentItem(with: makeItem(url: url))
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    observeItem()
    Task { @MainActor in
      if position.isValid && position.seconds > 1 { await player.seek(to: position) }
      player.play()
    }
  }
  
  /// `.playback` + the `audio` background mode keep playback (and AirPlay) alive when the device is locked,
  /// and make sound ignore the silent switch like any video app.
  private static func activatePlaybackAudioSession() {
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .moviePlayback)
      try session.setActive(true)
    } catch {
      Logger.app.error("Audio session setup failed: \(error.localizedDescription, privacy: .public)")
    }
    #endif
  }

  // MARK: - Item, buffering & recovery

  private func makeItem(url: URL) -> AVPlayerItem {
    let item = AVPlayerItem(url: url)
    item.preferredForwardBufferDuration = forwardBuffer
    return item
  }

  /// Watches the current item for failures / stalls and loads its audio tracks once it is ready.
  private func observeItem() {
    statusObservation = nil
    if let stallObserver { NotificationCenter.default.removeObserver(stallObserver) }
    if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
    if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    guard let item = player.currentItem else { return }

    statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
      DispatchQueue.main.async {
        switch item.status {
        case .readyToPlay: self?.playbackFailed = false
        case .failed:
          Logger.app.error("Player item failed: \(String(describing: item.error), privacy: .public)")
          self?.recover()
        default: break
        }
      }
    }
    stallObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemPlaybackStalled, object: item, queue: .main) { [weak self] _ in
      Logger.app.error("Playback stalled")
      self?.player.play()
    }
    endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
      self?.playNextEpisodeIfNeeded()
    }
    failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
      self?.recover()
    }
  }

  /// Rebuilds the item at the same position, with growing delays; after 3 attempts asks the user to retry.
  private func recover() {
    guard retryCount < 3, currentURL != nil else {
      playbackFailed = true
      return
    }
    retryCount += 1
    // Recomputed: the loopback server of an offline copy may be listening on another port after a restart.
    let url = fileURL
    currentURL = url
    let position = player.currentTime()
    let delay = UInt64(retryCount) * 2_000_000_000
    Task { @MainActor in
      try? await Task.sleep(nanoseconds: delay)
      player.replaceCurrentItem(with: makeItem(url: url))
      player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
      observeItem()
      if position.isValid && position.seconds > 1 { await player.seek(to: position) }
      player.play()
    }
  }

  func retryPlayback() {
    retryCount = 0
    playbackFailed = false
    recover()
  }

  // MARK: - Autoplay

  private var autoplayEnabled: Bool {
    UserDefaults.standard.object(forKey: Self.autoplayDefaultsKey) as? Bool ?? true
  }

  /// When an episode ends and autoplay is on, continues with the next episode in the same player.
  private func playNextEpisodeIfNeeded() {
    guard watchMode == .media, autoplayEnabled,
          let next = (playItem as? Episode)?.nextEpisode else { return }
    playItem = next
    hasNextEpisode = next.nextEpisode != nil
    retryCount = 0
    playbackFailed = false
    continueTime = nil
    let url = fileURL
    currentURL = url
    player.replaceCurrentItem(with: makeItem(url: url))
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    observeItem()
    refreshQualities()
    player.play()
  }

  // MARK: - Watch marks
  
  func saveWatchMark(time: TimeInterval) {
    Task.detached(priority: .utility) { [unowned self] in
      do {
        try await self.actionsService.markWatch(id: playItem.metadata.id, 
                                                time: Int(time), video: playItem.metadata.video,
                                                season: playItem.metadata.season)
      } catch {
        Logger.app.error("Failed to save watch mark: \(error)")
      }
    }
  }
  
  func fetchWatchMark() async {
    do {
      watchMark = try await actionsService.fetchWatchMark(id: playItem.metadata.id, video: playItem.metadata.video, season: playItem.metadata.season)
      if let watchMark {
        let remoteContinueTime = watchMark.item.videos?.first?.time ?? watchMark.item.seasons?.first?.episodes.first?.time
        self.continueTime = remoteContinueTime ?? 0 > 0 ? remoteContinueTime : nil
      }
    } catch {
      Logger.app.error("Failed to fetch watch mark: \(error)")
    }
  }
  
  // MARK: - Continue watching
  
  func seekToContinueWatching() {
    guard let continueTime else {
      return
    }
    
    let seekTime = CMTime(seconds: continueTime, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
    player.seek(to: seekTime)
    
    self.continueTime = nil
  }
  
  func cancelContinueWatching() {
    self.continueTime = nil
  }
  
}
