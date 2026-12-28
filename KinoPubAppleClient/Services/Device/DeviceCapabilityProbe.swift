//
//  DeviceCapabilityProbe.swift
//  KinoPubAppleClient
//
//  What this device is and can play, from the system (VideoToolbox, AVFoundation, the screens, `hw.machine`). The
//  mapping to capabilities and settings is `DeviceCapabilities` / `DeviceSettingsPlan` in KinoPubBackend (tested
//  there); this is only the facts and the names the account shows.
//

import AVFoundation
import Foundation
import KinoPubBackend
import VideoToolbox
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum DeviceCapabilityProbe {

  @MainActor
  static func facts() -> DeviceFacts {
    DeviceFacts(platform: platform,
                decodesHEVC: VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC),
                showsHDR: AVPlayer.eligibleForHDRPlayback,
                machine: machine,
                screenPixels: screenPixels)
  }

  @MainActor
  static var platform: DevicePlatform {
    #if os(tvOS)
    return .tv
    #elseif os(macOS)
    return .mac
    #else
    return UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
    #endif
  }

  /// «AppleTV14,1», «iPhone18,1»; a Mac's model («Mac16,1»). The simulator says what it simulates.
  static var machine: String {
    if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
    #if os(macOS)
    return sysctlString("hw.model") ?? "Mac"
    #else
    return sysctlString("hw.machine") ?? "unknown"
    #endif
  }

  /// «tvOS 26.2 · KinoPub 1.3 (12)».
  @MainActor
  static var software: String {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let system = "\(systemName) \(version.majorVersion).\(version.minorVersion)"
      + (version.patchVersion > 0 ? ".\(version.patchVersion)" : "")
    let info = Bundle.main.infoDictionary
    let app = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    return "\(system) · KinoPub \(app)"
  }

  /// «KinoPub · Apple TV»: what the account lists. Never the name the person gave the device.
  @MainActor
  static var title: String {
    switch platform {
    case .phone: "KinoPub · iPhone"
    case .pad: "KinoPub · iPad"
    case .tv: "KinoPub · Apple TV"
    case .mac: "KinoPub · Mac"
    }
  }

  @MainActor
  private static var systemName: String {
    #if os(macOS)
    return "macOS"
    #else
    return UIDevice.current.systemName
    #endif
  }

  /// The longest side of the largest screen in backing pixels (a Mac: of any attached screen).
  @MainActor
  private static var screenPixels: Int? {
    #if os(macOS)
    return NSScreen.screens.map { Int(max($0.frame.width, $0.frame.height) * $0.backingScaleFactor) }.max()
    #else
    // An iPhone or iPad never asks for 4K; an Apple TV goes by its model.
    return nil
    #endif
  }

  private static func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var bytes = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(cString: bytes)
  }
}
