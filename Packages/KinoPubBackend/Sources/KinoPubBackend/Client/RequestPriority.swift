//
//  RequestPriority.swift
//  KinoPubBackend
//

import Foundation

/// Who a request is for. A tap, a screen opening and pull-to-refresh are `userInitiated`; warming caches and
/// prefetching are `background`: they wait their turn, stop early and stay quiet while the server is struggling,
/// so they never get in the way of what the user just asked for.
public enum RequestPriority: Sendable {
  case userInitiated
  case background

  /// Read by `APIClient` when the request is sent. Child tasks inherit it.
  @TaskLocal public static var current: RequestPriority = .userInitiated

  public static func runInBackground<T>(_ operation: () async throws -> T) async rethrows -> T {
    try await $current.withValue(.background, operation: operation)
  }
}
