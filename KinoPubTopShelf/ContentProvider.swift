//
//  ContentProvider.swift
//  KinoPubTopShelf
//
//  The Apple TV Top Shelf as the app last saved it (App Group snapshot, KinoPubKit): «Продолжить» as 16:9 frames with
//  progress, then «Новые серии» and the first bookmark folder as posters (`TopShelfLayout`). No network and no account
//  here; the system loads the images. Select opens the title, Play starts it (where it stopped, or the next episode).
//

import Foundation
import KinoPubKit
import TVServices

final class ContentProvider: TVTopShelfContentProvider {
  override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
    Self.content(from: FileTopShelfSnapshotStore().load())
  }

  /// nil (nothing saved, or the App Group is missing): the system shows the app's static Top Shelf image.
  static func content(from snapshot: TopShelfSnapshot?) -> (any TVTopShelfContent)? {
    guard let snapshot else { return nil }
    let rows = TopShelfLayout.rows(for: snapshot, language: Locale.preferredLanguages.first)
    guard !rows.isEmpty else { return nil }
    let sections = rows.map { row -> TVTopShelfItemCollection<TVTopShelfSectionedItem> in
      let section = TVTopShelfItemCollection(items: row.entries.map { item(for: $0, shape: row.shape) })
      section.title = row.title
      return section
    }
    return TVTopShelfSectionedContent(sections: sections)
  }

  private static func item(for entry: TopShelfRow.Entry, shape: TopShelfRow.Shape) -> TVTopShelfSectionedItem {
    let item = TVTopShelfSectionedItem(identifier: String(entry.id))
    item.title = entry.label
    item.imageShape = shape == .wide ? .hdtv : .poster
    if let url = entry.imageURL { item.setImageURL(url, for: [.screenScale1x, .screenScale2x]) }
    if let progress = entry.progress { item.playbackProgress = progress }
    item.displayAction = TVTopShelfAction(url: entry.displayURL)
    item.playAction = TVTopShelfAction(url: entry.playURL)
    return item
  }
}
