//
//  DeviceDescription.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend
import KinoPubLogging
import OSLog
#if canImport(UIKit)
import UIKit
#endif

/// This device in the account's list on the site: «Apple TV · AppleTV14,1 · tvOS 27.3, KinoWatch 2.0».
@MainActor
enum DeviceDescription {
  /// The system gives apps the kind of a device, not the name its owner chose. A Mac's network name stays on the Mac.
  static var title: String {
#if canImport(UIKit)
    UIDevice.current.name
#else
    "Mac"
#endif
  }

  static var hardware: String {
#if targetEnvironment(simulator)
    ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
#else
    systemValue(hardwareKey) ?? "Apple"
#endif
  }

  static var software: String {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    return "\(system), KinoWatch \(version)"
  }

  /// Tells the server once the session is known to work. A failure is not shown: the next launch tells it again.
  static func report(using actions: UserActionsService) async {
#if DEBUG
    // Made-up screens have no account.
    if UserDefaults.standard.bool(forKey: "seedFixtures") { return }
#endif
    do {
      try await actions.notifyDevice(title: title, hardware: hardware, software: software)
      Logger.app.info("Device reported: \(hardware, privacy: .public), \(software, privacy: .public)")
    } catch {
      Logger.app.error("Device report failed: \(String(reflecting: error), privacy: .public)")
    }
  }

  private static var system: String {
#if canImport(UIKit)
    "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
#else
    {
      let version = ProcessInfo.processInfo.operatingSystemVersion
      return "macOS \(version.majorVersion).\(version.minorVersion)"
    }()
#endif
  }

#if os(macOS)
  private static let hardwareKey = "hw.model"
#else
  private static let hardwareKey = "hw.machine"
#endif

  private static func systemValue(_ key: String) -> String? {
    var size = 0
    guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(key, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
  }
}
