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
struct SidebarView: View {
  
  @Environment(\.appContext) var appContext
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(AuthState.self) var authState: AuthState
  
  var body: some View {
    @Bindable var authState = authState
    @Bindable var navigationState = navigationState
    NavigationSplitView(columnVisibility: $navigationState.columnVisibility) {
      Sidebar(selection: $navigationState.selectedTab)
    } detail: {
      SidebarNavigationDetail(selection: $navigationState.selectedTab)
    }
    .accentColor(Color.KinoPub.accent)
    .sheet(isPresented: $authState.shouldShowAuthentication, content: {
      AuthView(model: AuthModel(authService: appContext.authService,
                                authState: authState,
                                errorHandler: errorHandler))
      .frame(width: 600, height: 600)
    })
    .environment(\.titleNavigation, navigationState.titleNavigation)
    .standardPosterContextActions(contentService: appContext.contentService)
    .environment(navigationState)
    .environment(errorHandler)
    .task {
      await authState.check()
    }
  }

}

struct SideBarView_Previews: PreviewProvider {
  static var previews: some View {
    SidebarView()
  }
}

#endif
