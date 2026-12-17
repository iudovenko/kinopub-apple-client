//
//  PlayerVideoSurface.swift
//  KinoPubAppleClient
//
//  The video and the system controls around it, per platform (docs/specs/tvos.md §3): iOS AVKit with our gestures,
//  the Apple TV transport bar with its menus, the Mac's AVPlayerView. The player screen shows this and stays free of
//  `#if`.
//

import SwiftUI

struct PlayerVideoSurface: View {
  @ObservedObject var manager: PlayerManager
  /// Any tap on the video (iOS); the pointer moving over it (Mac), as AVPlayerView shows its own bar then.
  var onInteraction: () -> Void
  /// A swipe down on the video closes the player (iOS).
  var onSwipeDown: () -> Void
  /// «Страница сериала» from the episodes list (TV; iOS has its own panel over the video).
  var onOpenShow: () -> Void

  var body: some View {
#if os(iOS)
    // AVPlayerViewController (not SwiftUI's VideoPlayer) for native controls plus speed menu and Picture in Picture.
    NativePlayerView(manager: manager, onInteraction: onInteraction, onSwipeDown: onSwipeDown)
#elseif os(tvOS)
    TVAVPlayerView(manager: manager, onOpenShow: onOpenShow)
#else
    // Without this our buttons hid after the first seconds and never came back: AVPlayerView keeps its clicks.
    MacAVPlayerView(player: manager.player, onPointerActivity: onInteraction)
#endif
  }
}
