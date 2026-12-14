//
//  PlayerManager+Features.swift
//  KinoPubAppleClient
//
//  Sleep timer, intro skip and gestures.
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

  func updateSleepTimer() {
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

  var introShowId: Int { Self.watchMetadata(of: playItem).id }

  func updateIntroSkip(position: TimeInterval) {
    let duration = currentDuration ?? (playItem as? Episode).map { TimeInterval($0.duration) }
    let offered = watchMode == .media && introPolicy.isOffered(position: position, duration: duration,
                                                                 isEpisode: isPlayingEpisode,
                                                                 alreadySkipped: introSkipped,
                                                                 resumedFrom: resumedFromAtStart)
    if offered != introSkipOffered { introSkipOffered = offered }
  }

  /// Where this item started, to tell a resumed episode (no intro to skip) from a fresh one.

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

  func updateNextEpisodeOffer(position: TimeInterval) {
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

  func setNextEpisodeOffer(_ offer: NextEpisodeOffer?) {
    if offer != nextEpisodeOffer { nextEpisodeOffer = offer }
  }
}
