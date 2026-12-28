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
  /// «Продолжить с X» while a start from the beginning (`startIntent == .beginning`) offers the saved position.
  @Published var resumeOffer: TimeInterval?
  /// Playhead when the offer first showed: it goes after `resumeOfferWindow` seconds of playback.
  var resumeOfferShownAt: TimeInterval?
  /// Longer with VoiceOver (set by the player screen).
  var resumeOfferWindow: TimeInterval = ResumeOfferPolicy.window
  /// `player.open` (step 0.5): from `start()` until the first item is ready (or fails, or the player closes).
  private var openInterval: OSSignpostIntervalState?

  func endOpenInterval() {
    guard let openInterval else { return }
    self.openInterval = nil
    Perf.signposter.endInterval("player.open", openInterval)
  }
  /// How the current item was asked to start: «Продолжить» resumes, anything else starts at 0:00.
  var startIntent: PlaybackStart = .resume
  @Published var isBuffering: Bool = false
  /// Set once automatic recovery gave up; the UI then offers a manual retry.
  @Published var playbackFailed: Bool = false
  /// `true` while the item being played is a series episode with a successor.
  @Published var hasNextEpisode: Bool = false
  /// Non-nil while the "next episode" card should be visible.
  @Published var nextEpisodeOffer: NextEpisodeOffer?
  @Published var isPictureInPictureActive: Bool = false
  /// Sleep timer state; changes only through `setSleepTimer`.
  @Published var sleepTimer = SleepTimerState()
  /// Transient feedback of a seek / speed gesture; cleared by the view after a moment.
  @Published var gestureHUD: GestureHUD?
  var seekAccumulator = SeekAccumulator()
  var speedBoost = SpeedBoostGuard()
  /// The item played to its end and nothing follows automatically: the end card is offered.
  /// Only set by the end-of-item notification, so pausing close to the end never shows it.
  @Published var playbackEnded: Bool = false

  /// Qualities offered by the current stream (empty for trailers / downloaded files / single-quality items).
  @Published var qualities: [String] = []
  /// `nil` means automatic (device + network based) choice.
  @Published var selectedQuality: String?

  static let autoplayDefaultsKey = "autoplayNextEpisode"

  var endObserver: NSObjectProtocol?
  var statusObservation: NSKeyValueObservation?
  var bufferingObservation: NSKeyValueObservation?
  var rateObservation: NSKeyValueObservation?
  var defaultRateObservation: NSKeyValueObservation?
  var stallObserver: NSObjectProtocol?
  var failObserver: NSObjectProtocol?
  var selectionObserver: NSObjectProtocol?
  var timeObserverToken: Any?
  /// «Отправить логи»: what the player did (see `PlayerManager+Journal`).
  var journalObservers: [NSObjectProtocol] = []
  var journalObservations: [NSKeyValueObservation] = []
  var journalTimer: Timer?
  var retryCount = 0
  var currentURL: URL?
  /// Seconds of media the player may download ahead of the playhead, to ride out short backend / network hiccups.
  let forwardBuffer: TimeInterval = 40

  // Start / resume
  var started = false
  /// Set by `stop()` (the screen closed): nothing may start playback any more, late async work included.
  var stopped = false
  /// The audio session reference taken in `init` was handed back (`stop()` outside Picture in Picture, or `deinit`).
  var audioSessionReleased = false
  /// "Start over" was used: the position is stored on close however early it is (0 included).
  var startedOver = false
  /// Audio session setup, started in `init` off the main thread; the first `play()` waits for it.
  let audioSessionReady: Task<Void, Never>
  /// `true` between `start()` (or an episode switch) and the first `play()`, which waits for the watch mark.
  var awaitingFirstPlay = false
  /// Applied once the current item is ready: seeking earlier is not allowed by AVFoundation.
  var pendingSeek: TimeInterval?
  /// Incremented for every new episode, so late async results for the previous one are dropped.
  var itemGeneration = 0
  /// When «Следующая серия» last switched the episode (a quick second tap is ignored).
  var lastSkipAt: Date?

  // Periodic tick
  var lastSavedPosition: TimeInterval = 0
  var lastTickPosition: TimeInterval?
  /// Programmatic seeks are not user scrubbing (which dismisses the "start over" capsule).
  var ignoreJumpsUntil: Date = .distantPast

  // Next episode
  let countdown = NextEpisodeCountdown()
  /// The user closed the card for the current episode: no card and no automatic switch until they seek back.
  var nextOfferDismissed = false
  /// Items already marked as watched in this session (by their watch-mark metadata).
  var finishedItems = Set<WatchingMetadata>()
  /// The next downloaded episode of the show (from disk, works offline). May skip episodes that are not downloaded.
  var downloadedNext: UpNext?
  /// The episode that really follows in the catalog: its downloaded copy if there is one, otherwise the stream.
  var catalogNext: UpNext?
  /// «Случайная серия»: the next episode is a random one of the show (see `randomSuccessor`).
  var shuffle = false
  /// The random pick for the episode playing now (picked once, however often up next is recomputed).
  var shufflePick: (key: String, next: Episode)?
  /// Every episode of the show in playback order (from the item that opened the player or fetched once by id).
  @Published var catalogEpisodes: [Episode]?
  /// The show itself, from the same request, and the poster for the system's info card.
  var catalogItem: MediaItem?
  var infoPoster: Data?
  /// The show's title, from the same request (the «Episodes» panel header).
  @Published var catalogTitle: String? {
    // The show's name arrives after the item started: the system controls get it then.
    didSet { if catalogTitle != oldValue { applyTitleMetadata() } }
  }
  /// The show could not be fetched: the «Episodes» panel offers Retry.
  @Published var catalogFailed = false
  var catalogRequested = false
  /// Playhead position when the end card was triggered.
  var endedAt: TimeInterval?

  let selectionMemory = MediaSelectionMemory()
  /// Selection groups of the current item, loaded when it became ready.
  var audibleGroup: AVMediaSelectionGroup?
  var legibleGroup: AVMediaSelectionGroup?
  /// What is known about each option of `audibleGroup`, in its order.
  var audioVoices: [AudioVoice] = []
  /// The stream's own names of `legibleGroup`'s options («RUS #05»), in its order.
  var subtitleNames: [String?] = []
  /// By those names: what sets subtitles of one language apart.
  var subtitleSurveys: [String: SubtitleSurvey] = [:]
  /// The tracks the player itself put on (the restored choice or the stream's default): only another pick is a
  /// person's choice and is remembered.
  var appliedAudio: AVMediaSelectionOption?
  var appliedSubtitle: AVMediaSelectionOption?
  /// Bumped when the tracks or the picked ones change, so the settings menu redraws.
  @Published var selectionRevision = 0
  /// The speed the menu shows (the remembered one).
  @Published var playbackSpeed: Float = PlaybackSpeedPreference.load()

  lazy var player: AVPlayer = {
    let url = fileURL
    currentURL = url
    let player = AVPlayer(playerItem: makeItem(url: url))
    player.automaticallyWaitsToMinimizeStalling = true
    // AirPlay: hand the stream over to the TV / receiver instead of only mirroring the screen.
    // Offline copies are served on this device's loopback, which an AirPlay receiver cannot reach: mirror instead.
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
#if os(iOS)
    player.usesExternalPlaybackWhileExternalScreenIsActive = true
#endif
    // `play()` starts at `defaultRate`, so the remembered speed survives quality switches, retries and episode changes.
    player.defaultRate = PlaybackSpeedPreference.load()
    return player
  }()
  var playItem: any PlayableItem
  var watchMode: WatchMode
  var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>
  var actionsService: UserActionsService
  let contentService: VideoContentService

  var fileURL: URL {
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
  static let invalidURL = URL(string: "about:blank")!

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
    // The quality chosen in the profile; offline copies ignore it (`fileURL` prefers them).
    if watchMode == .media {
      selectedQuality = StreamQualityPreference.pick(preferred: StreamQualityPreference.storedHeight(),
                                                     from: playItem.files.map(\.quality))
    }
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
        guard let self, !self.speedBoost.isBoosting else { return }
        PlaybackSpeedPreference.save(player.defaultRate)
        self.playbackSpeed = PlaybackSpeedPreference.load()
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
    startJournal()
  }

  deinit {
    journalObservers.forEach { NotificationCenter.default.removeObserver($0) }
    journalObservations.forEach { $0.invalidate() }
    journalTimer?.invalidate()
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
    openInterval = Perf.signposter.beginInterval("player.open", id: Perf.signposter.makeSignpostID())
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
    endOpenInterval()
    if watchMode == .media {
      let position = player.currentTime().seconds
      let duration = currentDuration ?? (playItem as? Episode).map { TimeInterval($0.duration) }
      if PlayerClosePolicy.isFinished(position: position, duration: duration, countdownVisible: nextEpisodeOffer != nil,
                                     isMovie: playsMovie) {
        markFinished(playItem, duration: currentDuration)
      } else {
        saveCurrentPosition()
      }
    }
    stopJournal()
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
  func beginPlayback() {
    guard !stopped else { return }
    guard watchMode == .media else {
      player.play()
      return
    }
    let generation = itemGeneration
    let meta = Self.watchMetadata(of: playItem)
    let service = actionsService
    let episodeDuration = (playItem as? Episode).map { TimeInterval($0.duration) }
    guard startIntent == .resume else {
      beginFromStart(generation: generation, meta: meta, episodeDuration: episodeDuration)
      return
    }
    awaitingFirstPlay = true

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
      if let resume = ResumePolicy.resumeTime(saved: saved, duration: duration, isMovie: self.playsMovie),
         !position.isFinite || position < 15 {
        self.seekWhenReady(to: resume)
        self.resumedFrom = resume
      }
      self.playIfAwaiting()
    }
  }

  /// Not «Продолжить»: plays from 0:00 at once; the saved position (server, or the episode's own mark offline and on
  /// fixtures) is offered as «Продолжить с X» for a few seconds. Nothing is written until a minute has played
  /// (`tick`, `PlayerClosePolicy`), so a short look does not wipe the saved position.
  private func beginFromStart(generation: Int, meta: WatchingMetadata, episodeDuration: TimeInterval?) {
    awaitingFirstPlay = false
    player.play()
    guard startIntent == .beginning else { return }
    let known = (playItem as? Episode).map { TimeInterval($0.watching.time) }
    let service = actionsService
    Task { @MainActor [weak self] in
      let data = try? await service.fetchWatchMark(id: meta.id, video: meta.video, season: meta.season)
      guard let self, generation == self.itemGeneration, !self.stopped else { return }
      if let data { self.watchMark = data }
      let saved = data.flatMap { Self.entry(in: $0, for: meta) }?.time ?? known
      let offer = ResumeOfferPolicy.offer(saved: saved, duration: self.currentDuration ?? episodeDuration,
                                          position: self.player.currentTime().seconds, isMovie: self.playsMovie)
      self.resumeOfferShownAt = nil
      self.resumeOffer = offer
    }
  }

  /// «Продолжить с X»: jumps to the offered position (checked again now that the duration is known).
  func acceptResumeOffer() {
    guard let offer = resumeOffer else { return }
    resumeOffer = nil
    guard ResumePolicy.resumeTime(saved: offer, duration: currentDuration, isMovie: playsMovie) != nil else { return }
    seekWhenReady(to: offer)
    player.play()
  }

  func dismissResumeOffer() {
    resumeOffer = nil
  }

  func playIfAwaiting() {
    guard awaitingFirstPlay, !stopped else { return }
    awaitingFirstPlay = false
    player.play()
  }

  // MARK: - Start over capsule

  /// "Start over": jumps back to the beginning and hides the capsule.
  func startOver() {
    resumedFrom = nil
    resumeOffer = nil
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

  func seekWhenReady(to seconds: TimeInterval) {
    if player.currentItem?.status == .readyToPlay {
      performSeek(to: seconds)
    } else {
      pendingSeek = seconds
    }
  }

  /// Programmatic seek (only once the item is ready). The jump it causes is not taken for user scrubbing,
  /// however long the seek takes on a slow stream.
  func performSeek(to seconds: TimeInterval) {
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
  func applyPendingSeek() {
    guard let target = pendingSeek else { return }
    pendingSeek = nil
    if let resumedFrom, resumedFrom == target,
       ResumePolicy.resumeTime(saved: target, duration: currentDuration, isMovie: playsMovie) == nil {
      self.resumedFrom = nil
      return
    }
    performSeek(to: target)
  }

  /// Duration of the current item once known.
  var currentDuration: TimeInterval? {
    guard let duration = player.currentItem?.duration.seconds, duration.isFinite, duration > 0 else { return nil }
    return duration
  }

  // MARK: - Periodic tick

  func tick(_ position: TimeInterval) {
    guard position.isFinite else { return }

    // Watch mark every 10 s of movement past the first minute (same cadence as before).
    if watchMode == .media, position > 60, abs(position - lastSavedPosition) >= 10 {
      lastSavedPosition = position
      saveWatchMark(time: position)
    }

    // Scrubbing counts as interaction with the player: the "start over" offer is no longer relevant.
    let scrubbed = lastTickPosition.map { Date() > ignoreJumpsUntil && abs(position - $0) > 3 } ?? false
    if scrubbed, resumedFrom != nil {
      resumedFrom = nil
    }

    // Played into the credits: watched now, not only on a close. Going to the background or being killed there
    // never reaches `stop()`, and the title stayed in «Продолжить» at 98 %. A scrub past the threshold does not count.
    if watchMode == .media, !scrubbed, lastTickPosition != nil,
       PlayerClosePolicy.isFinished(position: position, duration: currentDuration, countdownVisible: false,
                                    isMovie: playsMovie) {
      markFinished(playItem, duration: currentDuration)
    }
    // «Продолжить с X» goes after a few seconds of playback, on scrubbing, or once the playhead gets there.
    if let offer = resumeOffer {
      if let shownAt = resumeOfferShownAt {
        if scrubbed || ResumeOfferPolicy.isOver(offer: offer, shownAt: shownAt, position: position,
                                                window: resumeOfferWindow) {
          resumeOffer = nil
        }
      } else {
        resumeOfferShownAt = position
      }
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
  }

  // MARK: - Quality

  /// Offers a manual quality choice (e.g. 4K, which the automatic pick never selects) for streamed media.
  func refreshQualities() {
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
    StreamQualityPreference.save(label: quality)
    let position = player.currentTime().seconds
    let url = fileURL
    currentURL = url
    retryCount = 0
    replaceItem(url: url, resumeAt: position)
    player.play()
  }

  // MARK: - Item, buffering & recovery

  func makeItem(url: URL) -> AVPlayerItem {
    // A trailer has no menus of ours.
    let item = watchMode == .media
      ? AVPlayerItem(asset: OwnMenusAsset(url: url)) : AVPlayerItem(url: url)
    item.preferredForwardBufferDuration = forwardBuffer
#if os(iOS) || os(tvOS)
    item.externalMetadata = itemMetadata
#endif
    return item
  }

  /// Title and «С2 · Э4 · Чужие берега» over the system scrubber (and on the Now Playing screen).
  func applyTitleMetadata() {
#if os(iOS) || os(tvOS)
    player.currentItem?.externalMetadata = itemMetadata
#endif
  }

  static func titleMetadata(for item: any PlayableItem, showTitle: String?) -> [AVMetadataItem] {
    var title: String?
    var subtitle: String?
    switch item {
    case let movie as MediaItem:
      title = movie.localizedTitle
    case let episode as Episode:
      let label = episode.seasonNumber.map { EpisodeLabel.full(season: $0, episode: episode.number) }
      let name = episode.title.isEmpty ? nil : episode.title
      if let showTitle, !showTitle.isEmpty {
        title = showTitle
        subtitle = [label, name].compactMap { $0 }.joined(separator: " · ")
      } else {
        title = name ?? label
        subtitle = name == nil ? nil : label
      }
    case let download as DownloadMeta:
      title = download.groupTitle
      subtitle = [download.episodeLabel(spoken: true), download.episodeTitle].compactMap { $0 }.joined(separator: " · ")
    default:
      break
    }
    return [(AVMetadataIdentifier.commonIdentifierTitle, title),
            (AVMetadataIdentifier.iTunesMetadataTrackSubTitle, subtitle)].compactMap { identifier, value in
      guard let value, !value.isEmpty else { return nil }
      let entry = AVMutableMetadataItem()
      entry.identifier = identifier
      entry.value = value as NSString
      entry.extendedLanguageTag = "und"
      return entry.copy() as? AVMetadataItem
    }
  }

  /// Puts a new item for `url` into the player, optionally continuing at `resumeAt` once it is ready.
  func replaceItem(url: URL, resumeAt position: TimeInterval?) {
    pendingSeek = nil
    lastTickPosition = nil
    player.replaceCurrentItem(with: makeItem(url: url))
    player.allowsExternalPlayback = !LocalHLSServer.isLocal(url)
    observeItem()
    if let position, position.isFinite, position > 1 { seekWhenReady(to: position) }
  }

  /// Watches the current item for failures / stalls / the end, and restores the remembered tracks once it is ready.
  func observeItem() {
    statusObservation = nil
    for observer in [stallObserver, failObserver, endObserver, selectionObserver].compactMap({ $0 }) {
      NotificationCenter.default.removeObserver(observer)
    }
    selectionObserver = nil
    // The previous item's tracks: their options mean nothing to this one.
    audibleGroup = nil
    legibleGroup = nil
    audioVoices = []
    subtitleNames = []
    subtitleSurveys = [:]
    guard let item = player.currentItem else { return }

    statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
      DispatchQueue.main.async {
        guard let self, self.player.currentItem === item else { return }
        switch item.status {
        case .readyToPlay:
          self.endOpenInterval()
          self.playbackFailed = false
          self.applyPendingSeek()
          self.restoreMediaSelection(for: item)
        case .failed:
          Logger.app.error("Player item failed: \(String(describing: item.error), privacy: .public)")
          self.endOpenInterval()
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
  func recover() {
    guard !stopped else { return }
    guard retryCount < 3, currentURL != nil else {
      Journal.log("player", "recover gave up, waiting for «Повторить»")
      playbackFailed = true
      return
    }
    retryCount += 1
    Journal.log("player", "recover attempt \(retryCount) in \(retryCount * 2)s")
    let position = player.currentTime().seconds
    let delay = Swift.Duration.seconds(retryCount * 2)
    let generation = itemGeneration
    Task { @MainActor [weak self] in
      try? await Task.sleep(for: delay)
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
    #if os(iOS) || os(tvOS)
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
    #if os(iOS) || os(tvOS)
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
