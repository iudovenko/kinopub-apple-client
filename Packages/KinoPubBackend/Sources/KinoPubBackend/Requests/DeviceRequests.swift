//
//  DeviceRequests.swift
//  KinoPubBackend
//
//  This device's record and settings (`/v1/device…`, `/v1/references…`). All advisory (`Endpoint.isAdvisory`): nothing
//  waits for them, they are sent once and never count towards the server's health.
//

import Foundation

/// The device of the token: `{device: {id, title, hardware, software, settings}}`. Answers 500 at times.
public struct DeviceInfoRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/device/info" }
  public var method: String { "GET" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { nil }
  public var isAdvisory: Bool { true }
}

/// Every device of the account, when `info` fails.
public struct DeviceListRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/device" }
  public var method: String { "GET" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { nil }
  public var isAdvisory: Bool { true }
}

public struct DeviceSettingsRequest: Endpoint {
  public let id: Int
  public init(id: Int) { self.id = id }
  public var path: String { "/v1/device/\(id)/settings" }
  public var method: String { "GET" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { nil }
  public var isAdvisory: Bool { true }
}

/// Everything the settings POST sends: the server takes the whole set, so the fields we do not change go back as
/// they are (the stream kind and the server are never made up).
public struct DeviceSettingsForm: Equatable, Sendable {
  public var supportSsl: Bool
  public var supportHevc: Bool
  public var supportHdr: Bool
  public var support4k: Bool
  public var mixedPlaylist: Bool
  public var streamingType: Int
  public var serverLocation: Int

  public init(supportSsl: Bool, supportHevc: Bool, supportHdr: Bool, support4k: Bool, mixedPlaylist: Bool,
              streamingType: Int, serverLocation: Int) {
    self.supportSsl = supportSsl
    self.supportHevc = supportHevc
    self.supportHdr = supportHdr
    self.support4k = support4k
    self.mixedPlaylist = mixedPlaylist
    self.streamingType = streamingType
    self.serverLocation = serverLocation
  }

  public var flags: DeviceFlags { DeviceFlags(hevc: supportHevc, hdr: supportHdr, uhd: support4k) }

  var parameters: [String: Any] {
    [DeviceSettings.supportSsl: supportSsl ? 1 : 0,
     DeviceSettings.supportHevc: supportHevc ? 1 : 0,
     DeviceSettings.supportHdr: supportHdr ? 1 : 0,
     DeviceSettings.support4k: support4k ? 1 : 0,
     DeviceSettings.mixedPlaylist: mixedPlaylist ? 1 : 0,
     DeviceSettings.streamingType: streamingType,
     DeviceSettings.serverLocation: serverLocation]
  }
}

/// Changes what the server sends to this device. Form body, as the `/v1/` writes read it.
public struct SaveDeviceSettingsRequest: Endpoint {
  public let id: Int
  public let form: DeviceSettingsForm
  public init(id: Int, form: DeviceSettingsForm) {
    self.id = id
    self.form = form
  }
  public var path: String { "/v1/device/\(id)/settings" }
  public var method: String { "POST" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { form.parameters }
  public var sendsFormBody: Bool { true }
  public var isAdvisory: Bool { true }
}

/// Tells the account what this device is: «KinoPub · Apple TV», «AppleTV14,1», «tvOS 26.2 · KinoPub 1.3 (12)». It
/// renames the device in the account, so it is sent only after a sign-in or when the app or the system changed.
public struct DeviceNotifyRequest: Endpoint {
  public let title: String
  public let hardware: String
  public let software: String
  public init(title: String, hardware: String, software: String) {
    self.title = title
    self.hardware = hardware
    self.software = software
  }
  public var path: String { "/v1/device/notify" }
  public var method: String { "POST" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { ["title": title, "hardware": hardware, "software": software] }
  public var sendsFormBody: Bool { true }
  public var isAdvisory: Bool { true }
}

public struct StreamingTypesRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/references/streaming-type" }
  public var method: String { "GET" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { nil }
  public var isAdvisory: Bool { true }
}

public struct ServerLocationsRequest: Endpoint {
  public init() {}
  public var path: String { "/v1/references/server-location" }
  public var method: String { "GET" }
  public var headers: [String: String]? { nil }
  public var parameters: [String: Any]? { nil }
  public var isAdvisory: Bool { true }
}
