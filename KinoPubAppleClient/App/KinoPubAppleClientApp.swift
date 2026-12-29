//
//  KinoPubAppleClientApp.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 17.07.2023.
//

import SwiftUI
import KinoPubUI

enum WindowSize {
  /// The Mac main window: 1440 × 900 at first, never under 960 × 640 (docs/specs/mac.md §1).
  static let macos = CGSize(width: 1440, height: 900)
  static let macosMinimum = CGSize(width: 960, height: 640)
}

@main
struct KinoPubAppleClientApp: App {
  
  @State var errorHandler = ErrorHandler()
  @State var networkMonitor = NetworkMonitor.shared
  @State var authState = AuthState(authService: AppContext.shared.authService,
                                   accessTokenService: AppContext.shared.accessTokenService,
                                   onUserStateChange: { state, signedIn in
                                     if state == .authorized {
                                       DeviceSync.shared.run(service: AppContext.shared.deviceService, afterSignIn: signedIn)
                                     } else {
                                       DeviceSync.shared.reset()
                                     }
                                   })
  
#if os(macOS)
  @State var windowSettings = WindowSettings()
  @State var playerSessions = PlayerSessions()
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
  
  /// DEBUG `-forceReduceMotion YES` (review step C): UI tests check the reduced transitions.
  private static var forceReduceMotion: Bool {
#if DEBUG
    UserDefaults.standard.bool(forKey: "forceReduceMotion")
#else
    false
#endif
  }

  var body: some Scene {
    WindowGroup {
      Group {
        // Snapshot tests of components draw in this window: nothing of the app under them (DEBUG only).
        if SnapshotHost.isOn { Color.black.ignoresSafeArea() } else { RootView() }
      }
        .environment(\.appContext, AppContext.shared)
        .environment(authState)
        .environment(errorHandler)
        .environment(networkMonitor)
#if os(macOS)
        .environment(playerSessions)
#endif
        .forcedReduceMotion(Self.forceReduceMotion)
        .task {
          errorHandler.sessionIsAlive = { authState.userState == .authorized }
          errorHandler.refreshSession = { Task { await authState.revalidate() } }
          await SessionStart.rejections.setHandler { Task { @MainActor in await authState.revalidate(afterStreak: true) } }
        }
#if os(macOS)
        .frame(minWidth: WindowSize.macosMinimum.width, minHeight: WindowSize.macosMinimum.height)
        // A `kinopub://` link goes to the main window, never opens a second one.
        .handlesExternalEvents(preferring: ["kinopub"], allowing: ["kinopub"])
#endif
    }
#if os(macOS)
    .handlesExternalEvents(matching: ["kinopub"])
    .defaultSize(width: WindowSize.macos.width, height: WindowSize.macos.height)
    // One main window in v1 (docs/specs/mac-architecture.md §7): no ⌘N, so no second sign-in sheet.
    .commands { CommandGroup(replacing: .newItem) {} }
#endif

#if os(macOS)
    WindowGroup(id: "player", for: UUID.self) { $id in
      MacPlayerWindow(id: id)
        .forcedReduceMotion(Self.forceReduceMotion)
        .environment(\.appContext, AppContext.shared)
        .environment(authState)
        .environment(errorHandler)
        .environment(networkMonitor)
        .environment(playerSessions)
        .environmentObject(windowSettings)
        .onAppear { windowSettings.updateWindowLevel() }
        .frame(minWidth: 480, minHeight: 270)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 1280, height: 720)
    // A player window has no session after a relaunch: do not bring it back.
    .restorationBehavior(.disabled)
    .handlesExternalEvents(matching: [])
#endif
    
#if os(macOS)
    Settings {
      SettingsView()
        .environmentObject(windowSettings)
    }
#endif
  }
}
