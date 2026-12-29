//
//  Endpoint.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

public protocol Endpoint {
  var path: String { get }
  var method: String { get }
  var headers: [String: String]? { get }
  var parameters: [String: Any]? { get }
  var forceSendAsGetParams: Bool { get }
  /// POST parameters as an `application/x-www-form-urlencoded` body (what the `/v1/` write endpoints read).
  var sendsFormBody: Bool { get }
  /// Nothing depends on the answer (device settings): sent once, never retried, and it neither counts towards
  /// `ServerHealth` nor towards the 401 streak, so a sick device endpoint cannot hold back the rest of the app.
  var isAdvisory: Bool { get }
}

extension Endpoint {
  public var forceSendAsGetParams: Bool {
    return false
  }

  public var sendsFormBody: Bool { false }

  public var isAdvisory: Bool { false }
}
