//
//  MediaItemModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 2.08.2023.
//

import Foundation
import KinoPubBackend
import OSLog
import KinoPubLogging
import KinoPubKit

@MainActor
class MediaItemModel: ObservableObject {

  private var itemsService: VideoContentService
  private var downloadManager: DownloadManager<DownloadMeta>
  private var errorHandler: ErrorHandler
  private var downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>?
  public var linkProvider: NavigationLinkProvider
  public var mediaItemId: Int
  
  @Published public var mediaItem: MediaItem = MediaItem.mock()
  @Published public var itemLoaded: Bool = false
  @Published public var loadFailed: Bool = false
  /// Watched state of a single-video item (movie); series are handled per season / episode.
  @Published public var isWatched: Bool = false

  init(mediaItemId: Int,
       itemsService: VideoContentService,
       downloadManager: DownloadManager<DownloadMeta>,
       linkProvider: NavigationLinkProvider,
       errorHandler: ErrorHandler,
       downloadedFilesDatabase: DownloadedFilesDatabase<DownloadMeta>? = nil) {
    self.downloadedFilesDatabase = downloadedFilesDatabase
    self.itemsService = itemsService
    self.mediaItemId = mediaItemId
    self.linkProvider = linkProvider
    self.errorHandler = errorHandler
    self.downloadManager = downloadManager
  }

  func fetchData() {
    loadFailed = false
    Task {
      do {
        mediaItem = try await itemsService.fetchDetails(for: "\(mediaItemId)").item
        let mediaId = mediaItem.id
        mediaItem.seasons = mediaItem.seasons?.map({ $0.mediaId = mediaId; return $0 })
        // Chain the episodes so the player can autoplay the next one (also across seasons).
        let allEpisodes = (mediaItem.seasons ?? []).sorted { $0.number < $1.number }.flatMap { season in
          season.episodes.sorted { $0.number < $1.number }.map { episode -> Episode in
            episode.seasonNumber = season.number
            episode.mediaId = mediaId
            return episode
          }
        }
        for (index, episode) in allEpisodes.enumerated() {
          episode.nextEpisode = index + 1 < allEpisodes.count ? allEpisodes[index + 1] : nil
        }
        isWatched = mediaItem.videos?.first?.watching.status == 1
        itemLoaded = true
      } catch {
        loadFailed = true
      }
    }
  }
  
  /// Toggles the watched mark of a movie; reverts the UI state when the request fails.
  func toggleWatched(using actions: UserActionsService) {
    guard !mediaItem.isSeries else { return }
    let video = mediaItem.videos?.first?.number ?? 1
    isWatched.toggle()
    Task {
      do {
        try await actions.toggleWatching(id: mediaItem.id, video: video, season: nil)
      } catch {
        isWatched.toggle()
        errorHandler.setError(error)
      }
    }
  }

  /// `true` when this episode / movie is already on the device or being downloaded right now.
  func isDownloaded(_ item: DownloadableMediaItem) -> Bool {
    let meta = item.watchingMetadata
    if downloadedFilesDatabase?.readData()?.contains(where: { $0.metadata.id == item.mediaItem.id && $0.metadata.metadata == meta }) == true {
      return true
    }
    return downloadManager.activeDownloads.values.contains { $0.metadata.id == item.mediaItem.id && $0.metadata.metadata == meta }
  }

  /// Lists the qualities / audio tracks / subtitles of an item's HLS stream (the same for every episode).
  func inspectDownload(_ item: DownloadableMediaItem) async throws -> HLSStreamInfo {
    guard let url = Self.masterURL(of: item) else { throw APIClientError.urlError }
    return try await downloadManager.inspect(masterURL: url)
  }

  /// Starts the HLS downloads of the chosen episodes (or the movie) with one quality / track choice for all.
  func startDownloads(_ items: [DownloadableMediaItem], selection: HLSDownloadSelection) {
    for item in items {
      guard let url = Self.masterURL(of: item) else {
        errorHandler.setError(APIClientError.urlError)
        continue
      }
      let meta = DownloadMeta.make(from: item)
      downloadManager.startDownload(id: meta.downloadID, masterURL: url, selection: selection, metadata: meta)
    }
  }

  /// The HLS master playlist (`hls4`) is the same for every quality of a file.
  private static func masterURL(of item: DownloadableMediaItem) -> URL? {
    item.files.lazy.compactMap { URL(string: $0.url.hls4) }.first { $0.scheme?.hasPrefix("http") == true }
  }

}
