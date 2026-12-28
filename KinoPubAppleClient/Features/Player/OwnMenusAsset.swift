//
//  OwnMenusAsset.swift
//  KinoPubAppleClient
//
//  A stream whose tracks only our own menus list. The system players (Apple TV, iPhone, iPad, Mac) add audio and
//  subtitle buttons of their own to any asset with several tracks, have no switch for them and name the tracks by
//  language alone; asked by them, this asset has none. The tracks themselves play and switch as usual.
//

import AVFoundation

final class OwnMenusAsset: AVURLAsset, @unchecked Sendable {
  override func mediaSelectionGroup(forMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) -> AVMediaSelectionGroup? {
    nil
  }

  override func loadMediaSelectionGroup(for mediaCharacteristic: AVMediaCharacteristic,
                                        completionHandler: @escaping @Sendable (AVMediaSelectionGroup?, (any Error)?) -> Void) {
    completionHandler(nil, nil)
  }

  /// The tracks the stream really has. The system's loader ends in `mediaSelectionGroup(…)` above, so it only does the
  /// loading here and the group is then read past the override.
  func tracks(for characteristic: AVMediaCharacteristic) async -> AVMediaSelectionGroup? {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      super.loadMediaSelectionGroup(for: characteristic) { _, _ in continuation.resume() }
    }
    return super.mediaSelectionGroup(forMediaCharacteristic: characteristic)
  }
}

extension AVAsset {
  /// The selection group for our own menus and the remembered choice.
  func selectionTracks(for characteristic: AVMediaCharacteristic) async -> AVMediaSelectionGroup? {
    if let own = self as? OwnMenusAsset { return await own.tracks(for: characteristic) }
    return try? await loadMediaSelectionGroup(for: characteristic)
  }
}
