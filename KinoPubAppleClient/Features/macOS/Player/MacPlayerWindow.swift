//
//  MacPlayerWindow.swift
//  KinoPubAppleClient
//

#if os(macOS)
import SwiftUI
import AVKit

/// One player window: the shared `PlayerView` for the session `id`. A window restored after a relaunch has no
/// session any more and closes itself.
struct MacPlayerWindow: View {
  let id: UUID?
  @Environment(\.appContext) private var appContext
  @Environment(PlayerSessions.self) private var sessions
  @Environment(\.dismissWindow) private var dismissWindow
  /// The player reads navigation for «Страница сериала»; a player window has its own.
  @State private var navigationState = NavigationState()

  var body: some View {
    if let id, let presentation = sessions.presentation(for: id) {
      RouteDestinations.player(presentation.item, watchMode: presentation.watchMode, shuffle: presentation.shuffle,
                               appContext: appContext)
        .environment(navigationState)
        .environment(\.closePlayer) { dismissWindow() }
        .environment(\.openShowFromPlayer) { show in
          sessions.pendingShow = show
          dismissWindow()
        }
        .background(Color.black)
        .onDisappear { sessions.remove(id) }
    } else {
      Color.black.onAppear { dismissWindow() }
    }
  }
}

/// AVKit's own Mac view with floating controls: the interim transport until our own controls (step 7).
struct MacAVPlayerView: NSViewRepresentable {
  let player: AVPlayer

  func makeNSView(context: Context) -> AVPlayerView {
    let view = AVPlayerView()
    view.player = player
    view.controlsStyle = .floating
    view.allowsPictureInPicturePlayback = true
    view.showsFullScreenToggleButton = true
    return view
  }

  func updateNSView(_ view: AVPlayerView, context: Context) {
    if view.player !== player { view.player = player }
  }
}
#endif
