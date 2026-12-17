//
//  Redactor.swift
//  KinoPubLogging
//
//  Masks secrets before text reaches a log: tokens and passwords in URLs and form bodies, JSON fields and
//  «Authorization: Bearer» headers.
//

import Foundation

public enum Redactor {
  private static let secretKeys = "access_token|refresh_token|token|client_secret|password|code|device_code|user_code"

  private static let rules: [(NSRegularExpression, String)] = [
    (#""(\#(secretKeys))"\s*:\s*"[^"]*""#, #""$1":"***""#),
    (#"\b(\#(secretKeys))=[^&\s"']+"#, "$1=***"),
    (#"(Bearer) [A-Za-z0-9._\-]+"#, "$1 ***"),
  ].compactMap { pattern, template in
    (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])).map { ($0, template) }
  }

  public static func redact(_ text: String) -> String {
    rules.reduce(text) { result, rule in
      rule.0.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: rule.1)
    }
  }
}
