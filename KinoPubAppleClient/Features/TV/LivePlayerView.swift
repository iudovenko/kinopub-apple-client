//
//  LivePlayerView.swift
//  KinoPubAppleClient
//

import SwiftUI
import AVKit
import KinoPubBackend

/// Follows one live stream: loading until it plays, failed when AVFoundation reports an error or nothing plays
/// within 20 s (AVKit alone would show a bare crossed-out play icon on a black screen).
@MainActor
@Observable
final class LiveStreamMonitor {
  enum Phase { case loading, playing, failed }

  private(set) var phase: Phase = .loading
  let player: AVPlayer
  private var observers: [NSKeyValueObservation] = []
  private var timeout: Task<Void, Never>?

  init(url: URL) {
    player = AVPlayer(url: url)
    if let item = player.currentItem {
      observers.append(item.observe(\.status, options: [.new]) { [weak self] item, _ in
        guard item.status == .failed else { return }
        Task { @MainActor in self?.phase = .failed }
      })
    }
    observers.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
      Task { @MainActor [weak self] in
        guard let self, self.phase != .failed else { return }
        switch player.timeControlStatus {
        case .playing: self.phase = .playing
        case .waitingToPlayAtSpecifiedRate: self.phase = .loading
        default: break
        }
      }
    })
    player.play()
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(20))
      guard !Task.isCancelled, let self, self.phase == .loading else { return }
      self.phase = .failed
    }
  }

  func stop() {
    timeout?.cancel()
    observers.removeAll()
    player.pause()
  }
}

/// Live channel playback. Deliberately independent of `PlayerManager`: a live stream has no position to remember and
/// must never write watch marks.
struct LivePlayerView: View {

  let channel: TVChannel
  @Environment(\.dismiss) private var dismiss
  @State private var monitor: LiveStreamMonitor?

  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if let monitor {
        // AVKit's own controls: the native close button (top left) closes the cover and AirPlay / Picture in
        // Picture sit next to it, so no custom button can overlap them.
        LiveVideoView(player: monitor.player, title: channel.title)
          .ignoresSafeArea()
          .accessibilityIdentifier("tv.player")
        switch monitor.phase {
        case .loading:
          ProgressView()
            .controlSize(.large)
            .tint(.white)
            .allowsHitTesting(false)
            .accessibilityIdentifier("tv.player.loading")
        case .failed:
          failedCard
        case .playing:
          EmptyView()
        }
      }
    }
    .onAppear { start() }
    .onDisappear {
      monitor?.stop()
      monitor = nil
    }
  }

  private var failedCard: some View {
    VStack(spacing: 14) {
      Image(systemName: "exclamationmark.triangle")
        .font(.largeTitle)
        .foregroundStyle(.secondary)
      Text("TV_StreamFailed")
        .font(.headline)
        .multilineTextAlignment(.center)
      HStack(spacing: 12) {
        Button("Player_Retry") { start() }
          .buttonStyle(.borderedProminent)
          .tint(Color.white)
        Button("Player_Back") { dismiss() }
          .buttonStyle(.bordered)
      }
    }
    .padding(28)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .accessibilityIdentifier("tv.player.failed")
  }

  private func start() {
    monitor?.stop()
    guard let url = channel.stream else { return }
    monitor = LiveStreamMonitor(url: url)
  }
}

#if os(iOS)
/// `AVPlayerViewController` for a live stream: native controls, AirPlay and Picture in Picture, and the channel name
/// as the title in the transport bar.
private struct LiveVideoView: UIViewControllerRepresentable {
  let player: AVPlayer
  let title: String

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.showsPlaybackControls = true
    controller.allowsPictureInPicturePlayback = true
    controller.updatesNowPlayingInfoCenter = false
    let item = AVMutableMetadataItem()
    item.identifier = .commonIdentifierTitle
    item.value = title as NSString
    item.extendedLanguageTag = "und"
    player.currentItem?.externalMetadata = [item]
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    if controller.player !== player { controller.player = player }
  }
}
#else
/// Mac: AVKit's own view (native controls, AirPlay, Picture in Picture); the window shows the channel name.
private struct LiveVideoView: NSViewRepresentable {
  let player: AVPlayer
  let title: String

  func makeNSView(context: Context) -> AVPlayerView {
    let view = AVPlayerView()
    view.player = player
    view.controlsStyle = .floating
    view.allowsPictureInPicturePlayback = true
    view.updatesNowPlayingInfoCenter = false
    return view
  }

  func updateNSView(_ view: AVPlayerView, context: Context) {
    if view.player !== player { view.player = player }
  }
}
#endif
