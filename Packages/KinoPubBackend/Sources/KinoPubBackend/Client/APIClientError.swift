//
//  APIClientError.swift
//
//
//  Created by Kirill Kunst on 21.07.2023.
//

import Foundation

public enum APIClientError: Error {
  case urlError
  case invalidUrlParams
  case networkError(Error)
  case decodingError(Error)
  /// A background request was not sent because the server is struggling; user-initiated ones still go out.
  case serverBusy
}

public extension APIClientError {
  /// The HTTP status of a call the server turned down: from the JSON error body, or from «Error status N.» when the
  /// body was not one (`{"error":"invalid_grant"}`, an HTML page).
  var httpStatus: Int? {
    switch self {
    case .networkError(let underlying as BackendError):
      return underlying.status
    case .decodingError(DecodingError.dataCorrupted(let context)):
      let text = context.debugDescription
      guard text.hasPrefix("Error status ") else { return nil }
      return Int(text.dropFirst("Error status ".count).prefix { $0.isNumber })
    default:
      return nil
    }
  }
}
