//
//  LivePlayerView.swift
//  KinoPubAppleClient
//

import SwiftUI
import AVKit
import KinoPubBackend

/// Live channel playback. Deliberately independent of `PlayerManager`: a live stream has no position to remember and
/// must never write watch marks.
struct LivePlayerView: View {

  let channel: TVChannel
  @Environment(\.dismiss) private var dismiss
  @State private var player: AVPlayer?

  var body: some View {
    ZStack(alignment: .topLeading) {
      Color.black.ignoresSafeArea()
      if let player {
        VideoPlayer(player: player)
          .ignoresSafeArea()
          .accessibilityIdentifier("tv.player")
      }
      HStack(spacing: 12) {
        Button(action: { dismiss() }) {
          Image(systemName: "xmark")
            .font(.title3.weight(.semibold))
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Player_Back")
        .accessibilityIdentifier("tv.player.close")
        Text(channel.title)
          .font(.headline)
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .glassEffect(.regular, in: .capsule)
      }
      .padding(16)
    }
    .onAppear {
      guard player == nil, let url = channel.stream else { return }
      let created = AVPlayer(url: url)
      player = created
      created.play()
    }
    .onDisappear {
      player?.pause()
      player = nil
    }
  }
}
