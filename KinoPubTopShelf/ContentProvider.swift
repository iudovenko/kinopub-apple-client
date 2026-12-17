//
//  ContentProvider.swift
//  KinoPubTopShelf
//
//  The Apple TV Top Shelf: «Продолжить» as the app last saved it (App Group snapshot, KinoPubKit). No network and no
//  account here; the system loads the frames. Select opens the title, Play starts it where it stopped.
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
    guard let snapshot, !snapshot.continueItems.isEmpty else { return nil }
    let items = snapshot.continueItems.map { entry -> TVTopShelfSectionedItem in
      let item = TVTopShelfSectionedItem(identifier: String(entry.id))
      item.title = [entry.title, entry.subtitle].compactMap { $0 }.joined(separator: " · ")
      item.imageShape = .hdtv
      if let url = entry.imageURL { item.setImageURL(url, for: [.screenScale1x, .screenScale2x]) }
      if let progress = entry.progress { item.playbackProgress = progress }
      item.displayAction = TVTopShelfAction(url: entry.displayURL)
      item.playAction = TVTopShelfAction(url: entry.playURL)
      return item
    }
    let section = TVTopShelfItemCollection(items: items)
    section.title = continueTitle
    return TVTopShelfSectionedContent(sections: [section])
  }

  /// The section title in the app's languages (the extension carries no string catalog).
  private static var continueTitle: String {
    switch Locale.preferredLanguages.first.map({ String($0.prefix(2)) }) {
    case "ru": "Продолжить"
    case "lt": "Tęsti"
    default: "Continue"
    }
  }
}
