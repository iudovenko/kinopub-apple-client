//
//  DownloadMeta.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 10.11.2023.
//

import Foundation
import KinoPubBackend
import KinoPubKit
import KinoPubUI

/// Stored with every download (downloadedFiles.plist and Downloads/<id>/manifest.json). New fields must be
/// optional: entries written by older versions do not have them.
public struct DownloadMeta: PlayableItem, Codable, Equatable {
  public var id: Int
  public var files: [FileInfo]
  public var trailer: Trailer? { nil }
  public var originalTitle: String
  public var localizedTitle: String
  public var imageUrl: String
  public var metadata: WatchingMetadata
  /// Title of the show without the episode part (`nil` for movies and older entries).
  public var showTitle: String?
  /// Name of the episode as given by the catalog (`nil` when unknown or empty).
  public var episodeTitle: String?
  /// The title's scores when it was downloaded, so the Downloads rows show them offline (`nil` in older entries).
  public var kinopoiskRating: Double? = nil
  public var imdbRating: Double? = nil
}

extension DownloadMeta {
  /// Stable download id (the directory name in Documents/Downloads): item + video + season/episode.
  var downloadID: String {
    "\(id)_\(metadata.id)_s\(metadata.season ?? 0)_e\(metadata.video ?? 0)"
  }

  /// An episode of a show (movies have no season).
  var isEpisode: Bool { metadata.season != nil }

  static func make(from item: DownloadableMediaItem) -> DownloadMeta {
    let isSeries = item.mediaItem.isSeries
    let originalTitle = isSeries ? "\(item.mediaItem.originalTitle) \(item.name)" : item.mediaItem.originalTitle
    let localizedTitle = isSeries ? "\(item.mediaItem.localizedTitle) \(item.name)" : item.mediaItem.localizedTitle
    var episodeTitle: String?
    if isSeries, let season = item.watchingMetadata.season {
      let episode = item.mediaItem.seasons?.first { $0.number == season }?
        .episodes.first { $0.id == item.watchingMetadata.id }
      let title = episode?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      episodeTitle = title.isEmpty ? nil : title
    }
    return DownloadMeta(id: item.mediaItem.id,
                        files: item.files,
                        originalTitle: originalTitle,
                        localizedTitle: localizedTitle,
                        imageUrl: item.mediaItem.posters.small,
                        metadata: item.watchingMetadata,
                        showTitle: isSeries ? item.mediaItem.localizedTitle : nil,
                        episodeTitle: episodeTitle,
                        kinopoiskRating: item.mediaItem.kinopoiskRating,
                        imdbRating: item.mediaItem.imdbRating)
  }

  var ratings: TitleRatings { TitleRatings(kinopoisk: kinopoiskRating, imdb: imdbRating) }

  /// "Episode 6 · Rock Show" or "S1 · E6 · Rock Show" (with the season when the number alone is ambiguous or
  /// the episode has no name); `nil` for a movie. `spoken`: "Season 1, episode 6" for VoiceOver.
  func episodeLabel(includeSeason: Bool = true, spoken: Bool = false) -> String? {
    guard let season = metadata.season else { return nil }
    let number = metadata.video ?? 0
    let base: String
    if includeSeason || episodeTitle == nil {
      base = spoken ? EpisodeLabel.full(season: season, episode: number) : EpisodeLabel.short(season: season, episode: number)
    } else {
      base = String(localized: "Downloads_Episode \(number)")
    }
    guard let episodeTitle else { return base }
    return "\(base) · \(episodeTitle)"
  }
}

extension DownloadMeta: DownloadGroupingMeta {
  public var groupID: Int { id }
  public var seasonNumber: Int? { metadata.season }
  public var episodeNumber: Int? { metadata.video }
  /// The show title; older entries only stored "<show> S1E6".
  public var groupTitle: String {
    if let showTitle, !showTitle.isEmpty { return showTitle }
    return isEpisode ? DownloadLibrary.showTitle(fromCombinedTitle: localizedTitle) : localizedTitle
  }
}
