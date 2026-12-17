//
//  PlayerManager+Journal.swift
//  KinoPubAppleClient
//
//  What the player does, for «Отправить логи»: rate changes with the system's reason (app backgrounded, audio
//  session interrupted, set rate failed…), waiting and why, item status and stream errors, AirPlay on / off, audio
//  interruptions and route changes, and a line every 30 s while the screen is open (so a gap shows when iOS
//  suspended the app, e.g. on a locked iPad with AirPlay).
//

import AVFoundation
import KinoPubLogging
#if os(iOS) || os(tvOS)
import UIKit
#endif

extension PlayerManager {

  func startJournal() {
    let player = self.player
    Journal.log("player", "open \(playItem.id) \(watchMode) \(Self.describe(currentURL))")
    let center = NotificationCenter.default
    journalObservers.append(center.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: nil) { note in
      let reason = (note.userInfo?[AVPlayer.rateDidChangeReasonKey] as? AVPlayer.RateDidChangeReason)?.rawValue ?? "-"
      Journal.log("player", "rate \(player.rate) reason \(reason) at \(Self.clock(player.currentTime().seconds))")
    })
    journalObservations.append(player.observe(\.timeControlStatus, options: [.new]) { player, _ in
      let status: String
      switch player.timeControlStatus {
      case .paused: status = "paused"
      case .playing: status = "playing"
      case .waitingToPlayAtSpecifiedRate: status = "waiting \(player.reasonForWaitingToPlay?.rawValue ?? "-")"
      @unknown default: status = "unknown"
      }
      Journal.log("player", "\(status) at \(Self.clock(player.currentTime().seconds))\(Self.buffered(player))")
    })
    journalObservations.append(player.observe(\.isExternalPlaybackActive, options: [.initial, .new]) { player, _ in
      Journal.log("player", "AirPlay \(player.isExternalPlaybackActive ? "on" : "off")")
    })
    journalObservations.append(player.observe(\.currentItem?.status, options: [.new]) { player, _ in
      guard let item = player.currentItem else { return }
      switch item.status {
      case .readyToPlay: Journal.log("player", "item ready \(Self.describe((item.asset as? AVURLAsset)?.url))")
      case .failed: Journal.log("player", "item failed \(Self.describe(item.error))")
      default: break
      }
    })
    journalObservers.append(center.addObserver(forName: AVPlayerItem.newErrorLogEntryNotification, object: nil, queue: nil) { note in
      guard let item = note.object as? AVPlayerItem, item === player.currentItem,
            let event = item.errorLog()?.events.last else { return }
      Journal.log("player", "stream error \(event.errorStatusCode) \(event.errorDomain) \(event.errorComment ?? "") host \(URL(string: event.uri ?? "")?.host ?? "-")")
    })
    journalObservers.append(center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: nil) { note in
      guard (note.object as? AVPlayerItem) === player.currentItem else { return }
      Journal.log("player", "failed to play to end \(Self.describe(note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error))")
    })
    journalObservers.append(center.addObserver(forName: AVPlayerItem.playbackStalledNotification, object: nil, queue: nil) { note in
      guard (note.object as? AVPlayerItem) === player.currentItem else { return }
      Journal.log("player", "stalled at \(Self.clock(player.currentTime().seconds))\(Self.buffered(player))")
    })
    #if os(iOS) || os(tvOS)
    journalObservers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { note in
      let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
      Journal.log("audio", "interruption \(type == .began ? "began" : "ended") \(note.userInfo?[AVAudioSessionInterruptionReasonKey] ?? "")")
    })
    journalObservers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { note in
      let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
      let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map { "\($0.portType.rawValue)" }.joined(separator: ",")
      Journal.log("audio", "route \(reason) → \(outputs)")
    })
    #endif
    journalTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
      var state = ""
      #if os(iOS) || os(tvOS)
      state = MainActor.assumeIsolated {
        switch UIApplication.shared.applicationState {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "?"
        }
      }
      #endif
      Journal.log("player", "tick rate \(player.rate) at \(Self.clock(player.currentTime().seconds))\(Self.buffered(player)) app \(state)")
    }
  }

  func stopJournal() {
    Journal.log("player", "close at \(Self.clock(player.currentTime().seconds))")
    journalObservers.forEach { NotificationCenter.default.removeObserver($0) }
    journalObservers = []
    journalObservations.forEach { $0.invalidate() }
    journalObservations = []
    journalTimer?.invalidate()
    journalTimer = nil
  }

  nonisolated static func clock(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "-" }
    let total = Int(seconds)
    return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
  }

  /// « buffered +38s» ahead of the playhead.
  nonisolated static func buffered(_ player: AVPlayer) -> String {
    guard let item = player.currentItem else { return "" }
    let now = item.currentTime().seconds
    let ahead = item.loadedTimeRanges.map(\.timeRangeValue).first { $0.containsTime(item.currentTime()) }
      .map { $0.end.seconds - now } ?? 0
    return " buffered +\(Int(ahead))s"
  }

  /// Host and kind of the stream (no path or query: they carry tokens), or the error's domain, code and text.
  nonisolated static func describe(_ url: URL?) -> String {
    guard let url else { return "-" }
    if url.isFileURL { return "file" }
    return "\(url.host ?? "-")\(url.pathExtension.isEmpty ? "" : " .\(url.pathExtension)")"
  }

  nonisolated static func describe(_ error: Error?) -> String {
    guard let error = error as NSError? else { return "-" }
    let underlying = (error.userInfo[NSUnderlyingErrorKey] as? NSError).map { " ← \($0.domain) \($0.code)" } ?? ""
    return "\(error.domain) \(error.code) \(error.localizedDescription)\(underlying)"
  }
}
