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
  /// The player reads navigation for «Страница сериала»; a player window has its own, which nothing shows: a push
  /// onto it opens the show in the main window.
  @State private var navigationState = NavigationState()

  var body: some View {
    if let id, let presentation = sessions.presentation(for: id) {
      RouteDestinations.player(presentation.item, watchMode: presentation.watchMode, shuffle: presentation.shuffle,
                             start: presentation.start,
                               appContext: appContext)
        .environment(navigationState)
        .onChange(of: navigationState.mainRoutes.last) { _, route in
          guard case .episodes(let show)? = route else { return }
          sessions.pendingShow = show
          dismissWindow()
        }
        .background(Color.black)
        // As the main window: the shared menus draw their own chevron.
        .menuIndicator(.hidden)
        .onDisappear { sessions.remove(id) }
    } else {
      Color.black.onAppear { dismissWindow() }
    }
  }
}

/// AVKit's own Mac view with floating controls: the interim transport until our own controls (step 7).
/// `onPointerActivity`: the pointer moved or clicked over the video, when AVKit shows its bar. AVPlayerView keeps
/// those events to itself (SwiftUI's hover never fired), so a local event monitor of the window reports them.
struct MacAVPlayerView: NSViewRepresentable {
  let player: AVPlayer
  var onPointerActivity: (() -> Void)?

  func makeNSView(context: Context) -> AVPlayerView {
    let view = AVPlayerView()
    view.player = player
    view.controlsStyle = .floating
    view.allowsPictureInPicturePlayback = true
    view.showsFullScreenToggleButton = true
    context.coordinator.attach(to: view)
    return view
  }

  func updateNSView(_ view: AVPlayerView, context: Context) {
    if view.player !== player { view.player = player }
    context.coordinator.onPointerActivity = onPointerActivity
  }

  static func dismantleNSView(_ view: AVPlayerView, coordinator: Coordinator) {
    coordinator.detach()
  }

  func makeCoordinator() -> Coordinator { Coordinator(onPointerActivity: onPointerActivity) }

  @MainActor
  final class Coordinator {
    var onPointerActivity: (() -> Void)?
    private var monitor: Any?
    private var lastReport = Date.distantPast
    private weak var view: NSView?

    init(onPointerActivity: (() -> Void)?) { self.onPointerActivity = onPointerActivity }

    func attach(to view: NSView) {
      self.view = view
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .scrollWheel]) { [weak self] event in
        MainActor.assumeIsolated { self?.handle(event) }
        return event
      }
    }

    func detach() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }

    private func handle(_ event: NSEvent) {
      guard let view, let window = view.window, event.window === window else { return }
      // Moves are only delivered to windows that ask for them.
      if !window.acceptsMouseMovedEvents { window.acceptsMouseMovedEvents = true }
      let point = view.convert(event.locationInWindow, from: nil)
      guard view.bounds.contains(point), Date.now.timeIntervalSince(lastReport) > 0.5 else { return }
      lastReport = .now
      onPointerActivity?()
    }
  }
}
#endif
