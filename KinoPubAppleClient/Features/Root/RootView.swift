//
//  RootView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 17.07.2023.
//

import SwiftUI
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
      .environment(navigationState)
  }

  @ViewBuilder
  private var container: some View {
#if os(iOS)
    TabsNavigationView()
#else
    // Every shared screen takes its iPad (regular) layout in a Mac window.
    SidebarView()
      .environment(\.horizontalSizeClass, .regular)
      .environment(\.screenInset, 20)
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

  func body(content: Content) -> some View {
    @Bindable var authState = authState
    content
      // Poster marks (✓, progress, "5 of 10", ↓) for every grid and shelf, from data already on the device.
      .environment(\.titleNavigation, navigationState.titleNavigation)
      .standardPosterContextActions(contentService: appContext.contentService)
      .environment(\.watchStatus, showWatchStatus ? { WatchStatusStore.shared.status(for: $0) } : { _ in nil })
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
  }
}

/// The one way a player appears (docs/specs/mac-architecture.md §3.4): every caller sets `NavigationState.player`;
/// iOS covers the whole screen. A Mac shows a sheet until it gets its own player window.
private struct PlayerPresenter: ViewModifier {
  @Environment(\.appContext) private var appContext
  @Environment(NavigationState.self) private var navigationState
  @Environment(ErrorHandler.self) private var errorHandler
  @Environment(NetworkMonitor.self) private var network

  func body(content: Content) -> some View {
    @Bindable var navigationState = navigationState
    content
#if os(iOS)
      .fullScreenCover(item: $navigationState.player, onDismiss: dismissed, content: player)
#else
      .sheet(item: $navigationState.player, onDismiss: dismissed) { presentation in
        player(presentation)
          .frame(minWidth: 960, idealWidth: 1280, minHeight: 540, idealHeight: 720)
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

  private func player(_ presentation: PlayerPresentation) -> some View {
    RouteDestinations.player(presentation.item, watchMode: presentation.watchMode, shuffle: presentation.shuffle,
                             appContext: appContext)
      .id(presentation.id)
      .environment(navigationState)
      .environment(errorHandler)
      .environment(network)
  }
}

extension View {
  func appChrome() -> some View { modifier(AppChrome()) }
  func playerPresentation() -> some View { modifier(PlayerPresenter()) }
}
