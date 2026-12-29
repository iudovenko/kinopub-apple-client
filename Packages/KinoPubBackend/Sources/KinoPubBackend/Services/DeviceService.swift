//
//  DeviceService.swift
//  KinoPubBackend
//
//  This device's record in the account and what the server sends to it. Reads go as background work; the two
//  writes are no-ops while `isWriteBlocked` says so (`-readOnlyAccount YES`).
//

import Foundation

public protocol DeviceService: Sendable {
  /// `/v1/device/info`; when it fails, the device of `/v1/device` with this hardware (and title).
  func currentDevice(title: String, hardware: String) async throws -> Device
  func settings(deviceId: Int) async throws -> DeviceSettings
  func saveSettings(deviceId: Int, form: DeviceSettingsForm) async throws
  func notify(title: String, hardware: String, software: String) async throws
}

public enum DeviceServiceError: Error, Equatable {
  /// Neither `info` nor the list knows this device.
  case notFound
}

public final class DeviceServiceImpl: DeviceService, @unchecked Sendable {
  private let apiClient: APIClient
  private let isWriteBlocked: @Sendable () -> Bool

  public init(apiClient: APIClient, isWriteBlocked: @escaping @Sendable () -> Bool = { false }) {
    self.apiClient = apiClient
    self.isWriteBlocked = isWriteBlocked
  }

  public func currentDevice(title: String, hardware: String) async throws -> Device {
    do {
      return try await RequestPriority.runInBackground {
        try await apiClient.performRequest(with: DeviceInfoRequest(), decodingType: DeviceInfoResponse.self).device
      }
    } catch APIClientError.serverBusy {
      throw APIClientError.serverBusy
    } catch {
      let list = try await RequestPriority.runInBackground {
        try await apiClient.performRequest(with: DeviceListRequest(), decodingType: DeviceListResponse.self).devices
      }
      guard let device = Device.pick(from: list, title: title, hardware: hardware) else { throw DeviceServiceError.notFound }
      return device
    }
  }

  public func settings(deviceId: Int) async throws -> DeviceSettings {
    try await RequestPriority.runInBackground {
      try await apiClient.performRequest(with: DeviceSettingsRequest(id: deviceId), decodingType: DeviceSettingsResponse.self).settings
    }
  }

  public func saveSettings(deviceId: Int, form: DeviceSettingsForm) async throws {
    guard !isWriteBlocked() else { return }
    _ = try await apiClient.performRequest(with: SaveDeviceSettingsRequest(id: deviceId, form: form), decodingType: EmptyResponseData.self)
  }

  public func notify(title: String, hardware: String, software: String) async throws {
    guard !isWriteBlocked() else { return }
    let request = DeviceNotifyRequest(title: title, hardware: hardware, software: software)
    _ = try await apiClient.performRequest(with: request, decodingType: EmptyResponseData.self)
  }
}
