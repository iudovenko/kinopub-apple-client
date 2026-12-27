//
//  ContentProvider.swift
//  KinoPubTopShelf
//
//  The Apple TV Top Shelf: «Продолжить» as the app last saved it (App Group snapshot, KinoPubKit). No network and no
//  account here; the system loads the art. Full-screen banners, as the Apple TV app has: the art, the episode and what
//  the title is about, with a button to go on watching and one for its page.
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
    let items = snapshot.continueItems.map { entry -> TVTopShelfCarouselItem in
      let item = TVTopShelfCarouselItem(identifier: String(entry.id))
      item.title = entry.title
      item.contextTitle = [continueTitle, entry.subtitle].compactMap { $0 }.joined(separator: " · ")
      if let url = entry.imageURL { item.setImageURL(url, for: [.screenScale1x, .screenScale2x]) }
      if let details = entry.details {
        item.summary = details.summary
        item.genre = details.genre
        if let duration = details.duration { item.duration = duration }
        item.creationDate = details.year.flatMap { Calendar(identifier: .gregorian).date(from: DateComponents(year: $0, month: 7)) }
        item.mediaOptions = details.is4K ? .videoResolution4K : .videoResolutionHD
        if !details.ratings.isEmpty {
          item.namedAttributes = [TVTopShelfNamedAttribute(name: ratingTitle, values: details.ratings)]
        }
      }
      item.displayAction = TVTopShelfAction(url: entry.displayURL)
      item.playAction = TVTopShelfAction(url: entry.playURL)
      return item
    }
    return TVTopShelfCarouselContent(style: .details, items: items)
  }

  private static var ratingTitle: String {
    switch Locale.preferredLanguages.first.map({ String($0.prefix(2)) }) {
    case "ru": "Рейтинг"
    case "lt": "Įvertinimas"
    default: "Rating"
    }
  }

  /// «Continue» in the app's languages (the extension carries no string catalog).
  private static var continueTitle: String {
    switch Locale.preferredLanguages.first.map({ String($0.prefix(2)) }) {
    case "ru": "Продолжить"
    case "lt": "Tęsti"
    default: "Continue"
    }
  }
}
