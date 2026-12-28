//
//  PlayerManager+Info.swift
//  KinoPubAppleClient
//
//  What the system player's info card says about the title (a TV, Down on the remote; docs/specs/tvos-1.3.md §15):
//  the plot, the year · genres · countries and the poster. iOS keeps the title line only.
//

import AVFoundation
import Foundation
import KinoPubBackend
import KinoPubUI
#if canImport(UIKit)
import UIKit
#endif

extension PlayerManager {
  /// The movie playing, or the show of the episode once it is loaded.
  var infoTitle: MediaItem? { (playItem as? MediaItem) ?? catalogItem }

  /// Loads what the card needs: the show (for an episode) and the poster.
  func loadInfo() {
    guard watchMode == .media, PlatformChrome.playerFillsInfoCard else { return }
    loadEpisodesForPanel()
    loadInfoPoster()
  }

  /// Once per title, through the app's image cache (fixture images in UI tests); the card then stays the same from
  /// episode to episode.
  func loadInfoPoster() {
#if os(iOS) || os(tvOS)
    guard PlatformChrome.playerFillsInfoCard, infoPoster == nil,
          let text = infoTitle?.posters.big ?? infoTitle?.posters.medium, let url = URL(string: text) else { return }
    Task { @MainActor [weak self] in
      guard let image = try? await ImagePipeline.shared.image(for: url),
            let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.85), let self, self.infoPoster == nil else { return }
      self.infoPoster = data
      self.applyTitleMetadata()
    }
#endif
  }

#if os(iOS) || os(tvOS)
  /// Everything the system shows about the item: its title and, on a TV once known, the card's text and poster.
  var itemMetadata: [AVMetadataItem] {
    var items = Self.titleMetadata(for: playItem, showTitle: catalogTitle)
    guard PlatformChrome.playerFillsInfoCard, watchMode == .media, let title = infoTitle else { return items }
    let facts = [title.year > 0 ? String(title.year) : nil,
                 title.genres.prefix(3).compactMap(\.title).joined(separator: ", "),
                 title.countries.prefix(2).map(\.title).joined(separator: ", ")]
      .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    if !facts.isEmpty { items.append(Self.infoMetadata(.quickTimeMetadataGenre, facts as NSString)) }
    if !title.plot.isEmpty { items.append(Self.infoMetadata(.commonIdentifierDescription, title.plot as NSString)) }
    if let infoPoster { items.append(Self.infoMetadata(.commonIdentifierArtwork, infoPoster as NSData)) }
    return items
  }

  private static func infoMetadata(_ identifier: AVMetadataIdentifier,
                                   _ value: any NSCopying & NSObjectProtocol) -> AVMetadataItem {
    let entry = AVMutableMetadataItem()
    entry.identifier = identifier
    entry.value = value
    if value is NSData { entry.dataType = kCMMetadataBaseDataType_JPEG as String }
    entry.extendedLanguageTag = "und"
    return entry
  }
#endif
}
