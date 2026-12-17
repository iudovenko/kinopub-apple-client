//
//  NetworkMonitor.swift
//  KinoPubAppleClient
//

import Foundation
import Observation
import Network
import KinoPubLogging
import Combine

extension Notification.Name {
  /// Posted when the connection comes back, so screens that failed to load can retry by themselves.
  static let networkRestored = Notification.Name("KinoPubNetworkRestored")
  /// The connection went away (the player greys out what now needs it).
  static let networkLost = Notification.Name("KinoPubNetworkLost")
}

/// Tracks whether the device is online.
/// Debug builds can be launched with `-simulateOffline YES` to fake "no internet" (every API call fails).
@MainActor
@Observable
final class NetworkMonitor {

  static let shared = NetworkMonitor()

  private(set) var isOnline: Bool = true

  nonisolated static var isOfflineSimulated: Bool {
    #if DEBUG
    return UserDefaults.standard.bool(forKey: "simulateOffline")
    #else
    return false
    #endif
  }

  /// Wi-Fi or Ethernet (not cellular / hotspot); read from any thread, e.g. when picking a stream quality.
  nonisolated(unsafe) static var isOnUnmeteredNetwork = true

  private let monitor = NWPathMonitor()
  private let queue = DispatchQueue(label: "kinopub.network-monitor")

  private init() {
    if Self.isOfflineSimulated {
      isOnline = false
      return
    }
    monitor.pathUpdateHandler = { [weak self] path in
      let online = path.status == .satisfied
      NetworkMonitor.isOnUnmeteredNetwork = online && !path.isExpensive
      let kind = [NWInterface.InterfaceType.wifi, .wiredEthernet, .cellular].first { path.usesInterfaceType($0) }
      Journal.log("net", "\(path.status) \(kind.map { "\($0)" } ?? "-")\(path.isExpensive ? " expensive" : "")\(path.isConstrained ? " constrained" : "")")
      Task { @MainActor in self?.update(online: online) }
    }
    monitor.start(queue: queue)
  }

  private func update(online: Bool) {
    guard online != isOnline else { return }
    isOnline = online
    NotificationCenter.default.post(name: online ? .networkRestored : .networkLost, object: nil)
  }
}
