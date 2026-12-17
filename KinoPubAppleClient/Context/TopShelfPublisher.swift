//
//  TopShelfPublisher.swift
//  KinoPubAppleClient
//
//  Hands «Продолжить» to the Apple TV Top Shelf: the app saves what Home shows into the App Group container and tells
//  the system; the Top Shelf extension reads it. Other platforms keep nothing (no Top Shelf; a widget could later).
//

import Foundation
import KinoPubKit
#if canImport(TVServices)
import TVServices
#endif

@MainActor
enum TopShelfPublisher {
  static let store: TopShelfSnapshotStore = {
#if os(tvOS)
    FileTopShelfSnapshotStore()
#else
    NoopTopShelfSnapshotStore()
#endif
  }()

  private static var last: [TopShelfSnapshot.Item]?

  static func publish(_ items: [ContinueItem]) {
    let shelf = items.prefix(TopShelfSnapshot.maxItems).map(\.topShelfItem)
    guard shelf != last else { return }
    last = shelf
    store.save(TopShelfSnapshot(continueItems: Array(shelf)))
    changed()
  }

  /// Signing out: the previous account's titles leave the TV home screen.
  static func clear() {
    last = nil
    store.clear()
    changed()
  }

  private static func changed() {
#if canImport(TVServices)
    TVTopShelfContentProvider.topShelfContentDidChange()
#endif
  }
}

extension ContinueItem {
  var topShelfItem: TopShelfSnapshot.Item {
    let posters = entry.item.posters
    let image = [posters?.wide, posters?.big].compactMap { $0 }.first { !$0.isEmpty }
    return TopShelfSnapshot.Item(id: id, title: displayTitle, subtitle: episodeLabel,
                                 imageURL: image.flatMap(URL.init(string:)), progress: progress,
                                 season: episode?.season, episode: episode?.episode)
  }
}
