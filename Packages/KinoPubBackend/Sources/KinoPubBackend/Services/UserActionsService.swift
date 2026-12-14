//
//  UserActionsService.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.11.2023.
//

import Foundation
import KinoPubBackend

public protocol UserActionsService {
  func markWatch(id: Int, time: Int, video: Int?, season: Int?) async throws
  func toggleWatching(id: Int, video: Int?, season: Int?) async throws
  func fetchWatchMark(id: Int, video: Int?, season: Int?) async throws -> WatchData
  /// Shows the user has started, with the number of unwatched episodes (`/v1/watching/serials`).
  func fetchWatchingSerials() async throws -> [WatchingSerial]
  /// Toggles "Буду смотреть". Returns the new state, or nil when the server did not say or writes are blocked.
  @discardableResult func toggleWatchlist(id: Int) async throws -> Bool?
}

public extension UserActionsService {
  func fetchWatchingSerials() async throws -> [WatchingSerial] { [] }
  @discardableResult func toggleWatchlist(id: Int) async throws -> Bool? { nil }
}

