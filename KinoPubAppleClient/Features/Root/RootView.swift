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

extension View {
  func appChrome() -> some View { modifier(AppChrome()) }
}
