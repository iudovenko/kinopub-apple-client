//
//  KinoPubAppleClientApp.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 17.07.2023.
//

import SwiftUI

enum WindowSize {
  static let macos = CGSize(width: 1280, height: 720)
}

@main
struct KinoPubAppleClientApp: App {
  
  @State var navigationState = NavigationState()
  @State var errorHandler = ErrorHandler()
  @State var networkMonitor = NetworkMonitor.shared
  @State var authState = AuthState(authService: AppContext.shared.authService,
                                         accessTokenService: AppContext.shared.accessTokenService)
  
#if os(macOS)
  @State var windowSettings = WindowSettings()
#endif
  
#if os(iOS)
  @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
#endif
  
#if os(macOS)
  @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
#endif

#if os(iOS)
  init() {
    LogExport.startAppJournal()
    // The picked segment is the app's primary selection: white with black text (as in the mockups).
    let segments = UISegmentedControl.appearance()
    segments.selectedSegmentTintColor = .white
    segments.setTitleTextAttributes([.foregroundColor: UIColor.black], for: .selected)
    segments.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
  }
#endif
  
  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(\.appContext, AppContext.shared)
        .environment(navigationState)
        .environment(authState)
        .environment(errorHandler)
        .environment(networkMonitor)
        .task {
          errorHandler.sessionIsAlive = { authState.userState == .authorized }
          errorHandler.refreshSession = { Task { await authState.check() } }
        }
#if os(macOS)
        .frame(minWidth: WindowSize.macos.width, minHeight: WindowSize.macos.height)
#endif
    }
#if os(macOS)
    .windowResizability(.contentSize)
#endif
    
#if os(macOS)
    Settings {
      SettingsView()
        .environmentObject(windowSettings)
    }
#endif
  }
}
