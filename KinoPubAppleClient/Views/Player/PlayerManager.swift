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
import KinoPubUI
import AVFoundation
import KinoPubPlayer
import KinoPubLogging
import OSLog

enum WatchMode {
  case media
  case trailer
}

/// Content of the "next episode" card shown near the end of an episode.
struct NextEpisodeOffer: Equatable {
  let title: String
  let season: Int?
  let episode: Int
  /// Whole seconds left until the current episode ends.
  let secondsLeft: Int
  /// Fraction of the countdown ring still filled (1 → 0).
  let progress: Double
  /// `true`: the next episode starts by itself when the countdown ends.
  let autoplay: Bool
}

/// Owns the `AVPlayer` of one player screen. All state is touched on the main thread:
/// KVO hops to main, notifications and the periodic observer use the main queue, async work runs in `@MainActor` tasks.
class PlayerManager: ObservableObject {

  @Published var isPlaying: Bool = false
  @Published var watchMark: WatchData?
  /// Position playback was automatically resumed from; while set, the "start over" capsule is visible.
  @Published var resumedFrom: TimeInterval?
  @Published var isBuffering: Bool = false
  /// Set once automatic recovery gave up; the UI then offers a manual retry.
  @Published var playbackFailed: Bool = false
  /// `true` while the item being played is a series episode with a successor.
  @Published var hasNextEpisode: Bool = false
  /// Non-nil while the "next episode" card should be visible.
  @Published var nextEpisodeOffer: NextEpisodeOffer?
  @Published var isPictureInPictureActive: Bool = false
  /// Sleep timer state; changes only through `setSleepTimer`.
  @Published private(set) var sleepTimer = SleepTimerState()
  /// "Skip intro" is on offer (early part of an episode, see `IntroSkipPolicy`).
  @Published private(set) var introSkipOffered = false
  /// Transient feedback of a seek / speed gesture; cleared by the view after a moment.
  @Published var gestureHUD: GestureHUD?
  private var introSkipped = false
  private var seekAccumulator = SeekAccumulator()
  private var speedBoost = SpeedBoostGuard()
  private let introPolicy = IntroSkipPolicy()
  private let introMemory = IntroSkipMemory()
  /// The item played to its end and nothing follows automatically: the end card is offered.
  /// Only set by the end-of-item notification, so pausing close to the end never shows it.
  @Published var playbackEnded: Bool = false

  /// Qualities offered by the current stream (empty for trailers / downloaded files / single-quality items).
  @Published var qualities: [String] = []
  /// `nil` means automatic (device + network based) choice.
  @Published var selectedQuality: String?

  static let autoplayDefaultsKey = "autoplayNextEpisode"

  private var endObserver: NSObjectProtocol?
  private var statusObservation: NSKeyValueObservation?
  private var bufferingObservation: NSKeyValueObservation?
  private var rateObservation: NSKeyValueObservation?
  private var defaultRateObservation: NSKeyValueObservation?
  private var stallObserver: NSObjectProtocol?
  private var failObserver: NSObjectProtocol?
  private var selectionObserver: NSObjectProtocol?
  private var timeObserverToken: Any?
  private var retryCount = 0
  private var currentURL: URL?
  /// Seconds of media the player may download ahead of the playhead, to ride out short backend / network hiccups.
  private let forwardBuffer: TimeInterval = 40

  // Start / resume
  private var started = false
  /// Set by `stop()` (the screen closed): nothing may start playback any more, late async work included.
  private var stopped = false
  /// The audio session reference taken in `init` was handed back (`stop()` outside Picture in Picture, or `deinit`).
  private var audioSessionReleased = false
  /// "Start over" was used: the position is stored on close however early it is (0 included).
  private var startedOver = false
  /// Audio session setup, started in `init` off the main thread; the first `play()` waits for it.
  private let audioSessionReady: Task<Void, Never>
  /// `true` between `start()` (or an episode switch) and the first `play()`, which waits for the watch mark.
  private var awaitingFirstPlay = false
  /// Applied once the current item is ready: seeking earlier is not allowed by AVFoundation.
  private var pendingSeek: TimeInterval?
  /// Incremented for every new episode, so late async results for the previous one are dropped.
  private var itemGeneration = 0

  // Periodic tick
  private var lastSavedPosition: TimeInterval = 0
  private var lastTickPosition: TimeInterval?
  /// Programmatic seeks are not user scrubbing (which dismisses the "start over" capsule).
  private var ignoreJumpsUntil: Date = .distantPast

  // Next episode
  private let countdown = NextEpisodeCountdown()
  /// The user closed the card for the current episode: no card and no automatic switch until they seek back.
  private var nextOfferDismissed = false
  /// Items already marked as watched in this session (by their watch-mark metadata).
  private var finishedItems = Set<WatchingMetadata>()
  /// The next downloaded episode of the show (from disk, works offline). May skip episodes that are not downloaded.
  private var downloadedNext: UpNext?
  /// The episode that really follows in the catalog: its downloaded copy if there is one, otherwise the stream.
  private var catalogNext: UpNext?
  /// Every episode of the show in playback order (from the item that opened the player or fetched once by id).
  private var catalogEpisodes: [Episode]?
  private var catalogRequested = false
  /// Playhead position when the end card was triggered.
  private var endedAt: TimeInterval?

  private let selectionMemory = MediaSelectionMemory()
  /// Selection groups of the current item, loaded when it became ready.
  private var audibleGroup: AVMediaSelectionGroup?
  private var legibleGroup: AVMediaSelectionGroup?

  lazy var player: AVPlayer = {
    let url = fileURL
    currentURL = url
    let player = AVPlayer(playerItem: makeItem(url: url))
    player.automaticallyWaitsToMinimizeStalling = true
    // AirPlay: hand the stream over to the TV / receiver instead of only mirroring the screen.
    // Offline copies are served on this device's loopback, which an AirPlay receiver cannot reach: mirror instead.
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    player.usesExternalPlaybackWhileExternalScreenIsActive = true
    // `play()` starts at `defaultRate`, so the remembered speed survives quality switches, retries and episode changes.
    player.defaultRate = PlaybackSpeedPreference.load()
    return player
  }()
  private var playItem: any PlayableItem
  private var watchMode: WatchMode
  private var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>
  private var actionsService: UserActionsService
  private let contentService: VideoContentService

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
       actionsService: UserActionsService,
       contentService: VideoContentService = AppContext.shared.contentService) {
    audioSessionReady = PlaybackAudioSession.acquire()
    self.playItem = playItem
    self.watchMode = watchMode
    self.actionsService = actionsService
    self.contentService = contentService
    self.downloadedFilesDatabase = downloadedFilesDatabase
    rateObservation = player.observe(\.rate, options: [.new]) { [weak self] player, _ in
      DispatchQueue.main.async {
        guard let self else { return }
        let rate = player.rate
        self.isPlaying = rate > 0
        if rate > 0, self.playbackEnded { self.playbackEnded = false }
        // Whatever changed the speed (the native AVKit menu included), remember it.
        if self.speedBoost.shouldPersist(rate: rate), PlaybackSpeedPreference.save(rate) { player.defaultRate = rate }
      }
    }
    // A speed picked while paused may only change `defaultRate`.
    defaultRateObservation = player.observe(\.defaultRate, options: [.new]) { [weak self] player, _ in
      DispatchQueue.main.async {
        guard self?.speedBoost.isBoosting != true else { return }
        PlaybackSpeedPreference.save(player.defaultRate)
      }
    }

    observeItem()
    bufferingObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
      DispatchQueue.main.async {
        self?.isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if player.timeControlStatus == .playing { self?.retryCount = 0 }
      }
    }

    let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
    timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
      self?.tick(time.seconds)
    }
    refreshQualities()
    resolveUpNext()
  }

  deinit {
    if let timeObserverToken { player.removeTimeObserver(timeObserverToken) }
    for observer in [endObserver, stallObserver, failObserver, selectionObserver].compactMap({ $0 }) {
      NotificationCenter.default.removeObserver(observer)
    }
    statusObservation?.invalidate()
    bufferingObservation?.invalidate()
    rateObservation?.invalidate()
    defaultRateObservation?.invalidate()
    player.pause()
    if !audioSessionReleased { PlaybackAudioSession.release(after: audioSessionReady) }
  }

  // MARK: - Start / stop

  /// Called when the screen appears: waits briefly for the saved position, resumes there and starts playback.
  func start() {
    // Closed: the screen may still be on the way out (or back on macOS), the sound must not come back.
    guard !stopped else { return }
    guard !started else {
      // Back on screen (e.g. after a sheet): just keep playing.
      player.play()
      return
    }
    started = true
    // The category must be set before the first `play()`; the setup itself runs off the main thread.
    let sessionReady = audioSessionReady
    Task { @MainActor [weak self] in
      await sessionReady.value
      self?.beginPlayback()
    }
  }

  /// Called when the screen goes away: stores the position (or marks the item watched near its end), stops the
  /// sound for good and cancels every pending start / retry / episode switch.
  func stop() {
    guard !stopped else { return }
    if watchMode == .media {
      let position = player.currentTime().seconds
      let duration = currentDuration ?? (playItem as? Episode).map { TimeInterval($0.duration) }
      if PlayerClosePolicy.isFinished(position: position, duration: duration, countdownVisible: nextEpisodeOffer != nil) {
        markFinished(playItem, duration: currentDuration)
      } else {
        saveCurrentPosition()
      }
    }
    stopped = true
    awaitingFirstPlay = false
    pendingSeek = nil
    // Late watch-mark answers, delayed first plays and recovery retries check the generation.
    itemGeneration += 1
    player.pause()
    // Picture in Picture may still own the sound: the session is then handed back in `deinit`.
    if !isPictureInPictureActive, !audioSessionReleased {
      audioSessionReleased = true
      PlaybackAudioSession.release(after: audioSessionReady)
    }
  }

  /// The screen is covered but not closed: stores the position and pauses; `start()` resumes.
  func pause() {
    guard !stopped else { return }
    saveCurrentPosition()
    player.pause()
  }

  /// Plays the current item once its watch mark is known, or after 2 s at the latest (offline the request just fails).
  private func beginPlayback() {
    guard !stopped else { return }
    guard watchMode == .media else {
      player.play()
      return
    }
    awaitingFirstPlay = true
    let generation = itemGeneration
    let meta = Self.watchMetadata(of: playItem)
    let service = actionsService
    let episodeDuration = (playItem as? Episode).map { TimeInterval($0.duration) }

    Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(2))
      guard let self, generation == self.itemGeneration else { return }
      self.playIfAwaiting()
    }
    Task { @MainActor [weak self] in
      let data: WatchData?
      do {
        data = try await service.fetchWatchMark(id: meta.id, video: meta.video, season: meta.season)
      } catch {
        Logger.app.error("Failed to fetch watch mark: \(error)")
        data = nil
      }
      guard let self, generation == self.itemGeneration else { return }
      self.watchMark = data
      let saved = data.flatMap { Self.entry(in: $0, for: meta) }?.time
      let duration = self.currentDuration ?? episodeDuration
      // A late answer must not yank the user back if they already scrubbed or watched a while.
      let position = self.player.currentTime().seconds
      if let resume = ResumePolicy.resumeTime(saved: saved, duration: duration),
         !position.isFinite || position < 15 {
        self.seekWhenReady(to: resume)
        self.resumedFrom = resume
        self.resumedFromAtStart = resume
      }
      self.playIfAwaiting()
    }
  }

  private func playIfAwaiting() {
    guard awaitingFirstPlay, !stopped else { return }
    awaitingFirstPlay = false
    player.play()
  }

  // MARK: - Start over capsule

  /// "Start over": jumps back to the beginning and hides the capsule.
  func startOver() {
    resumedFrom = nil
    pendingSeek = nil
    startedOver = true
    lastSavedPosition = 0
    seekWhenReady(to: 0)
    // The server must forget the old position right away, even if the screen is closed within the first minute.
    saveWatchMark(time: 0)
    player.play()
  }

  func dismissStartOver() {
    resumedFrom = nil
  }

  // MARK: - Seeking

  private func seekWhenReady(to seconds: TimeInterval) {
    if player.currentItem?.status == .readyToPlay {
      performSeek(to: seconds)
    } else {
      pendingSeek = seconds
    }
  }

  /// Programmatic seek (only once the item is ready). The jump it causes is not taken for user scrubbing,
  /// however long the seek takes on a slow stream.
  private func performSeek(to seconds: TimeInterval) {
    ignoreJumpsUntil = .distantFuture
    player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600)) { [weak self] _ in
      DispatchQueue.main.async {
        self?.lastTickPosition = nil
        self?.ignoreJumpsUntil = Date().addingTimeInterval(1)
      }
    }
  }

  /// Applies the seek requested before the item was ready. A resume position is checked again now that the
  /// duration is known (movies have no duration up front), so playback never resumes into the credits.
  private func applyPendingSeek() {
    guard let target = pendingSeek else { return }
    pendingSeek = nil
    if let resumedFrom, resumedFrom == target,
       ResumePolicy.resumeTime(saved: target, duration: currentDuration) == nil {
      self.resumedFrom = nil
      return
    }
    performSeek(to: target)
  }

  /// Duration of the current item once known.
  private var currentDuration: TimeInterval? {
    guard let duration = player.currentItem?.duration.seconds, duration.isFinite, duration > 0 else { return nil }
    return duration
  }

  // MARK: - Periodic tick

  private func tick(_ position: TimeInterval) {
    guard position.isFinite else { return }

    // Watch mark every 10 s of movement past the first minute (same cadence as before).
    if watchMode == .media, position > 60, abs(position - lastSavedPosition) >= 10 {
      lastSavedPosition = position
      saveWatchMark(time: position)
    }

    // Scrubbing counts as interaction with the player: the "start over" offer is no longer relevant.
    if let last = lastTickPosition, resumedFrom != nil, Date() > ignoreJumpsUntil, abs(position - last) > 3 {
      resumedFrom = nil
    }
    lastTickPosition = position

    // Scrubbed back after the end: the end card is no longer relevant.
    if playbackEnded, let endedAt, position < endedAt - 2 {
      playbackEnded = false
    }
    // The streamed successor depends on the connection, which may have changed.
    let hasNext = watchMode == .media && upNext != nil
    if hasNext != hasNextEpisode { hasNextEpisode = hasNext }

    updateNextEpisodeOffer(position: position)
    updateSleepTimer()
    updateIntroSkip(position: position)
  }

  // MARK: - Sleep timer

  func setSleepTimer(_ option: SleepTimerOption?) {
    var state = SleepTimerState()
    #if DEBUG
    let scale = UserDefaults.standard.double(forKey: "sleepTimerSecondsPerMinute")
    if scale > 0 { state.secondsPerMinute = scale }
    #endif
    state.set(option, now: Date())
    sleepTimer = state
    player.volume = 1
  }

  private func updateSleepTimer() {
    guard sleepTimer.isActive else { return }
    let now = Date()
    if sleepTimer.shouldFire(now: now) {
      player.pause()
      saveCurrentPosition()
      player.volume = 1
      sleepTimer.clear()
    } else {
      player.volume = sleepTimer.fadeVolume(now: now)
    }
  }

  // MARK: - Intro skip

  private var introShowId: Int { Self.watchMetadata(of: playItem).id }

  private func updateIntroSkip(position: TimeInterval) {
    let duration = currentDuration ?? (playItem as? Episode).map { TimeInterval($0.duration) }
    let offered = watchMode == .media && introPolicy.isOffered(position: position, duration: duration,
                                                                 isEpisode: isPlayingEpisode,
                                                                 alreadySkipped: introSkipped,
                                                                 resumedFrom: resumedFromAtStart)
    if offered != introSkipOffered { introSkipOffered = offered }
  }

  /// Where this item started, to tell a resumed episode (no intro to skip) from a fresh one.
  private var resumedFromAtStart: TimeInterval?

  func skipIntro() {
    let position = player.currentTime().seconds
    guard position.isFinite else { return }
    let target = introPolicy.target(from: position, duration: currentDuration,
                                    remembered: introMemory.rememberedTarget(forShow: introShowId))
    introSkipped = true
    introSkipOffered = false
    introMemory.remember(target: target, forShow: introShowId)
    resumedFrom = nil
    performSeek(to: target)
  }

  // MARK: - Gestures

  /// Double tap on the left / right third.
  func doubleTapSeek(zone: SeekZone) {
    let shift = seekAccumulator.register(zone, now: Date())
    guard shift != 0 else { return }
    let delta: TimeInterval = zone == .back ? -10 : 10
    let position = player.currentTime().seconds
    guard position.isFinite else { return }
    resumedFrom = nil
    performSeek(to: SeekClamp.target(position, delta: delta, duration: currentDuration))
    gestureHUD = .seek(seconds: Int(shift))
  }

  func beginSpeedBoost() {
    guard !speedBoost.isBoosting, player.timeControlStatus != .paused else { return }
    speedBoost.begin(currentRate: player.rate)
    player.rate = SpeedBoostGuard.boostRate
    gestureHUD = .speedBoost
  }

  func endSpeedBoost() {
    guard speedBoost.isBoosting else { return }
    let restore = speedBoost.end()
    player.rate = restore
    player.defaultRate = restore
    gestureHUD = nil
  }

  private func updateNextEpisodeOffer(position: TimeInterval) {
    guard watchMode == .media,
          let next = upNext,
          let duration = currentDuration ?? (playItem as? Episode).map({ TimeInterval($0.duration) }) else {
      setNextEpisodeOffer(nil)
      return
    }
    if nextOfferDismissed {
      guard countdown.shouldRearm(currentTime: position, duration: duration) else {
        setNextEpisodeOffer(nil)
        return
      }
      nextOfferDismissed = false
    }
    guard let remaining = countdown.remaining(currentTime: position, duration: duration) else {
      setNextEpisodeOffer(nil)
      return
    }
    setNextEpisodeOffer(NextEpisodeOffer(title: next.title,
                                         season: next.season,
                                         episode: next.episode,
                                         secondsLeft: Int(remaining.rounded(.up)),
                                         progress: countdown.progress(remaining: remaining),
                                         autoplay: autoplayEnabled && !sleepTimer.blocksAutoplay))
  }

  private func setNextEpisodeOffer(_ offer: NextEpisodeOffer?) {
    if offer != nextEpisodeOffer { nextEpisodeOffer = offer }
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
    let position = player.currentTime().seconds
    let url = fileURL
    currentURL = url
    retryCount = 0
    replaceItem(url: url, resumeAt: position)
    player.play()
  }

  // MARK: - Item, buffering & recovery

  private func makeItem(url: URL) -> AVPlayerItem {
    let item = AVPlayerItem(url: url)
    item.preferredForwardBufferDuration = forwardBuffer
    return item
  }

  /// Puts a new item for `url` into the player, optionally continuing at `resumeAt` once it is ready.
  private func replaceItem(url: URL, resumeAt position: TimeInterval?) {
    pendingSeek = nil
    lastTickPosition = nil
    player.replaceCurrentItem(with: makeItem(url: url))
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    observeItem()
    if let position, position.isFinite, position > 1 { seekWhenReady(to: position) }
  }

  /// Watches the current item for failures / stalls / the end, and restores the remembered tracks once it is ready.
  private func observeItem() {
    statusObservation = nil
    for observer in [stallObserver, failObserver, endObserver, selectionObserver].compactMap({ $0 }) {
      NotificationCenter.default.removeObserver(observer)
    }
    selectionObserver = nil
    guard let item = player.currentItem else { return }

    statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
      DispatchQueue.main.async {
        guard let self, self.player.currentItem === item else { return }
        switch item.status {
        case .readyToPlay:
          self.playbackFailed = false
          self.applyPendingSeek()
          self.restoreMediaSelection(for: item)
        case .failed:
          Logger.app.error("Player item failed: \(String(describing: item.error), privacy: .public)")
          self.recover()
        default: break
        }
      }
    }
    stallObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemPlaybackStalled, object: item, queue: .main) { [weak self] _ in
      Logger.app.error("Playback stalled")
      guard let self, !self.stopped else { return }
      self.player.play()
    }
    endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
      self?.handlePlaybackEnded()
    }
    failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
      self?.recover()
    }
  }

  /// Rebuilds the item at the same position, with growing delays; after 3 attempts asks the user to retry.
  private func recover() {
    guard !stopped else { return }
    guard retryCount < 3, currentURL != nil else {
      playbackFailed = true
      return
    }
    retryCount += 1
    let position = player.currentTime().seconds
    let delay = UInt64(retryCount) * 2_000_000_000
    let generation = itemGeneration
    Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: delay)
      guard let self, generation == self.itemGeneration, !self.stopped else { return }
      // Recomputed: the loopback server of an offline copy may be listening on another port after a restart.
      let url = self.fileURL
      self.currentURL = url
      self.replaceItem(url: url, resumeAt: position)
      self.player.play()
    }
  }

  func retryPlayback() {
    retryCount = 0
    playbackFailed = false
    recover()
  }

  // MARK: - Audio / subtitle memory

  /// Re-applies the audio track / subtitles chosen earlier for this title, then starts recording new choices.
  /// Recording starts only afterwards, so neither the stream's automatic initial pick nor our own restore
  /// overwrite what the user chose.
  private func restoreMediaSelection(for item: AVPlayerItem) {
    guard watchMode == .media, selectionObserver == nil else { return }
    let titleId = Self.watchMetadata(of: playItem).id
    let memory = selectionMemory.selection(forTitle: titleId)
    Task { @MainActor [weak self] in
      let audible = try? await item.asset.loadMediaSelectionGroup(for: .audible)
      let legible = try? await item.asset.loadMediaSelectionGroup(for: .legible)
      guard let self, self.player.currentItem === item, self.selectionObserver == nil else { return }

      if let group = audible, let choice = memory.audio, let option = Self.option(matching: choice, in: group) {
        item.select(option, in: group)
      }
      if let group = legible, let choice = memory.subtitle {
        if choice.isOff {
          if group.allowsEmptySelection { item.select(nil, in: group) }
        } else if let option = Self.option(matching: choice, in: group) {
          item.select(option, in: group)
        }
      }

      self.audibleGroup = audible
      self.legibleGroup = legible
      self.observeMediaSelection(of: item, titleId: titleId)
    }
  }

  private func observeMediaSelection(of item: AVPlayerItem, titleId: Int) {
    selectionObserver = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.mediaSelectionDidChangeNotification, object: item, queue: .main
    ) { [weak self] notification in
      guard let item = notification.object as? AVPlayerItem else { return }
      self?.rememberMediaSelection(of: item, titleId: titleId)
    }
  }

  private func rememberMediaSelection(of item: AVPlayerItem, titleId: Int) {
    guard player.currentItem === item else { return }
    let audible = audibleGroup
    let legible = legibleGroup
    let selection = item.currentMediaSelection
    if let audible, let option = selection.selectedMediaOption(in: audible) {
      selectionMemory.remember(audio: Self.choice(for: option), forTitle: titleId)
    }
    if let legible {
      let option = selection.selectedMediaOption(in: legible)
      // Forced-only subtitles are what AVKit shows for "Off": remember that as off.
      if let option, !option.hasMediaCharacteristic(.containsOnlyForcedSubtitles) {
        selectionMemory.remember(subtitle: Self.choice(for: option), forTitle: titleId)
      } else {
        selectionMemory.remember(subtitle: .off, forTitle: titleId)
      }
    }
  }

  private static func choice(for option: AVMediaSelectionOption) -> MediaSelectionChoice {
    MediaSelectionChoice(language: option.extendedLanguageTag ?? option.locale?.identifier, name: option.displayName)
  }

  private static func option(matching choice: MediaSelectionChoice, in group: AVMediaSelectionGroup) -> AVMediaSelectionOption? {
    let candidates = group.options.map {
      MediaSelectionCandidate(language: $0.extendedLanguageTag ?? $0.locale?.identifier,
                              name: $0.displayName,
                              isForced: $0.hasMediaCharacteristic(.containsOnlyForcedSubtitles))
    }
    return MediaSelectionMatcher.bestMatch(for: choice, in: candidates).map { group.options[$0] }
  }

  // MARK: - Next episode

  private var autoplayEnabled: Bool {
    UserDefaults.standard.object(forKey: Self.autoplayDefaultsKey) as? Bool ?? true
  }

  /// End of the item: mark it watched and, if autoplay is on and the card was not cancelled, continue with the
  /// next episode. Otherwise the last frame stays and the end card is offered.
  private func handlePlaybackEnded() {
    if watchMode == .media {
      // The episode is still marked watched when the "end of episode" timer stops playback: that is the
      // normal result of finishing it.
      markFinished(playItem, duration: currentDuration)
      if sleepTimer.blocksAutoplay {
        sleepTimer.clear()
      } else if autoplayEnabled, !nextOfferDismissed, let next = upNext {
        advance(to: next.item)
        return
      }
    }
    let position = player.currentTime().seconds
    endedAt = position.isFinite ? position : currentDuration
    playbackEnded = true
  }

  /// "Watch now" / "Next episode" on the countdown card. A second tap (the card is already gone after the switch)
  /// is ignored, so it can never skip an episode.
  func watchNextEpisodeNow() {
    guard nextEpisodeOffer != nil else { return }
    playNextEpisode()
  }

  /// "Next episode" on the end card (shown after the countdown was cancelled).
  func playNextEpisodeFromEndCard() {
    guard playbackEnded else { return }
    playNextEpisode()
  }

  private func playNextEpisode() {
    guard watchMode == .media, !stopped, let next = upNext else { return }
    markFinished(playItem, duration: currentDuration)
    advance(to: next.item)
  }

  /// "Cancel" on the card: hides it and suppresses the automatic switch for this episode.
  func dismissNextEpisodeOffer() {
    nextOfferDismissed = true
    setNextEpisodeOffer(nil)
  }

  /// "Watch again" on the end card.
  func replay() {
    playbackEnded = false
    nextOfferDismissed = false
    resumedFrom = nil
    seekWhenReady(to: 0)
    player.play()
  }

  /// The connection is back: retry a failed stream and the catalog lookup of the next episode.
  func handleNetworkRestored() {
    if playbackFailed { retryPlayback() }
    if catalogEpisodes == nil { resolveUpNext() }
  }

  /// `true` while a series episode is playing (the end card names it accordingly).
  var isPlayingEpisode: Bool {
    watchMode == .media && (playItem is Episode || (playItem as? DownloadMeta)?.isEpisode == true)
  }

  /// Continues with `next` in the same player (Picture in Picture and AirPlay keep running).
  private func advance(to next: any PlayableItem) {
    guard !stopped else { return }
    itemGeneration += 1
    playItem = next
    retryCount = 0
    playbackFailed = false
    playbackEnded = false
    resumedFrom = nil
    watchMark = nil
    nextOfferDismissed = false
    introSkipped = false
    introSkipOffered = false
    resumedFromAtStart = nil
    setNextEpisodeOffer(nil)
    lastSavedPosition = 0
    startedOver = false
    let url = fileURL
    currentURL = url
    replaceItem(url: url, resumeAt: nil)
    refreshQualities()
    resolveUpNext()
    beginPlayback()
  }

  // MARK: - Next episode lookup

  /// What plays after the current item and what the card shows about it.
  private struct UpNext {
    let item: any PlayableItem
    let title: String
    let season: Int?
    let episode: Int
    /// Played from disk, so it does not need a connection.
    let isLocal: Bool
  }

  /// The catalog successor while it is playable (downloaded, or streamable because we are online),
  /// otherwise the next downloaded episode.
  private var upNext: UpNext? {
    if let catalogNext, catalogNext.isLocal || isOnline { return catalogNext }
    return downloadedNext
  }

  private var isOnline: Bool {
    MainActor.assumeIsolated { NetworkMonitor.shared.isOnline }
  }

  /// Recomputes the successor of the current item. When the catalog order is unknown (a downloaded episode, or an
  /// episode opened without its siblings) the show is fetched once in the background and this runs again.
  private func resolveUpNext() {
    downloadedNext = nil
    catalogNext = nil
    defer { hasNextEpisode = watchMode == .media && upNext != nil }
    guard watchMode == .media, let current = Self.showPosition(of: playItem) else { return }

    let downloads = availableDownloads()
    if let file = NextDownloadedEpisode.find(after: current.position, inShow: current.show, among: downloads) {
      downloadedNext = Self.upNext(for: file.metadata, fallbackTitle: nil)
    }

    let chained = (playItem as? Episode)?.nextEpisode
    guard let successor = chained ?? catalogSuccessor(of: current) else {
      if chained == nil { loadCatalogIfNeeded(show: current.show) }
      return
    }
    guard let season = successor.seasonNumber else { return }
    let position = EpisodePosition(season: season, episode: successor.number)
    if let copy = NextDownloadedEpisode.entry(at: position, inShow: current.show, among: downloads) {
      catalogNext = Self.upNext(for: copy.metadata, fallbackTitle: successor.title)
    } else {
      catalogNext = UpNext(item: successor, title: successor.title, season: season, episode: successor.number, isLocal: false)
    }
  }

  /// Finished downloads whose files are still on disk.
  private func availableDownloads() -> [DownloadedFileInfo<DownloadMeta>] {
    (downloadedFilesDatabase.readData() ?? []).filter { FileManager.default.fileExists(atPath: $0.localFileURL.path) }
  }

  private func catalogSuccessor(of current: (show: Int, position: EpisodePosition)) -> Episode? {
    catalogEpisodes?.first { $0.seasonNumber == current.position.season && $0.number == current.position.episode }?.nextEpisode
  }

  private func loadCatalogIfNeeded(show: Int) {
    guard catalogEpisodes == nil, !catalogRequested else { return }
    catalogRequested = true
    let service = contentService
    Task { @MainActor [weak self] in
      do {
        let item = try await service.fetchDetails(for: "\(show)").item
        guard let self else { return }
        self.catalogEpisodes = Self.chainedEpisodes(of: item)
        self.resolveUpNext()
      } catch {
        // Offline or a server hiccup: tried again on the next episode switch or when the connection is back.
        Logger.app.error("Failed to load the show for the next episode: \(error)")
        self?.catalogRequested = false
      }
    }
  }

  /// All episodes of `item` in playback order (across seasons), linked through `nextEpisode`.
  private static func chainedEpisodes(of item: MediaItem) -> [Episode] {
    let mediaId = item.id
    let episodes = (item.seasons ?? []).sorted { $0.number < $1.number }.flatMap { season in
      season.episodes.sorted { $0.number < $1.number }.map { episode -> Episode in
        episode.seasonNumber = season.number
        episode.mediaId = mediaId
        return episode
      }
    }
    for (index, episode) in episodes.enumerated() {
      episode.nextEpisode = index + 1 < episodes.count ? episodes[index + 1] : nil
    }
    return episodes
  }

  private static func upNext(for meta: DownloadMeta, fallbackTitle: String?) -> UpNext {
    UpNext(item: meta,
           title: meta.episodeTitle ?? fallbackTitle ?? "",
           season: meta.metadata.season,
           episode: meta.metadata.video ?? 0,
           isLocal: true)
  }

  /// Show id and season / episode of a series episode; `nil` for movies and trailers.
  private static func showPosition(of item: any PlayableItem) -> (show: Int, position: EpisodePosition)? {
    if let meta = item as? DownloadMeta {
      guard let position = meta.episodePosition else { return nil }
      return (meta.groupID, position)
    }
    if let episode = item as? Episode, let season = episode.seasonNumber, let show = episode.mediaId {
      return (show, EpisodePosition(season: season, episode: episode.number))
    }
    return nil
  }

  /// Metadata for the watch-mark API (item id + episode number + season). Downloaded episodes store the episode id
  /// in `metadata.id`; the API and the audio / subtitle memory need the show id, like a streamed episode sends.
  private static func watchMetadata(of item: any PlayableItem) -> WatchingMetadata {
    if let meta = item as? DownloadMeta, meta.isEpisode {
      return WatchingMetadata(id: meta.id, video: meta.metadata.video, season: meta.metadata.season)
    }
    return item.metadata
  }

  /// Stores the final position of a finished item and makes sure it is marked as watched.
  /// `toggleWatching` flips the state, so it is only called when the server reports the item as not watched yet.
  private func markFinished(_ item: any PlayableItem, duration: TimeInterval?) {
    let meta = Self.watchMetadata(of: item)
    guard finishedItems.insert(meta).inserted else { return }
    let service = actionsService
    let end = duration ?? (item as? Episode).map { TimeInterval($0.duration) } ?? 0
    Task {
      do {
        if end > 0 {
          try await service.markWatch(id: meta.id, time: Int(end), video: meta.video, season: meta.season)
        }
        let data = try await service.fetchWatchMark(id: meta.id, video: meta.video, season: meta.season)
        if let entry = Self.entry(in: data, for: meta), entry.status != 1 {
          try await service.toggleWatching(id: meta.id, video: meta.video, season: meta.season)
        }
      } catch {
        Logger.app.error("Failed to mark item as watched: \(error)")
      }
    }
  }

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

  private func saveCurrentPosition() {
    let position = player.currentTime().seconds
    guard PlayerClosePolicy.shouldSavePosition(position, startedOver: startedOver) else { return }
    saveWatchMark(time: position)
  }

  /// The watch-data entry of the played video (matched by season / number, falling back to the first one).
  private static func entry(in data: WatchData, for meta: WatchingMetadata) -> WatchData.WatchDataVideoItem? {
    if let seasons = data.item.seasons, !seasons.isEmpty {
      let season = seasons.first { $0.number == meta.season } ?? seasons.first
      return season?.episodes.first { $0.number == meta.video } ?? season?.episodes.first
    }
    let videos = data.item.videos
    return videos?.first { $0.number == meta.video } ?? videos?.first
  }
}

/// The shared `.playback` audio session, reference counted across player screens: the session is deactivated
/// (other apps' audio resumes) only when the last player hands it back. All calls are serialized by the actor and
/// run off the main thread: `setActive` blocks while the media server reconfigures the session.
private actor PlaybackAudioSession {
  private static let shared = PlaybackAudioSession()
  private var users = 0

  /// `.playback` + the `audio` background mode keep playback (and AirPlay, Picture in Picture) alive when the
  /// device is locked or the app is in the background, and make sound ignore the silent switch like any video app.
  /// The returned task finishes once the session is active; the first `play()` waits for it.
  static func acquire() -> Task<Void, Never> {
    Task.detached(priority: .userInitiated) {
      await shared.activate()
    }
  }

  /// Hands the session back once `acquired` finished (so a quick close never runs before the activation).
  static func release(after acquired: Task<Void, Never>) {
    Task.detached(priority: .utility) {
      await acquired.value
      await shared.deactivate()
    }
  }

  private func activate() {
    users += 1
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

  private func deactivate() {
    users = max(0, users - 1)
    guard users == 0 else { return }
    #if os(iOS)
    do {
      try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    } catch {
      Logger.app.error("Audio session deactivation failed: \(error.localizedDescription, privacy: .public)")
    }
    #endif
  }
}

/// Transient feedback shown over the video after a gesture.
enum GestureHUD: Equatable {
  case seek(seconds: Int)
  case speedBoost
}
