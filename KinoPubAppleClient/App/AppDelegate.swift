//
//  AppDelegate.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 24.07.2023.
//

import Foundation
import SwiftUI

#if os(iOS)
class AppDelegate: NSObject, UIApplicationDelegate {
  
  // This flag is used to lock orientation on the player view
  static var orientationLock = UIInterfaceOrientationMask.all
  
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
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
    return AppDelegate.orientationLock
  }
}
#endif

#if os(macOS)
class AppDelegate: NSObject, NSApplicationDelegate {
  
  var window: NSWindow?
  
  func applicationDidFinishLaunching(_ notification: Notification) {
  }
}
#endif
