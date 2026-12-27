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
  /// The parameters go in the body as an HTML form (`a=1&b=2`) instead of JSON.
  var sendsForm: Bool { get }
}

public extension Endpoint {
  var sendsForm: Bool { false }
}

extension Endpoint {
  var forceSendAsGetParams: Bool {
    return false
  }
}
