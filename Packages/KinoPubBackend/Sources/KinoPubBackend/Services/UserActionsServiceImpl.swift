//
//  UserActionsServiceImpl.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.11.2023.
//

import Foundation
import KinoPubBackend

public final class UserActionsServiceImpl: UserActionsService {
  
  private var apiClient: APIClient
  
  /// Debug hook: when it returns `true`, calls that change the user's account are skipped.
  private let isWriteBlocked: @Sendable () -> Bool

  public init(apiClient: APIClient, isWriteBlocked: @escaping @Sendable () -> Bool = { false }) {
    self.apiClient = apiClient
    self.isWriteBlocked = isWriteBlocked
  }
  
  public func markWatch(id: Int, time: Int, video: Int?, season: Int?) async throws {
    guard !isWriteBlocked() else { return }
    let request = MarkTimeRequest(id: id, time: time, video: video, season: season)
    _ = try await apiClient.performRequest(with: request, decodingType: EmptyResponseData.self)
  }
  
  public func fetchWatchMark(id: Int, video: Int?, season: Int?) async throws -> WatchData {
    let request = GetWatchingDataRequest(id: id, video: video, season: season)
    return try await apiClient.performRequest(with: request, decodingType: WatchData.self)
  }
  
  @discardableResult
  public func toggleWatchlist(id: Int) async throws -> Bool? {
    guard !isWriteBlocked() else { return nil }
    return try await apiClient.performRequest(with: ToggleWatchlistRequest(id: id), decodingType: ToggleWatchlistResponse.self).watching
  }

  public func fetchWatchingSerials() async throws -> [WatchingSerial] {
    try await apiClient.performRequest(with: WatchingSerialsRequest(), decodingType: WatchingSerialsResponse.self).items
  }

  public func fetchWatchingMovies() async throws -> [WatchingMovie] {
    try await apiClient.performRequest(with: WatchingMoviesRequest(), decodingType: WatchingMoviesResponse.self).items
  }

  public func notifyDevice(title: String, hardware: String, software: String) async throws {
    guard !isWriteBlocked() else { return }
    let request = NotifyDeviceRequest(title: title, hardware: hardware, software: software)
    _ = try await apiClient.performRequest(with: request, decodingType: EmptyResponseData.self)
  }

  public func toggleWatching(id: Int, video: Int?, season: Int?) async throws {
    guard !isWriteBlocked() else { return }
    let request = ToggleWatchingRequest(id: id, video: video, season: season)
    _ = try await apiClient.performRequest(with: request, decodingType: EmptyResponseData.self)
  }
  
}
