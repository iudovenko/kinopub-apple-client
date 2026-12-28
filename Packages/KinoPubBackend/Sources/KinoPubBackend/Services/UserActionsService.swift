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
  /// Movies the user has started and not finished (`/v1/watching/movies`).
  func fetchWatchingMovies() async throws -> [WatchingMovie]
  /// Toggles "Буду смотреть". Returns the new state, or nil when the server did not say or writes are blocked.
  @discardableResult func toggleWatchlist(id: Int) async throws -> Bool?
  /// Names this device in the account's list of devices.
  func notifyDevice(title: String, hardware: String, software: String) async throws
}

public extension UserActionsService {
  func fetchWatchingSerials() async throws -> [WatchingSerial] { [] }
  func fetchWatchingMovies() async throws -> [WatchingMovie] { [] }
  @discardableResult func toggleWatchlist(id: Int) async throws -> Bool? { nil }
  func notifyDevice(title: String, hardware: String, software: String) async throws {}
}

