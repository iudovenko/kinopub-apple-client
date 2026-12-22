//
//  PlayerWindowChrome.swift
//  KinoPubAppleClient
//
//  What the window around the player adds, per platform (docs/specs/mac-architecture.md §3.3). The screen calls
//  `.playerWindowChrome(manager:)` and stays free of `#if`.
//

import SwiftUI

extension View {
  func playerWindowChrome(manager: PlayerManager) -> some View {
    modifier(PlayerWindowChrome(manager: manager))
  }
}

private struct PlayerWindowChrome: ViewModifier {
  @ObservedObject var manager: PlayerManager
#if !os(macOS)
  @Environment(NavigationState.self) private var navigationState
#endif
#if os(macOS)
  /// On the Mac the player is only ever inside its own window (`MacPlayerWindow`): dismissing closes that window.
  @Environment(\.dismissWindow) private var dismissWindow
  /// Keeps the display awake while the video plays.
  @State private var displayActivity: NSObjectProtocol?
#endif

  func body(content: Content) -> some View {
#if os(macOS)
    // A close button; ⌘W closes the window too. Esc is left to the system (it leaves full screen). Closing or
    // quitting stops playback, which stores the position, as the iOS cover does.
    content
      .overlay(alignment: .topLeading) {
        Button { dismissWindow() } label: {
          Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 36, height: 36)
        }
        .buttonStyle(.glass)
        .padding(16)
        .accessibilityLabel(Text("Player_Close"))
        .accessibilityIdentifier("player.close")
      }
      .onDisappear { stop() }
      .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in stop() }
      .onChange(of: manager.isPlaying, initial: true) { _, playing in
        if playing { beginDisplayActivity() } else { endDisplayActivity() }
      }
#else
    // Closing clears `player` before the cover goes away: then stop for good (stores the position or marks the
    // title watched). Anything else covering the player only pauses, and `start()` resumes on the way back.
    content
      .onDisappear {
        if navigationState.player == nil { manager.stop() } else { manager.pause() }
      }
#endif
  }

#if os(macOS)
  private func stop() {
    manager.stop()
    endDisplayActivity()
  }

  private func beginDisplayActivity() {
    guard displayActivity == nil else { return }
    displayActivity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                            reason: "Video playback")
  }

  private func endDisplayActivity() {
    if let displayActivity { ProcessInfo.processInfo.endActivity(displayActivity) }
    displayActivity = nil
  }
#endif
}
