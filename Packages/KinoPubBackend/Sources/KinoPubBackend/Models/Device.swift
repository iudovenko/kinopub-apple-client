//
//  Device.swift
//  KinoPubBackend
//
//  This device as the account knows it (`/v1/device/info`, `/v1/device`) and what the server sends to it
//  (`/v1/device/{id}/settings`: 4K, HEVC, HDR, the stream kind and the server). The payloads differ between sources
//  (a flag comes as `true`, `1` or `"1"`, a list as options with `selected`), so decoding is lenient: a setting that
//  does not decode is left out, never the whole answer.
//

import Foundation

/// One device of the account.
public struct Device: Decodable, Equatable, Sendable {
  public let id: Int
  public let title: String
  public let hardware: String
  public let software: String
  /// Unix time of the device's last call, when the server says.
  public let lastSeen: Int?
  public let settings: DeviceSettings?

  public init(id: Int, title: String, hardware: String, software: String, lastSeen: Int? = nil, settings: DeviceSettings? = nil) {
    self.id = id
    self.title = title
    self.hardware = hardware
    self.software = software
    self.lastSeen = lastSeen
    self.settings = settings
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: AnyKey.self)
    guard let id = Lossy.int(c, AnyKey("id")) else {
      throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "device without an id"))
    }
    self.id = id
    title = Lossy.string(c, AnyKey("title")) ?? ""
    hardware = Lossy.string(c, AnyKey("hardware")) ?? ""
    software = Lossy.string(c, AnyKey("software")) ?? ""
    lastSeen = Lossy.int(c, AnyKey("last_seen")) ?? Lossy.int(c, AnyKey("updated"))
    settings = try? c.decodeIfPresent(DeviceSettings.self, forKey: AnyKey("settings"))
  }

  /// When `/v1/device/info` fails: the device of `devices` with this hardware, the one with this title first, then the
  /// most recently seen.
  public static func pick(from devices: [Device], title: String, hardware: String) -> Device? {
    let same = devices.filter { $0.hardware == hardware }
    let named = same.filter { $0.title == title }
    return (named.isEmpty ? same : named).max { ($0.lastSeen ?? 0) < ($1.lastSeen ?? 0) }
  }
}

/// An option of a list setting (the stream kind, the server).
public struct DeviceSettingOption: Decodable, Equatable, Sendable {
  public let id: Int
  public let label: String
  public let isSelected: Bool

  public init(id: Int, label: String, isSelected: Bool) {
    self.id = id
    self.label = label
    self.isSelected = isSelected
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: AnyKey.self)
    guard let id = Lossy.int(c, AnyKey("id")) else {
      throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "option without an id"))
    }
    self.id = id
    label = Lossy.string(c, AnyKey("label")) ?? Lossy.string(c, AnyKey("name")) ?? ""
    isSelected = DeviceSettingValue.flag(in: c, AnyKey("selected")) ?? false
  }
}

public enum DeviceSettingValue: Equatable, Sendable {
  case flag(Bool)
  case list([DeviceSettingOption])

  /// `true`, `1`, `"1"`, `"true"`; nil for anything else.
  static func flag<K: CodingKey>(in c: KeyedDecodingContainer<K>, _ key: K) -> Bool? {
    if let value = try? c.decodeIfPresent(Bool.self, forKey: key) { return value }
    if let value = try? c.decodeIfPresent(Int.self, forKey: key) { return value != 0 }
    if let text = try? c.decodeIfPresent(String.self, forKey: key) {
      switch text.trimmingCharacters(in: .whitespaces).lowercased() {
      case "1", "true", "yes", "on": return true
      case "0", "false", "no", "off", "": return false
      default: return nil
      }
    }
    return nil
  }
}

/// `{key: {label, value, type}}`.
public struct DeviceSettings: Decodable, Equatable, Sendable {
  public struct Entry: Equatable, Sendable {
    public let label: String?
    public let value: DeviceSettingValue
  }

  public static let supportSsl = "supportSsl"
  public static let supportHevc = "supportHevc"
  public static let supportHdr = "supportHdr"
  public static let support4k = "support4k"
  public static let mixedPlaylist = "mixedPlaylist"
  public static let streamingType = "streamingType"
  public static let serverLocation = "serverLocation"

  public let entries: [String: Entry]

  public init(entries: [String: Entry]) {
    self.entries = entries
  }

  public init(flags: [String: Bool], lists: [String: [DeviceSettingOption]] = [:]) {
    var entries = flags.mapValues { Entry(label: nil, value: .flag($0)) }
    for (key, options) in lists { entries[key] = Entry(label: nil, value: .list(options)) }
    self.entries = entries
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: AnyKey.self)
    var entries: [String: Entry] = [:]
    for key in c.allKeys {
      guard let entry = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: key) else {
        // A bare value: `{"supportHevc": 1}`.
        if let flag = DeviceSettingValue.flag(in: c, key) { entries[key.stringValue] = Entry(label: nil, value: .flag(flag)) }
        continue
      }
      let label = Lossy.string(entry, AnyKey("label"))
      if var list = try? entry.nestedUnkeyedContainer(forKey: AnyKey("value")) {
        entries[key.stringValue] = Entry(label: label, value: .list(Lossy.elements(DeviceSettingOption.self, from: &list)))
      } else if let flag = DeviceSettingValue.flag(in: entry, AnyKey("value")) {
        entries[key.stringValue] = Entry(label: label, value: .flag(flag))
      }
    }
    self.entries = entries
  }

  public func flag(_ key: String) -> Bool? {
    if case .flag(let value) = entries[key]?.value { return value }
    return nil
  }

  /// The option picked in a list setting; nil when none is (or it is no list).
  public func selected(_ key: String) -> DeviceSettingOption? {
    if case .list(let options) = entries[key]?.value { return options.first(where: \.isSelected) }
    return nil
  }

  /// 4K, HEVC and HDR as the server has them; nil when one of them is missing.
  public var flags: DeviceFlags? {
    guard let hevc = flag(Self.supportHevc), let hdr = flag(Self.supportHdr), let uhd = flag(Self.support4k) else { return nil }
    return DeviceFlags(hevc: hevc, hdr: hdr, uhd: uhd)
  }
}

/// The three switches the app cares about.
public struct DeviceFlags: Codable, Equatable, Sendable {
  public var hevc: Bool
  public var hdr: Bool
  public var uhd: Bool

  public init(hevc: Bool, hdr: Bool, uhd: Bool) {
    self.hevc = hevc
    self.hdr = hdr
    self.uhd = uhd
  }
}

/// `/v1/references/streaming-type`.
public struct StreamingType: Decodable, Equatable, Sendable {
  public let id: Int
  public let code: String
  public let name: String
}

/// `/v1/references/server-location`.
public struct ServerLocation: Decodable, Equatable, Sendable {
  public let id: Int
  public let location: String
  public let name: String
}

// MARK: - Answers

public struct DeviceInfoResponse: Decodable, Sendable {
  public let device: Device
}

public struct DeviceListResponse: Decodable, Sendable {
  public let devices: [Device]

  public init(from decoder: Decoder) throws {
    try Lossy.rejectErrorStatus(in: decoder)
    let c = try decoder.container(keyedBy: AnyKey.self)
    devices = Lossy.array(Device.self, in: c, forKey: AnyKey("devices"))
  }
}

public struct DeviceSettingsResponse: Decodable, Sendable {
  public let settings: DeviceSettings
}

public struct ReferenceItemsResponse<Item: Decodable & Sendable>: Decodable, Sendable {
  public let items: [Item]

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: AnyKey.self)
    items = Lossy.array(Item.self, in: c, forKey: AnyKey("items"))
  }
}
