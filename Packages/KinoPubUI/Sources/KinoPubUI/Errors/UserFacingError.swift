//
//  UserFacingError.swift
//  KinoPubUI
//
//  Turns any error (URLSession, API client, backend payloads, decoding) into a short, human message category.
//  Pure Foundation logic, unit tested in KinoPubUITests. Texts are resolved from the app's string catalog.
//

import Foundation
import KinoPubBackend

public struct UserFacingError: Equatable, Sendable {

  public enum Kind: Equatable, Sendable {
    /// No internet connection (or it dropped during the request).
    case offline
    /// The request took too long.
    case timeout
    /// The server failed (5xx, broken response, host unreachable).
    case server
    /// The session expired or the token was rejected.
    case unauthorized
    /// The title / resource does not exist anymore.
    case notFound
    /// The server answered with something the app can not read.
    case decoding
    /// The title has no playable / downloadable stream.
    case noStream
    /// Anything else.
    case unknown
  }

  public let kind: Kind
  /// A human message written by the backend itself (e.g. during sign-in); shown instead of the generic text.
  public let serverMessage: String?

  public init(kind: Kind, serverMessage: String? = nil) {
    self.kind = kind
    let trimmed = serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.serverMessage = (trimmed?.isEmpty ?? true) ? nil : trimmed
  }

  /// Maps an error to its user facing category; `nil` for cancellations, which must never be shown.
  public init?(_ error: Error) {
    guard let mapped = Self.map(error, depth: 0) else { return nil }
    self = mapped
  }

  // MARK: - Presentation

  /// String catalog key of the message.
  public var messageKey: String {
    switch kind {
    case .offline: return "Error_Toast_Offline"
    case .timeout: return "Error_Toast_Timeout"
    case .server: return "Error_Toast_Server"
    case .unauthorized: return "Error_Toast_Unauthorized"
    case .notFound: return "Error_Toast_NotFound"
    case .decoding: return "Error_Toast_Decoding"
    case .noStream: return "Error_Toast_NoStream"
    case .unknown: return "Error_Generic"
    }
  }

  /// Localized text shown to the user.
  public var message: String {
    serverMessage ?? String(localized: String.LocalizationValue(messageKey))
  }

  public var systemImage: String {
    switch kind {
    case .offline: return "wifi.slash"
    case .timeout: return "clock.badge.exclamationmark"
    case .server: return "exclamationmark.icloud"
    case .unauthorized: return "person.crop.circle.badge.exclamationmark"
    case .notFound: return "questionmark.square.dashed"
    case .decoding: return "exclamationmark.icloud"
    case .noStream: return "play.slash"
    case .unknown: return "exclamationmark.triangle"
    }
  }

  /// While the app still holds a working session, a «401» is the flaky server (it answers valid tokens with stray
  /// 401s), not an expired session: say «server is unavailable» with Retry instead of a misleading «sign in again».
  public func adjusted(sessionIsAlive: Bool) -> UserFacingError {
    guard kind == .unauthorized, sessionIsAlive, serverMessage == nil else { return self }
    return UserFacingError(kind: .server)
  }

  /// Trying again may help (transport and server side failures).
  public var isRetryable: Bool {
    switch kind {
    case .offline, .timeout, .server, .decoding, .unknown: return true
    case .unauthorized, .notFound, .noStream: return false
    }
  }

  // MARK: - Mapping

  private static func map(_ error: Error, depth: Int) -> UserFacingError? {
    if error is CancellationError { return nil }

    if let apiError = error as? APIClientError {
      switch apiError {
      case .networkError(let inner):
        return map(inner, depth: depth + 1)
      case .decodingError(let inner):
        // Lenient decoders reject `{"status":404,...}` payloads with an "Error status N." description.
        if let status = embeddedStatus(in: inner) { return map(status: status, message: nil) }
        // Not JSON at all: an HTML error page of a failing server / proxy (502, 504...); APIClient drops the status.
        if isNotJSON(inner) { return UserFacingError(kind: .server) }
        return UserFacingError(kind: .decoding)
      case .urlError:
        // Thrown when an item has no stream URL to play / download.
        return UserFacingError(kind: .noStream)
      case .invalidUrlParams:
        return UserFacingError(kind: .unknown)
      case .serverBusy:
        // Only background work is refused while the server struggles: nothing the user asked for, so no message.
        return nil
      }
    }

    if let backendError = error as? BackendError {
      if backendError.errorCode == .unauthorized || backendError.status == 401 {
        return UserFacingError(kind: .unauthorized, serverMessage: backendError.errorDescription)
      }
      return map(status: backendError.status, message: backendError.errorDescription)
    }

    if let urlError = error as? URLError {
      return map(urlCode: urlError.code)
    }

    if let decodingError = error as? DecodingError {
      if let status = embeddedStatus(in: decodingError) { return map(status: status, message: nil) }
      if isNotJSON(decodingError) { return UserFacingError(kind: .server) }
      return UserFacingError(kind: .decoding)
    }

    let nsError = error as NSError
    if nsError.domain == NSURLErrorDomain {
      return map(urlCode: URLError.Code(rawValue: nsError.code))
    }
    // AVFoundation and friends wrap the transport error.
    if depth < 4, let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
      return map(underlying, depth: depth + 1)
    }
    return UserFacingError(kind: .unknown)
  }

  private static func map(urlCode: URLError.Code) -> UserFacingError? {
    switch urlCode {
    case .cancelled:
      return nil
    case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
         .callIsActive:
      return UserFacingError(kind: .offline)
    case .timedOut:
      return UserFacingError(kind: .timeout)
    case .userAuthenticationRequired, .userCancelledAuthentication:
      return UserFacingError(kind: .unauthorized)
    case .fileDoesNotExist, .resourceUnavailable:
      return UserFacingError(kind: .notFound)
    case .cannotDecodeContentData, .cannotDecodeRawData, .cannotParseResponse, .zeroByteResource:
      return UserFacingError(kind: .decoding)
    case .badServerResponse, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
         .secureConnectionFailed, .redirectToNonExistentLocation,
         .httpTooManyRedirects:
      return UserFacingError(kind: .server)
    default:
      return UserFacingError(kind: .unknown)
    }
  }

  /// Maps an HTTP-like status. A backend message is kept for client errors, 5xx always get the generic text.
  public static func map(status: Int, message: String?) -> UserFacingError {
    switch status {
    case 401, 403: return UserFacingError(kind: .unauthorized, serverMessage: message)
    case 404, 410: return UserFacingError(kind: .notFound)
    case 408: return UserFacingError(kind: .timeout)
    case 500...599: return UserFacingError(kind: .server)
    default: return UserFacingError(kind: message == nil ? .unknown : .server, serverMessage: message)
    }
  }

  /// `JSONDecoder` reports a body that is not JSON as `dataCorrupted` at the root with a Cocoa 3840 underlying error.
  static func isNotJSON(_ error: Error) -> Bool {
    guard let decodingError = error as? DecodingError,
          case .dataCorrupted(let context) = decodingError,
          context.codingPath.isEmpty,
          let underlying = context.underlyingError as NSError? else { return false }
    return underlying.domain == NSCocoaErrorDomain && underlying.code == NSPropertyListReadCorruptError
  }

  private static func embeddedStatus(in error: Error) -> Int? {
    guard let decodingError = error as? DecodingError,
          case .dataCorrupted(let context) = decodingError else { return nil }
    let prefix = "Error status "
    guard context.debugDescription.hasPrefix(prefix) else { return nil }
    let digits = context.debugDescription.dropFirst(prefix.count).prefix { $0.isNumber }
    return Int(digits)
  }
}
