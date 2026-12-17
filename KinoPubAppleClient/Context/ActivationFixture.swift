//
//  ActivationFixture.swift
//  KinoPubAppleClient
//
//  DEBUG only. `-fixtureActivation YES` shows the sign-in screen with fixed codes, offline: the device code comes
//  from here and the token never arrives, so the screen stays put. No keychain, no account, no server.
//  `-fixtureActivationExpiresIn N` makes the code expire after N seconds (default 900).
//

#if DEBUG
import Foundation
import KinoPubBackend

enum FixtureActivation {
  static var isOn: Bool { UserDefaults.standard.bool(forKey: "fixtureActivation") }
  static let codes = ["8K3QXT", "4ZP7MN"]
}

final class FixtureAuthorizationService: AuthorizationService, @unchecked Sendable {
  private var issued = 0

  func fetchDeviceCode() async throws -> VerificationResponse {
    try await Task.sleep(for: .milliseconds(300))
    let code = FixtureActivation.codes[min(issued, FixtureActivation.codes.count - 1)]
    issued += 1
    let expiresIn = UserDefaults.standard.integer(forKey: "fixtureActivationExpiresIn")
    return VerificationResponse(code: "fixture-\(code)", userCode: code, verificationUri: "https://kino.pub/device",
                                expiresIn: expiresIn > 0 ? expiresIn : 900, interval: 2)
  }

  /// Never confirmed: waits until the poll is cancelled.
  func fetchToken(by verification: VerificationResponse) async throws {
    while true { try await Task.sleep(for: .seconds(3600)) }
  }

  func refreshToken() async throws {}
  func logout() {}
}
#endif
