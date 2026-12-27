//
//  TabsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

#if os(iOS) || os(tvOS)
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

  /// Only a TV has the switch (Profile), see `ChromeMetrics.offersTabsOnTop`.
  @AppStorage(AppFeatureFlags.tabsOnTopKey) private var tabsOnTop = false

  /// iPad: the tabs are in the sidebar now (reported from inside a tab, where the placement is known).
  @State private var tabsInSidebar = false

  var body: some View {
    @Bindable var navigationState = navigationState
    TabView(selection: $navigationState.selectedTab) {
#if os(tvOS)
      // A TV puts the search first, as the system apps do (docs/specs/tvos.md §1.1).
      findTab
#endif
      mainTab
      searchTab
      libraryTab
      if showTVTab { tvTab }
      profileTab
#if !os(tvOS)
      findTab
#endif
    }
    .sidebarAdaptableTabs(onTop: tabsOnTop)
    .modifier(StartCover())
    .onChange(of: showTVTab) { _, shown in
      if !shown, navigationState.selectedTab == .tv { navigationState.selectedTab = .main }
    }
    // The sidebar fills the selected row with the tint when it has focus and draws the label white on it: a grey
    // fill keeps «Главная» readable; the tab bar draws the selected name in the tint (the system blue). Inside
    // each tab white is the tint again.
    .tint(tabsInSidebar ? Color(white: 0.45) : PlatformChrome.platformDefault.metrics.selectedTabTint)
    .minimizesTabBarOnScroll()
    .platformChrome(.resolved(sizeClass: sizeClass))
    // Content scrolling under the bars fades softly into the glass, with no hairline under the toolbar (as in the
    // mockups).
    .scrollEdgeEffectStyle(.soft, for: .top)
    // A floating capsule at the bottom: a strip across the top covered the iPad tab bar / sidebar toggle and the
    // navigation bar buttons. It takes no touches, so nothing under it is blocked.
    .overlay(alignment: .bottom) {
      // Home says it in its own banner under the title.
      if !network.isOnline, navigationState.selectedTab != .main {
        offlineBanner
          .padding(.bottom, sizeClass == .compact ? 64 : 20)
          .motionTransition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .onChange(of: network.isOnline) { _, isOnline in
      // VoiceOver users cannot see the banner appear: announce connectivity changes.
      AccessibilityNotification.Announcement(String(localized: isOnline ? "Online_Restored" : "Offline_Banner")).post()
    }
    .animation(.easeInOut(duration: 0.25), value: network.isOnline)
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
      libraryContent
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  @ViewBuilder
  private var libraryContent: some View {
    let bookmarks = BookmarksCatalog(itemsService: appContext.contentService, authState: authState,
                                     errorHandler: errorHandler)
#if os(tvOS)
    // A TV has no downloads (docs/specs/tvos.md §1.1): the library is the bookmarks.
    BookmarksView(catalog: bookmarks)
#else
    LibraryView(bookmarks: bookmarks,
                downloads: DownloadsCatalog(downloadsDatabase: appContext.downloadedFilesDatabase,
                                            downloadManager: appContext.downloadManager))
#endif
  }

  /// One search for the whole app: the system's search tab (a round magnifier at the end of the tab bar).
  @TabContentBuilder<NavigationTabs>
  var findTab: some TabContent<NavigationTabs> {
    Tab(value: NavigationTabs.find, role: .search) {
      SearchView(model: SearchModel(content: appContext.contentService), role: .search)
        .modifier(TabContentTint(inSidebar: $tabsInSidebar))
    }
  }

  /// «Настройки» on a TV: the screen is laid out as the system's (see `ChromeMetrics.profileIsSettings`).
  private var namesSettings: Bool { PlatformChrome.platformDefault.metrics.profileIsSettings }
  private var profileTitle: LocalizedStringKey { namesSettings ? "Tab_Settings" : "Profile" }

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
            Text(profileTitle)
            Text("Sidebar_NoConnection").font(.caption).foregroundStyle(.secondary)
          }
        } else {
          Text(profileTitle)
        }
      } icon: {
        Image(systemName: namesSettings ? "gearshape" : "person.crop.circle")
      }
    }
    // An icon at the trailing end of the iPad tab bar (as the Apple TV app's account): with the sidebar toggle the
    // bar of an 11" iPad in portrait has room for three named tabs only and hid «Профиль» behind «›». The sidebar,
    // the phone's tab bar, the foldable's rail and the TV keep it as before; VoiceOver still reads «Профиль».
    .tabPlacement(.pinned)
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

#Preview {
  TabsNavigationView()
}
#endif
