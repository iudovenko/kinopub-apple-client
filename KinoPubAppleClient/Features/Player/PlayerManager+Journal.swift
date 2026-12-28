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
import OSLog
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
      case .readyToPlay:
        Journal.log("player", "item ready \(Self.describe((item.asset as? AVURLAsset)?.url))")
        if let asset = item.asset as? AVURLAsset { Task { await Self.logVariants(of: asset) } }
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
      Journal.log("player", "tick rate \(player.rate) at \(Self.clock(player.currentTime().seconds))\(Self.buffered(player))\(Self.picture(player)) app \(state)")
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

  /// What the master offers (docs/specs/playback-1.3.md, B: is 2160p / HEVC / HDR in it at all, not only picked):
  /// «variants 6: avc1 1920x1080 SDR 5.2M; hvc1 3840x2160 PQ 18.0M; …».
  nonisolated static func logVariants(of asset: AVURLAsset) async {
    guard let variants = try? await asset.load(.variants), !variants.isEmpty else { return }
    let lines = variants.map { variant -> String in
      let video = variant.videoAttributes
      let codecs = video?.codecTypes.map { fourCC($0) }.joined(separator: "+") ?? "audio"
      let size = video.map { "\(Int($0.presentationSize.width))x\(Int($0.presentationSize.height))" } ?? "-"
      let range = video.map { $0.videoRange.rawValue } ?? "-"
      let rate = variant.peakBitRate.map { String(format: "%.1fM", $0 / 1_000_000) } ?? "-"
      return "\(codecs) \(size) \(range) \(rate)"
    }
    let line = "variants \(variants.count): " + lines.joined(separator: "; ")
    Journal.log("player", line)
    // An Apple TV has no log export: Console.app shows it (notice level).
    Logger.app.notice("[player] \(Redactor.redact(line), privacy: .public)")
  }

  /// « 1920x1080 @5.1M»: the picture playing now and the bitrate the stream says it has.
  nonisolated static func picture(_ player: AVPlayer) -> String {
    guard let item = player.currentItem else { return "" }
    let size = item.presentationSize
    let indicated = item.accessLog()?.events.last?.indicatedBitrate ?? 0
    guard size.width > 0 else { return "" }
    return " \(Int(size.width))x\(Int(size.height))" + (indicated > 0 ? String(format: " @%.1fM", indicated / 1_000_000) : "")
  }

  nonisolated private static func fourCC(_ code: CMVideoCodecType) -> String {
    let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
    return String(bytes: bytes, encoding: .ascii) ?? "\(code)"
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
