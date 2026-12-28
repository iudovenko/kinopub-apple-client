//
//  HiddenTitles.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend

/// Titles removed from «Продолжить», the same on all the user's devices (iCloud). Made on first use: takes what the
/// other devices did meanwhile, then listens for more.
enum HiddenTitles {
  static let continueWatching: ContinueHiddenStore = {
    let local = UserDefaultsContinueHiddenStore()
#if DEBUG
    // Made-up titles stay out of the user's iCloud.
    if UserDefaults.standard.bool(forKey: "seedFixtures") { return local }
#endif
    let cloud = NSUbiquitousKeyValueStore.default
    let store = SyncedContinueHiddenStore(local: local, cloud: cloud)
    NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                           object: cloud, queue: .main) { _ in
      if store.merge() { NotificationCenter.default.post(name: .continueHiddenChanged, object: nil) }
    }
    cloud.synchronize()
    store.merge()
    return store
  }()
}
