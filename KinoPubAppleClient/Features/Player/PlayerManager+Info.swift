//
//  PlayerManager+Info.swift
//  KinoPubAppleClient
//
//  What the system player's info card says about the title: the plot, the year and genres, the poster.
//

import AVFoundation
import Foundation
import KinoPubBackend
import KinoPubUI

extension PlayerManager {
  /// The movie playing, or the show of the episode once it is loaded.
  var infoTitle: MediaItem? { (playItem as? MediaItem) ?? catalogItem }

  /// Loads what the card needs (a TV shows it under the video).
  func loadInfo() {
    guard watchMode == .media else { return }
    loadEpisodesForPanel()
    loadInfoPoster()
  }

  /// Once per title; the card then stays the same from episode to episode.
  func loadInfoPoster() {
    guard PlatformChrome.playerShowsInfoCard, infoPoster == nil, let text = infoTitle?.posters.medium,
          let url = URL(string: text) else { return }
    Task { @MainActor [weak self] in
      guard let (data, response) = try? await URLSession.shared.data(from: url),
            (response as? HTTPURLResponse)?.statusCode == 200, let self else { return }
      self.infoPoster = data
      self.applyTitleMetadata()
    }
  }

#if os(iOS) || os(tvOS)
  /// Everything the system shows about the item: its title and, once known, the card's text and poster.
  var itemMetadata: [AVMetadataItem] {
    var items = Self.titleMetadata(for: playItem, showTitle: catalogTitle)
    guard PlatformChrome.playerShowsInfoCard, let title = infoTitle else { return items }
    let facts = [title.year > 0 ? String(title.year) : nil,
                 title.genres.prefix(3).compactMap(\.title).joined(separator: ", "),
                 title.countries.prefix(2).map(\.title).joined(separator: ", ")]
      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    if !facts.isEmpty { items.append(Self.metadata(.quickTimeMetadataGenre, facts as NSString)) }
    if !title.plot.isEmpty { items.append(Self.metadata(.commonIdentifierDescription, title.plot as NSString)) }
    if let infoPoster { items.append(Self.metadata(.commonIdentifierArtwork, infoPoster as NSData)) }
    return items
  }

  private static func metadata(_ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol) -> AVMetadataItem {
    let entry = AVMutableMetadataItem()
    entry.identifier = identifier
    entry.value = value
    if value is NSData { entry.dataType = kCMMetadataBaseDataType_JPEG as String }
    entry.extendedLanguageTag = "und"
    return entry
  }
#endif
}
