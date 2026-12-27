//
//  TopShelfPublisher.swift
//  KinoPubAppleClient
//
//  Hands «Продолжить» to the Apple TV Top Shelf: the app saves what Home shows into the App Group container and tells
//  the system; the Top Shelf extension reads it. Other platforms keep nothing (no Top Shelf; a widget could later).
//

import Foundation
import KinoPubBackend
import KinoPubKit
import KinoPubUI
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

  /// How many titles get their page loaded in advance: the Top Shelf tells about every one it shows.
  static let detailsLimit: Int = {
#if os(tvOS)
    8
#else
    4
#endif
  }()

  static func publish(_ items: [ContinueItem]) {
    // What was known about a title stays until its page is loaded again.
    let known = Dictionary((last ?? store.load()?.continueItems ?? []).map { ($0.id, $0.details) }) { first, _ in first }
    let shelf = items.prefix(TopShelfSnapshot.maxItems).map { item in
      var entry = item.topShelfItem
      entry.details = ContinueDetailsCache.shared.item(for: item.id).map(TopShelfSnapshot.Details.init) ?? known[item.id] ?? nil
      return entry
    }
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

  private static var last: [TopShelfSnapshot.Item]?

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
    return TopShelfSnapshot.Item(id: id, title: displayTitle, subtitle: caption(),
                                 imageURL: image.flatMap(URL.init(string:)), progress: progress,
                                 season: episode?.season, episode: episode?.episode)
  }
}

private extension TopShelfSnapshot.Details {
  init(_ item: MediaItem) {
    let seconds = item.duration.average > 0 ? item.duration.average : item.duration.total
    self.init(summary: item.plot.isEmpty ? nil : item.plot,
              genre: item.genres.first.flatMap(\.title),
              year: item.year > 0 ? item.year : nil,
              duration: seconds > 0 ? seconds : nil,
              is4K: item.quality >= 2160,
              ratings: TitleRatings(item).scores.map { "\($0.source.shortName) \(TitleRatings.format($0.value))" })
  }
}
