//
//  AppDelegate.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 24.07.2023.
//

import Foundation
import SwiftUI
import KinoPubUI

#if os(iOS)
class AppDelegate: NSObject, UIApplicationDelegate {
  
  /// Orientations of every screen but the player on a phone screen. Other screens (iPad, a foldable unfolded)
  /// always rotate freely: see `application(_:supportedInterfaceOrientationsFor:)`.
  static let screensOrientations: UIInterfaceOrientationMask = .portrait

  /// What a phone screen may rotate to now: the player widens it while it is open.
  static var orientationLock = screensOrientations

  /// A small screen (an iPhone, a foldable folded), not the phone idiom: an unfolded foldable is a phone idiom
  /// with an iPad-sized screen (docs/specs/foldable.md §2).
  static func isPhoneScreen(_ window: UIWindow? = nil) -> Bool {
    let scene = window?.windowScene
      ?? UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
      ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
    let size = scene?.screen.bounds.size ?? .zero
    return ScreenClass.isPhoneScreen(isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone, screenSize: size)
  }
  
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    #if os(iOS) && !targetEnvironment(macCatalyst)
    DownloadActivity.shared.start(manager: AppContext.shared.downloadManager)
    #endif
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    #if DEBUG
    // Landscape checks on a simulator that ignores the UI test's rotation (a headless iPhone simulator).
    if UserDefaults.standard.bool(forKey: "forceLandscape") {
      AppDelegate.orientationLock = .landscapeRight
      Task { @MainActor in
        try? await Task.sleep(for: .seconds(1))
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
          scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
          scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
      }
    }
    #endif
    return true
  }
  
  /// The system relaunched the app to hand over background downloads that finished while it was not running.
  func application(_ application: UIApplication,
                   handleEventsForBackgroundURLSession identifier: String,
                   completionHandler: @escaping () -> Void) {
    AppContext.shared.downloadManager.backgroundCompletionHandler = completionHandler
  }

  func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
#if DEBUG
    if UserDefaults.standard.bool(forKey: "forceLandscape") { return AppDelegate.orientationLock }
#endif
    return AppDelegate.isPhoneScreen(window) ? AppDelegate.orientationLock : .all
  }
}
#endif

#if os(macOS)
class AppDelegate: NSObject, NSApplicationDelegate {
  
  var window: NSWindow?
  
  func applicationDidFinishLaunching(_ notification: Notification) {
    // The app is dark only; the iOS Info.plist key does nothing on a Mac. This covers Settings and menus too.
    NSApp.appearance = NSAppearance(named: .darkAqua)
  }
}
#endif
