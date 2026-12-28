//
//  NotifyDeviceRequest.swift
//  KinoPubBackend
//

import Foundation

/// `POST /v1/device/notify`: what the account's list of devices on the site shows for this one («unknown» without it).
public struct NotifyDeviceRequest: Endpoint {
  private let title: String
  private let hardware: String
  private let software: String

  public init(title: String, hardware: String, software: String) {
    self.title = title
    self.hardware = hardware
    self.software = software
  }

  public var path: String { "/v1/device/notify" }
  public var method: String { "POST" }
  public var parameters: [String: Any]? { ["title": title, "hardware": hardware, "software": software] }
  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
  public var sendsFormBody: Bool { true }
}
