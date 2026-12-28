//
//  TVAVPlayerView.swift
//  KinoPubAppleClient
//
//  Apple TV: the system player (transport bar, info panel, Siri remote). A title's player also gets its menus and
//  prompts there (TVPlayerSlots), built from the shared PlayerTransportMenu / PlayerPrompts.
//

#if os(tvOS)
import AVKit
import SwiftUI

struct TVAVPlayerView: UIViewControllerRepresentable {
  let player: AVPlayer
  /// The title player's state, for its menus; nil for a live channel. `PlayerVideoSurface` observes it, so every
  /// change reaches `updateUIViewController`.
  var manager: PlayerManager?
  /// «Страница сериала» in the episodes list.
  var onOpenShow: () -> Void = {}

  init(manager: PlayerManager, onOpenShow: @escaping () -> Void) {
    self.player = manager.player
    self.manager = manager
    self.onOpenShow = onOpenShow
  }

  init(player: AVPlayer) {
    self.player = player
  }

  func makeCoordinator() -> TVPlayerSlots { TVPlayerSlots() }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.showsPlaybackControls = true
    // A title switches the TV to its frame rate and range (HDR, Dolby Vision) when the person allows it in Settings
    // (Match Content). Not a live channel: zapping would blank the screen at every switch.
    controller.appliesPreferredDisplayCriteriaAutomatically = manager != nil
    if let manager {
      context.coordinator.install(on: controller, manager: manager)
    }
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    // Reassigning the same player would reset the transport bar.
    if controller.player !== player { controller.player = player }
    context.coordinator.onOpenShow = onOpenShow
    if let manager { context.coordinator.update(controller, manager: manager) }
  }
}
#endif
