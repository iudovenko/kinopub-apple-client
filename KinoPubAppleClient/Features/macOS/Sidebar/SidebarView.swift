//
//  SidebarView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

#if os(macOS)
/// The Mac main window: the sidebar and the selected section. Below 1100 pt the sidebar folds away by itself unless
/// the user has shown or hidden it.
struct SidebarView: View {
  @Environment(NavigationState.self) var navigationState: NavigationState
  /// One catalog for the window: the sidebar badge and the downloads screen read the same list.
  /// Built once, on first use (a struct init runs on every redraw; `LazyModel` keeps only the first).
  @State private var downloadsHolder = LazyModel {
    DownloadsCatalog(downloadsDatabase: AppContext.shared.downloadedFilesDatabase,
                     downloadManager: AppContext.shared.downloadManager)
  }
  private var downloads: DownloadsCatalog { downloadsHolder.value }
  /// Set once the user toggles the sidebar: the width no longer decides.
  @State private var userToggledSidebar = false
  @State private var settingVisibility = false

  var body: some View {
    @Bindable var navigationState = navigationState
    NavigationSplitView(columnVisibility: $navigationState.columnVisibility) {
      Sidebar(selection: $navigationState.selectedTab, activeDownloads: downloads.activeDownloads.count)
    } detail: {
      SidebarNavigationDetail(selection: navigationState.selectedTab, downloads: downloads)
    }
    .tint(Color.KinoPub.text)
    .onGeometryChange(for: Bool.self) { $0.size.width < 1100 } action: { narrow in
      let wanted: NavigationSplitViewVisibility = narrow ? .detailOnly : .automatic
      guard !userToggledSidebar, navigationState.columnVisibility != wanted else { return }
      settingVisibility = true
      navigationState.columnVisibility = wanted
    }
    .onChange(of: navigationState.columnVisibility) {
      if settingVisibility { settingVisibility = false } else { userToggledSidebar = true }
    }
  }
}
#endif
