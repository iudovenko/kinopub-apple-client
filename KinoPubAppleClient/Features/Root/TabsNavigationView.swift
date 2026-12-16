//
//  TabsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

#if os(iOS)
import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct TabsNavigationView: View {
  
  @Environment(\.appContext) var appContext
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(AuthState.self) var authState: AuthState
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// The TV tab is hidden until it works reliably; Profile has the switch.
  @AppStorage(AppFeatureFlags.showTVTabKey) private var showTVTab = false

  @AppStorage(WatchStatusStore.enabledKey) private var showWatchStatus = true
  /// iPad: the tabs are in the sidebar now (reported from inside a tab, where the placement is known).
  @State private var tabsInSidebar = false

  var body: some View {
    @Bindable var authState = authState
    @Bindable var navigationState = navigationState
    TabView(selection: $navigationState.selectedTab) {
      mainTab
      searchTab
      if showTVTab { tvTab }
      libraryTab
      profileTab
      findTab
    }
    .tabViewStyle(.sidebarAdaptable)
    .onChange(of: showTVTab) { _, shown in
      if !shown, navigationState.selectedTab == .tv { navigationState.selectedTab = .main }
    }
    // The sidebar fills the selected row with the tint when it has focus and draws the label white on it: a grey
    // fill keeps «Главная» readable; the tab bar draws the selected name in the tint, so there it stays white. Inside
    // each tab white is the tint again.
    .tint(tabsInSidebar ? Color(white: 0.45) : Color.KinoPub.text)
    .tabBarMinimizeBehavior(.onScrollDown)
    .environment(\.screenInset, sizeClass == .regular ? 20 : 16)
    // Content scrolling under the bars fades softly into the glass, with no hairline under the toolbar (as in the
    // mockups).
    .scrollEdgeEffectStyle(.soft, for: .top)
    // Poster marks (✓, progress, "5 of 10", ↓) for every grid and shelf, from data already on the device.
    .environment(\.titleNavigation, navigationState.titleNavigation)
    .standardPosterContextActions(contentService: appContext.contentService)
    .environment(\.watchStatus, showWatchStatus ? { WatchStatusStore.shared.status(for: $0) } : { _ in nil })
    .task {
      WatchStatusStore.shared.downloadsDatabase = appContext.downloadedFilesDatabase
      WatchStatusStore.shared.reload()
    }
    // A floating capsule at the bottom: a strip across the top covered the iPad tab bar / sidebar toggle and the
    // navigation bar buttons. It takes no touches, so nothing under it is blocked.
    .overlay(alignment: .bottom) {
      // Home says it in its own banner under the title.
      if !network.isOnline, navigationState.selectedTab != .main {
        offlineBanner
          .padding(.bottom, sizeClass == .compact ? 64 : 20)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
#if os(iOS)
    .fullScreenCover(item: $navigationState.player, onDismiss: {
      errorHandler.isSuppressed = false
      navigationState.playerDidDismiss()
    }) { presentation in
      RouteDestinations.player(presentation.item, watchMode: presentation.watchMode, shuffle: presentation.shuffle,
                               appContext: appContext)
        .id(presentation.id)
        .environment(navigationState)
        .environment(errorHandler)
        .environment(network)
    }
    // No error toasts (or their announcement / haptic) from the screens underneath while the video plays.
    .onChange(of: navigationState.player != nil) { _, presented in
      if presented { errorHandler.isSuppressed = true }
    }
#endif
    .onChange(of: network.isOnline) { _, isOnline in
      // VoiceOver users cannot see the banner appear: announce connectivity changes.
      AccessibilityNotification.Announcement(String(localized: isOnline ? "Online_Restored" : "Offline_Banner")).post()
    }
    .animation(.easeInOut(duration: 0.25), value: network.isOnline)
    .sheet(isPresented: $authState.shouldShowAuthentication, content: {
      AuthView(model: AuthModel(authService: appContext.authService,
                                authState: authState,
                                errorHandler: errorHandler))
    })
    .environment(navigationState)
    .environment(errorHandler)
    .task {
      await authState.check()
    }
  }

  private var offlineBanner: some View {
    Label("Offline_Banner", systemImage: "wifi.slash")
      .font(.footnote.weight(.semibold))
      .foregroundStyle(Color.KinoPub.text)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .glassEffect(.regular, in: .capsule)
      .padding(.horizontal, 16)
      .allowsHitTesting(false)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("offlineBanner")
  }
  
  @TabContentBuilder<NavigationTabs>
  var mainTab: some TabContent<NavigationTabs> {
    Tab("Main", systemImage: "house", value: NavigationTabs.main) {
      MainView()
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  @TabContentBuilder<NavigationTabs>
  var tvTab: some TabContent<NavigationTabs> {
    Tab("Tab_TV", systemImage: "tv", value: NavigationTabs.tv) {
      TVChannelsView(model: TVChannelsModel(content: appContext.contentService))
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  /// Bookmarks and downloads behind one switch (no count on the tab: the running downloads show on the switch).
  @TabContentBuilder<NavigationTabs>
  var libraryTab: some TabContent<NavigationTabs> {
    Tab("Tab_Library", systemImage: "books.vertical", value: NavigationTabs.bookmarks) {
      LibraryView(bookmarks: BookmarksCatalog(itemsService: appContext.contentService,
                                              authState: authState,
                                              errorHandler: errorHandler),
                  downloads: DownloadsCatalog(downloadsDatabase: appContext.downloadedFilesDatabase,
                                              downloadManager: appContext.downloadManager))
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  /// One search for the whole app: the system's search tab (a round magnifier at the end of the tab bar).
  @TabContentBuilder<NavigationTabs>
  var findTab: some TabContent<NavigationTabs> {
    Tab(value: NavigationTabs.find, role: .search) {
      SearchView(model: SearchModel(content: appContext.contentService), role: .search)
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  @TabContentBuilder<NavigationTabs>
  var profileTab: some TabContent<NavigationTabs> {
    Tab(value: NavigationTabs.profile) {
      ProfileView(model: ProfileModel(userService: appContext.userService,
                                      errorHandler: errorHandler,
                                      authState: authState))
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    } label: {
      // In the sidebar, offline: «Профиль» over a grey «нет связи», as on the board.
      Label {
        if !network.isOnline && tabsInSidebar {
          VStack(alignment: .leading, spacing: 1) {
            Text("Profile")
            Text("Sidebar_NoConnection").font(.caption).foregroundStyle(.secondary)
          }
        } else {
          Text("Profile")
        }
      } icon: {
        Image(systemName: "person.crop.circle")
      }
    }
  }

  @TabContentBuilder<NavigationTabs>
  var searchTab: some TabContent<NavigationTabs> {
    // A regular tab named for what it offers (collections, genres, picks), not the system's search button.
    Tab("Tab_Discover", systemImage: "safari", value: NavigationTabs.search) {
      SearchView(model: SearchModel(content: appContext.contentService, searchField: false))
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }
}

/// White tint inside a tab, and tells the tab view whether its tabs are in the sidebar.
private struct TabContentTint: ViewModifier {
  @Binding var inSidebar: Bool
  @Environment(\.tabBarPlacement) private var placement

  func body(content: Content) -> some View {
    content
      .tint(Color.KinoPub.text)
      .onChange(of: placement, initial: true) { _, placement in inSidebar = placement == .sidebar }
  }
}

struct TabsNavigationView_Previews: PreviewProvider {
  static var previews: some View {
    TabsNavigationView()
  }
}
#endif
