//
//  MediaItemDescriptionView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubKit

struct MediaItemDescriptionCard: View {
  
  var mediaItem: MediaItem
  var isSkeleton: Bool
  /// Chosen episodes (or the movie) + quality / audio / subtitles.
  var onDownload: ([DownloadableMediaItem], HLSDownloadSelection) -> Void
  /// Reads the stream's options for the download sheet.
  var inspectDownload: (DownloadableMediaItem) async throws -> HLSStreamInfo = { _ in throw DownloadError.invalidPlaylist }
  var isDownloaded: (DownloadableMediaItem) -> Bool = { _ in false }
  var isWatched: Bool = false
  var onWatchedToggle: () -> Void
  @State private var showDownloadSheet: Bool = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(mediaItem.localizedTitle)
        .font(.largeTitle.weight(.bold))
        .foregroundStyle(Color.KinoPub.text)
        .fixedSize(horizontal: false, vertical: true)
        .skeleton(enabled: isSkeleton)
      if !mediaItem.originalTitle.isEmpty, mediaItem.originalTitle != mediaItem.localizedTitle {
        Text(mediaItem.originalTitle)
          .font(.title3)
          .foregroundStyle(Color.KinoPub.subtitle)
          .skeleton(enabled: isSkeleton)
      }
      metaLine
      plot
      HStack(spacing: 10) {
        ForEach(qualities, id: \.self) { metaIcon(text: $0) }
        Spacer(minLength: 0)
      }
      .padding(.top, 4)
      actionIcons
        .padding(.top, 8)
    }
  }

  /// Year, duration and genres in one secondary line, e.g. "2026 · 1:24:00 · Comedy".
  var metaLine: some View {
    Text(metaText)
      .font(.subheadline)
      .foregroundStyle(Color.KinoPub.subtitle)
      .skeleton(enabled: isSkeleton)
  }

  var metaText: String {
    [mediaItem.year > 0 ? "\(mediaItem.year)" : nil,
     mediaItem.duration.totalFormatted,
     mediaItem.genres.compactMap { $0.title }.prefix(3).joined(separator: ", ")]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  /// Real qualities of the item instead of hard-coded badges.
  var qualities: [String] {
    var seen = Set<String>()
    return mediaItem.files.map(\.quality).filter { seen.insert($0).inserted }
  }

  var plot: some View {
    Text(mediaItem.plot)
      .font(.body)
      .foregroundStyle(Color.KinoPub.text)
      .fixedSize(horizontal: false, vertical: true)
      .skeleton(enabled: isSkeleton)
  }

  func metaIcon(text: String) -> some View {
    Text(text)
      .font(.caption.weight(.semibold))
      .foregroundStyle(Color.KinoPub.subtitle)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .skeleton(enabled: isSkeleton, size: CGSize(width: 60, height: 20))
  }

  var actionIcons: some View {
    HStack {
      if !mediaItem.isSeries {
        Button(action: onWatchedToggle) {
          Label(isWatched ? "Mark_Unwatched" : "Mark_Watched",
                systemImage: isWatched ? "eye.slash" : "eye")
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .tint(Color.KinoPub.accent)
        .disabled(isSkeleton)
      }
      Button(action: {
        showDownloadSheet = true
      }, label: {
        Label("Download", systemImage: "arrow.down.circle")
      })
      .buttonStyle(.bordered)
      .controlSize(.large)
      .tint(Color.KinoPub.accent)
      .disabled(isSkeleton)
      // One sheet for series (pick episodes) and movies: quality, audio tracks, subtitles.
      .sheet(isPresented: $showDownloadSheet) {
        EpisodesDownloadSheet(mediaItem: mediaItem,
                              items: downloadableItems,
                              isDownloaded: isDownloaded,
                              inspect: inspectDownload,
                              onConfirm: onDownload)
      }
#if os(macOS)
      .buttonStyle(PlainButtonStyle())
#endif
      
    }
    
  }
  
  /// Episodes of a series, or the movie itself as a single item.
  private var downloadableItems: [DownloadableMediaItem] {
    if mediaItem.seasons?.isEmpty == false { return mediaItem.downloadableItems }
    return [DownloadableMediaItem(name: mediaItem.title,
                                  files: mediaItem.files,
                                  mediaItem: mediaItem,
                                  watchingMetadata: WatchingMetadata(id: mediaItem.id, video: nil, season: nil))]
  }

  func image(imageName: String) -> some View {
    Image(systemName: imageName)
      .foregroundStyle(Color.KinoPub.accent)
      .font(.title)
      .skeleton(enabled: isSkeleton, size: CGSize(width: 30, height: 30))
  }
}

struct MediaItemDescriptionCard_Previews: PreviewProvider {
  struct Preview: View {
    var body: some View {
      MediaItemDescriptionCard(mediaItem: MediaItem.mock(), isSkeleton: true, onDownload: { _,_  in }, onWatchedToggle: {})
    }
  }
  
  static var previews: some View {
    NavigationStack {
      Preview()
    }
  }
}
