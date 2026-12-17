//
//  ActivationLink.swift
//  KinoPubUI
//
//  The device-activation link: what the QR code opens and how the address reads on screen.
//

import Foundation

public enum ActivationLink {
  /// Whether kino.pub fills the code in from `?code=` (docs/specs/tvos.md, open question 3). Off until checked.
  public static let siteAcceptsCodeQuery = false

  /// The link of the QR code: the server's complete link if it gave one, else the plain one (with `https://`
  /// added when missing), with `?code=` only when the site takes it.
  public static func qrURL(verificationUri: String, userCode: String, complete: String?,
                           prefillsCode: Bool = siteAcceptsCodeQuery) -> URL? {
    if let complete, let url = URL(string: complete), url.scheme != nil { return url }
    let base = verificationUri.contains("://") ? verificationUri : "https://" + verificationUri
    guard var components = URLComponents(string: base), components.host != nil else { return nil }
    if prefillsCode {
      components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "code", value: userCode)]
    }
    return components.url
  }

  /// `https://kino.pub/device/` → `kino.pub/device`.
  public static func displayText(_ verificationUri: String) -> String {
    var text = verificationUri
    if let range = text.range(of: "://") { text = String(text[range.upperBound...]) }
    while text.hasSuffix("/") { text.removeLast() }
    return text
  }
}

/// Time left on an activation code.
public enum ActivationCountdown {
  public static func remaining(until deadline: Date, now: Date = Date()) -> TimeInterval {
    max(0, deadline.timeIntervalSince(now))
  }

  public static func isExpired(_ deadline: Date, now: Date = Date()) -> Bool {
    remaining(until: deadline, now: now) <= 0
  }

  /// `m:ss`, rounded up: 299.2 → «5:00», 59 → «0:59».
  public static func text(_ remaining: TimeInterval) -> String {
    let total = max(0, Int(remaining.rounded(.up)))
    return String(format: "%d:%02d", total / 60, total % 60)
  }
}
