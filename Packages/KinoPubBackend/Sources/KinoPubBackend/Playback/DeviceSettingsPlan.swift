//
//  DeviceSettingsPlan.swift
//  KinoPubBackend
//
//  What this device can play (HEVC, HDR, 4K) against what the account has the server send to it, as pure logic
//  (docs/specs/playback-1.3.md, B). The probe in the app gathers the facts; here they become capabilities, and the
//  capabilities with the server's settings and what was confirmed last time become a form to send, or nothing.
//

import Foundation

public enum DevicePlatform: String, Codable, Sendable {
  case phone, pad, tv, mac
}

/// What the app finds out about the hardware.
public struct DeviceFacts: Equatable, Sendable {
  public var platform: DevicePlatform
  /// `VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)`.
  public var decodesHEVC: Bool
  /// `AVPlayer.eligibleForHDRPlayback`: the screen (or the TV behind an Apple TV) shows HDR.
  public var showsHDR: Bool
  /// `hw.machine` («AppleTV14,1»), `hw.model` on a Mac.
  public var machine: String
  /// The longest side of the largest screen in pixels (a Mac's backing pixels), when known.
  public var screenPixels: Int?

  public init(platform: DevicePlatform, decodesHEVC: Bool, showsHDR: Bool, machine: String, screenPixels: Int? = nil) {
    self.platform = platform
    self.decodesHEVC = decodesHEVC
    self.showsHDR = showsHDR
    self.machine = machine
    self.screenPixels = screenPixels
  }
}

/// What the server could send to this device without it failing to play or wasting traffic.
public struct DeviceCapabilities: Codable, Equatable, Sendable {
  public var hevc: Bool
  public var hdr: Bool
  public var uhd: Bool

  public init(hevc: Bool, hdr: Bool, uhd: Bool) {
    self.hevc = hevc
    self.hdr = hdr
    self.uhd = uhd
  }

  /// The Apple TV HD: no HEVC, no 4K.
  public static let appleTVHD = "AppleTV5,3"

  /// HDR only with HEVC (the server's HDR is HEVC). 4K: an Apple TV 4K, a Mac with a 4K-or-larger screen; never an
  /// iPhone or iPad (their screens are smaller than 4K, and 4K costs traffic and room for downloads).
  public init(_ facts: DeviceFacts) {
    hevc = facts.decodesHEVC
    hdr = facts.decodesHEVC && facts.showsHDR
    switch facts.platform {
    case .phone, .pad: uhd = false
    case .tv: uhd = facts.decodesHEVC && facts.machine != Self.appleTVHD
    case .mac: uhd = facts.decodesHEVC && (facts.screenPixels ?? 0) >= 3840
    }
  }
}

/// What the server confirmed after our last write, with the capabilities it was written for
/// (`device.settings.lastWritten`).
public struct DeviceSettingsRecord: Codable, Equatable, Sendable {
  public var flags: DeviceFlags
  public var capabilities: DeviceCapabilities

  public init(flags: DeviceFlags, capabilities: DeviceCapabilities) {
    self.flags = flags
    self.capabilities = capabilities
  }
}

public enum DeviceSettingsPlan {

  /// The form to send, or nil: nothing to switch on, nothing changed since the last write, or a field the form needs
  /// is missing on the server (the stream kind and the server are never made up: a default could move the person to
  /// another server).
  /// - Only switches on (what the person switched on in their account stays on, whatever the device says).
  /// - Writes only when the capabilities differ from the ones of the last write; then a switch that differs from what
  ///   that write confirmed was changed on the site by the person, and is left alone.
  /// - Everything else (SSL, mixed playlist, stream kind, server) goes back as it is.
  public static func form(capabilities: DeviceCapabilities, server: DeviceSettings, last: DeviceSettingsRecord?) -> DeviceSettingsForm? {
    guard let current = server.flags,
          let ssl = server.flag(DeviceSettings.supportSsl),
          let mixed = server.flag(DeviceSettings.mixedPlaylist),
          let streaming = server.selected(DeviceSettings.streamingType)?.id,
          let location = server.selected(DeviceSettings.serverLocation)?.id else { return nil }
    if let last, last.capabilities == capabilities { return nil }

    func switchOn(_ wanted: Bool, _ now: Bool, _ confirmed: Bool?) -> Bool {
      if now { return true }
      guard wanted else { return false }
      // On after our write, off now: the person turned it off on the site.
      if let confirmed, confirmed != now { return false }
      return true
    }
    let hevc = switchOn(capabilities.hevc, current.hevc, last?.flags.hevc)
    let hdr = switchOn(capabilities.hdr && hevc, current.hdr, last?.flags.hdr)
    let uhd = switchOn(capabilities.uhd, current.uhd, last?.flags.uhd)
    let wanted = DeviceFlags(hevc: hevc, hdr: hdr, uhd: uhd)
    guard wanted != current else { return nil }
    return DeviceSettingsForm(supportSsl: ssl, supportHevc: hevc, supportHdr: hdr, support4k: uhd, mixedPlaylist: mixed,
                              streamingType: streaming, serverLocation: location)
  }

  /// Switches the server did not take (4K without the plan that allows it): for the journal, and so the next run
  /// does not take them for the person's own change.
  public static func ignored(sent: DeviceSettingsForm, confirmed: DeviceFlags) -> [String] {
    var keys: [String] = []
    if sent.supportHevc != confirmed.hevc { keys.append(DeviceSettings.supportHevc) }
    if sent.supportHdr != confirmed.hdr { keys.append(DeviceSettings.supportHdr) }
    if sent.support4k != confirmed.uhd { keys.append(DeviceSettings.support4k) }
    return keys
  }
}
