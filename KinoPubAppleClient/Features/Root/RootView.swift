//
//  RootView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 17.07.2023.
//

import SwiftUI
import KinoPubKit
import KinoPubUI
import KinoPubBackend

/// One window's root (docs/specs/mac-architecture.md §3.5): it owns the window's navigation, so two Mac windows or
/// two iPad scenes never share a selection, and puts the shared chrome on the platform's container.
struct RootView: View {
  @State private var navigationState = NavigationState()

  var body: some View {
    container
      .appChrome()
      .playerPresentation()
      .platformProgressStyle()
      .environment(navigationState)
  }

  @ViewBuilder
  private var container: some View {
#if os(iOS) || os(tvOS)
    TabsNavigationView()
#else
    // Every shared screen takes its iPad (regular) layout in a Mac window.
    SidebarView()
      .environment(\.horizontalSizeClass, .regular)
      .platformChrome(.mac)
      // The shared menus draw their own chevron (as on iOS); the Mac would add its indicator next to it.
      .menuIndicator(.hidden)
#endif
  }
}

/// What every window's container needs, whatever the platform: poster marks and actions, opening titles, the
/// sign-in sheet and the session check. The iOS tab view and the Mac sidebar both get it from here.
private struct AppChrome: ViewModifier {
  @Environment(\.appContext) private var appContext
  @Environment(NavigationState.self) private var navigationState
  @Environment(ErrorHandler.self) private var errorHandler
  @Environment(AuthState.self) private var authState
  @AppStorage(WatchStatusStore.enabledKey) private var showWatchStatus = true
  @State private var pendingLink: DeepLink?

  func body(content: Content) -> some View {
    @Bindable var authState = authState
    content
      // Poster marks (✓, progress, "5 of 10", ↓) for every grid and shelf, from data already on the device.
      .environment(\.titleNavigation, navigationState.titleNavigation)
      .standardPosterContextActions(contentService: appContext.contentService)
      .environment(\.watchStatus, showWatchStatus ? WatchStatusMarks(WatchStatusStore.shared) : .none)
      .task {
        WatchStatusStore.shared.downloadsDatabase = appContext.downloadedFilesDatabase
        WatchStatusStore.shared.reload()
      }
      .sheet(isPresented: $authState.shouldShowAuthentication) {
        AuthView(model: AuthModel(authService: appContext.authService,
                                  authState: authState,
                                  errorHandler: errorHandler))
#if os(macOS)
        .frame(width: 600, height: 600)
#endif
      }
      .task { await authState.check() }
      // `kinopub://` links (the Apple TV Top Shelf): followed once signed in.
      .onOpenURL { url in pendingLink = DeepLink(url: url) }
      .task { if let url = DeepLinkLaunch.url { pendingLink = DeepLink(url: url) } }
      .task(id: DeepLinkTrigger(link: pendingLink, signedIn: authState.userState == .authorized)) {
        guard let link = pendingLink, authState.userState == .authorized else { return }
        pendingLink = nil
        // Its own task: clearing the link restarts this one, which cancelled a «play» link while its title loaded.
        Task { await navigationState.open(link, content: appContext.contentService) }
      }
  }
}

private struct DeepLinkTrigger: Equatable {
  let link: DeepLink?
  let signedIn: Bool
}

/// The one way a player appears (docs/specs/mac-architecture.md §3.4): every caller sets `NavigationState.player`;
/// iOS covers the whole screen, a Mac opens a player window.
private struct PlayerPresenter: ViewModifier {
  @Environment(\.appContext) private var appContext
  @Environment(NavigationState.self) private var navigationState
  @Environment(ErrorHandler.self) private var errorHandler
  @Environment(NetworkMonitor.self) private var network
#if os(macOS)
  @Environment(PlayerSessions.self) private var sessions
  @Environment(\.openWindow) private var openWindow
#endif

  func body(content: Content) -> some View {
    @Bindable var navigationState = navigationState
    content
#if os(iOS) || os(tvOS)
      .fullScreenCover(item: $navigationState.player, onDismiss: dismissed, content: player)
#else
      // A Mac player gets its own window; the request is handed over and cleared at once.
      .onChange(of: navigationState.player?.id) {
        guard let presentation = navigationState.player else { return }
        openWindow(id: "player", value: sessions.register(presentation))
        navigationState.player = nil
      }
      .onChange(of: sessions.dismissals) {
        // Error toasts stay quiet only while some player window is open.
        errorHandler.isSuppressed = !sessions.isEmpty
        navigationState.playerDidDismiss()
      }
      .onChange(of: sessions.pendingShow) {
        guard let show = sessions.pendingShow else { return }
        sessions.pendingShow = nil
        navigationState.push(.episodes(show))
      }
#endif
      // No error toasts (or their announcement / haptic) from the screens underneath while the video plays.
      .onChange(of: navigationState.player != nil) { _, presented in
        if presented { errorHandler.isSuppressed = true }
      }
  }

  private func dismissed() {
    errorHandler.isSuppressed = false
    navigationState.playerDidDismiss()
  }

#if os(iOS) || os(tvOS)
  private func player(_ presentation: PlayerPresentation) -> some View {
    RouteDestinations.player(presentation.item, watchMode: presentation.watchMode, shuffle: presentation.shuffle,
                             start: presentation.start,
                             appContext: appContext)
      .id(presentation.id)
      .environment(navigationState)
      .environment(errorHandler)
      .environment(network)
  }
#endif
}

extension View {
  func appChrome() -> some View { modifier(AppChrome()) }
  func playerPresentation() -> some View { modifier(PlayerPresenter()) }
}
