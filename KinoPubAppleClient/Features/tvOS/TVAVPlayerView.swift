//
//  TVAVPlayerView.swift
//  KinoPubAppleClient
//
//  Apple TV: the system player (transport bar, info panel, Siri remote). The tvOS-only menu items come with T7 of
//  docs/specs/tvos.md (TVPlayerSlots).
//

#if os(tvOS)
import AVKit
import SwiftUI

struct TVAVPlayerView: UIViewControllerRepresentable {
  let player: AVPlayer
  /// The title player's state, for its menus; nil for a live channel. `PlayerVideoSurface` observes it, so every
  /// change reaches `updateUIViewController`.
  var manager: PlayerManager?

  init(manager: PlayerManager) {
    self.player = manager.player
    self.manager = manager
  }

  init(player: AVPlayer) {
    self.player = player
  }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.showsPlaybackControls = true
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    // Reassigning the same player would reset the transport bar.
    if controller.player !== player { controller.player = player }
  }
}
#endif
