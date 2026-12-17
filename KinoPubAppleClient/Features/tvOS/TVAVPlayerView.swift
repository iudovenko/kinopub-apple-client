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

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.showsPlaybackControls = true
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    if controller.player !== player { controller.player = player }
  }
}
#endif
