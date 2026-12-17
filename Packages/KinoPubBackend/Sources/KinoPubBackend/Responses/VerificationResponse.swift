//
//  VerificationResponse.swift
//
//
//  Created by Kirill Kunst on 17.07.2023.
//

import Foundation

public struct VerificationResponse: Codable {
  public let code: String
  public let userCode: String
  public let verificationUri: String
  public let expiresIn: Int
  public let interval: Int
  /// The link with the code already in it, when the server gives one (RFC 8628).
  public let verificationUriComplete: String?

  public init(code: String, userCode: String, verificationUri: String, expiresIn: Int, interval: Int,
              verificationUriComplete: String? = nil) {
    self.code = code
    self.userCode = userCode
    self.verificationUri = verificationUri
    self.expiresIn = expiresIn
    self.interval = interval
    self.verificationUriComplete = verificationUriComplete
  }

  enum CodingKeys: String, CodingKey {
    case code
    case userCode = "user_code"
    case verificationUri = "verification_uri"
    case expiresIn = "expires_in"
    case interval
    case verificationUriComplete = "verification_uri_complete"
  }
}
