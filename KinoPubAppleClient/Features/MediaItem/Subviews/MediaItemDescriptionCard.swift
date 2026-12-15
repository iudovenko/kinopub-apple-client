//
//  MediaItemDescriptionView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubKit

/// Title, meta line with ratings, the primary "Watch / Resume" button, the round secondary actions and the plot.
struct MediaItemDescriptionCard: View {

  var model: MediaItemModel
  @Environment(\.appContext) private var appContext
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor
  /// Opens the download sheet (series: episode picker, movie: quality / tracks).
  var onDownload: () -> Void
  /// Plays the item from 0:00 (resets the saved position first).
  var onPlayFromStart: (any PlayableItem) -> Void
  /// Whether the primary button is on screen (the phone shows a sticky resume bar once it scrolls away).
  var onPrimaryVisible: (Bool) -> Void = { _ in }
  /// iPad: the big poster-style title of the glass panel.
  var largeTitle: Bool = false
  @ScaledMetric(relativeTo: .largeTitle) private var largeTitleSize: CGFloat = 46
  /// Bumped on every folder tap (not on load / rollback) to drive the haptic.
  @State private var bookmarkTapCount: Int = 0
  /// Side of the round action buttons' icon area; grows with Dynamic Type.
  @ScaledMetric(relativeTo: .title3) private var actionSide: CGFloat = 26
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var mediaItem: MediaItem { model.mediaItem }
  private var isSkeleton: Bool { !model.itemLoaded }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 6) {
        Text(mediaItem.localizedTitle)
          .font(largeTitle ? .system(size: largeTitleSize, weight: .heavy) : .largeTitle.weight(.heavy))
          .foregroundStyle(Color.KinoPub.text)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .skeleton(enabled: isSkeleton)
        if !mediaItem.originalTitle.isEmpty, mediaItem.originalTitle != mediaItem.localizedTitle {
          Text(mediaItem.originalTitle)
            .font(.title3)
            .foregroundStyle(Color.KinoPub.subtitle)
            .fixedSize(horizontal: false, vertical: true)
            .skeleton(enabled: isSkeleton)
        }
      }
      metaLine
      primaryAction
        .padding(.top, 4)
      actionsRow
      MediaItemFolderChips(model: model, limit: largeTitle ? 8 : 6)
      downloadStatus
      plot
        .padding(.top, 4)
      if !qualities.isEmpty {
        HStack(spacing: 8) {
          ForEach(qualities, id: \.self) { qualityBadge(text: $0) }
        }
      }
    }
  }

  // MARK: - Meta line

  /// "2023 · 3 seasons · ~45 min · Drama, Comedy" plus the KP / IMDb badges; wraps under each other when narrow.
  var metaLine: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) {
        metaTextView.lineLimit(1)
        ratings
      }
      VStack(alignment: .leading, spacing: 8) {
        metaTextView
        ratings
      }
    }
    .skeleton(enabled: isSkeleton)
  }

  private var metaTextView: some View {
    Text(metaText)
      .font(.subheadline)
      .foregroundStyle(Color.KinoPub.subtitle)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("mediaItem.meta")
  }

  @ViewBuilder
  private var ratings: some View {
    if (mediaItem.kinopoiskRating ?? 0) > 0 || (mediaItem.imdbRating ?? 0) > 0 {
      ContentItemRatingView(imdbScore: mediaItem.imdbRating, kinopoiskScore: mediaItem.kinopoiskRating)
        .fixedSize()
    }
  }

  var metaText: String {
    [mediaItem.year > 0 ? "\(mediaItem.year)" : nil,
     mediaItem.runtimeSummary,
     mediaItem.genres.compactMap { $0.title }.prefix(3).joined(separator: ", ")]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  // MARK: - Primary action

  @ViewBuilder
  var primaryAction: some View {
    let target = model.playbackTarget
    VStack(alignment: .leading, spacing: 8) {
      Group {
        if let target {
          PlayerLink(item: target.item, route: AppRoute.player(target.item)) {
            primaryLabel(for: target)
          }
          .contextMenu {
            if target.kind == .resume {
              Button {
                onPlayFromStart(target.item)
              } label: {
                Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
              }
            }
          }
        } else {
          // Loading (or no playable file): same size as the real button.
          Button {} label: { primaryLabel(for: nil) }
            .disabled(true)
        }
      }
      .buttonStyle(.glassProminent)
      .tint(Color.KinoPub.accent)
      .controlSize(.extraLarge)
      .skeleton(enabled: isSkeleton)
      .accessibilityIdentifier("mediaItem.primary")
      .onScrollVisibilityChange(threshold: 0.2) { onPrimaryVisible($0) }

      if let caption = Self.caption(for: target) {
        HStack(spacing: 10) {
          if let progress = target?.progress, progress > 0 {
            ProgressView(value: progress)
              .tint(Color.KinoPub.accent)
              .frame(maxWidth: 90)
              .accessibilityHidden(true)
          }
          Text(caption)
            .font(.footnote)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(2)
            .accessibilityLabel(Self.caption(for: target, spoken: true) ?? caption)
        }
      }
    }
  }

  private func primaryLabel(for target: PlaybackTarget?) -> some View {
    Label {
      Text(Self.primaryTitle(for: target))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    } icon: {
      Image(systemName: "play.fill")
    }
    .font(.headline)
    // Black on the light green accent: white reads at about 2:1.
    .foregroundStyle(Color.black)
    .frame(minWidth: 220)
    // VoiceOver reads "Season 1, episode 6" instead of the abbreviated "S1 · E6".
    .accessibilityLabel(Text(Self.primaryTitle(for: target, spoken: true)))
  }

  static func primaryTitle(for target: PlaybackTarget?, spoken: Bool = false) -> LocalizedStringKey {
    guard let target else { return "Watch" }
    let episodeLabel = spoken ? target.episodeAccessibilityLabel : target.episodeLabel
    switch target.kind {
    case .start:
      return "Watch"
    case .resume:
      if let label = episodeLabel { return "MediaItem_Resume \(label)" }
      if let position = target.position { return "MediaItem_Resume \(Self.clock(position))" }
      return "Continue_Resume"
    case .next:
      if let label = episodeLabel { return "MediaItem_PlayEpisode \(label)" }
      return "Watch"
    }
  }

  /// Episode title and / or the remaining time under the primary button.
  static func caption(for target: PlaybackTarget?, spoken: Bool = false) -> String? {
    guard let target else { return nil }
    var parts: [String] = []
    if let episode = target.item as? Episode {
      let episodeLabel = spoken ? target.episodeAccessibilityLabel : target.episodeLabel
      if target.kind == .start, let label = episodeLabel { parts.append(label) }
      parts.append(Self.title(of: episode))
    }
    if let remaining = target.remaining, remaining >= 60 {
      parts.append(String(format: String(localized: "MediaItem_TimeLeft"), Self.minutes(remaining)))
    }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  // MARK: - Secondary actions

  /// Uniform round glass buttons: bookmarks, download, watched (movies), share, trailer.
  var actionsRow: some View {
    HStack(alignment: .top, spacing: 2) {
      captioned("MediaItem_Caption_Bookmark") { bookmarkMenu }
      if model.supportsWatchlist {
        captioned("MediaItem_Caption_Watchlist") {
        Button {
          model.toggleWatchlist(using: appContext.actionsService)
        } label: {
          actionLabel(model.inWatchlist ? "Watchlist_Remove" : "Watchlist_Add",
                      systemImage: model.inWatchlist ? "eye.fill" : "eye")
        }
        .help(Text(model.inWatchlist ? "Watchlist_Remove" : "Watchlist_Add"))
        .accessibilityLabel("Watchlist_Accessibility_Label")
        .accessibilityValue(Text(model.inWatchlist ? "Watchlist_InList" : "Watchlist_NotInList"))
        .accessibilityAddTraits(model.inWatchlist ? .isSelected : [])
        .accessibilityIdentifier("title.watchlist")
        .sensoryFeedback(.selection, trigger: model.inWatchlist)
        .disabled(isSkeleton)
        }
      }
      captioned("MediaItem_Caption_Download") {
      Button(action: onDownload) {
        actionLabel(isMovieDownloaded ? "MediaItem_Downloaded" : "Download",
                    systemImage: isMovieDownloaded ? "arrow.down.circle.fill" : "arrow.down.circle")
      }
      .help(Text("Download"))
      .accessibilityIdentifier("title.download")
      .disabled(isSkeleton)
      }
      if !model.hasSeasons {
        captioned("MediaItem_Caption_Watched") {
        Button {
          model.toggleWatched(using: appContext.actionsService)
        } label: {
          actionLabel(model.isWatched ? "Mark_Unwatched" : "Mark_Watched",
                      systemImage: model.isWatched ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .help(Text(model.isWatched ? "Mark_Unwatched" : "Mark_Watched"))
        .accessibilityIdentifier("title.watched")
        .sensoryFeedback(.selection, trigger: model.isWatched)
        .disabled(isSkeleton)
        }
      }
      if let url = URL(string: "https://kino.pub/item/view/\(model.mediaItemId)") {
        captioned("MediaItem_Caption_Share") {
        ShareLink(item: url) {
          actionLabel("MediaItem_Share", systemImage: "square.and.arrow.up")
        }
        .help(Text("MediaItem_Share"))
        .accessibilityIdentifier("title.share")
        .disabled(isSkeleton)
        }
      }
      if hasTrailer || isSkeleton {
        captioned("MediaItem_Caption_Trailer") {
        PlayerLink(item: mediaItem, watchMode: .trailer, route: AppRoute.trailerPlayer(mediaItem)) {
          actionLabel("Trailer", systemImage: "film")
        }
        .help(Text("Trailer"))
        .accessibilityIdentifier("title.trailer")
        .disabled(isSkeleton)
        }
      }
    }
    .buttonStyle(.glass)
    .buttonBorderShape(.circle)
    .controlSize(.large)
    .tint(Color.KinoPub.text)
    // Five icon-only circles must fit a phone: cap their growth, long press shows the large content viewer instead.
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    .accessibilityShowsLargeContentViewer()
  }

  /// Design A: a short word under each round button. The word sits beside the button (not in its glass) and is
  /// hidden from VoiceOver, which reads the button's own label; at accessibility sizes only the circles stay.
  private func captioned<Content: View>(_ caption: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 6) {
      content()
      if !dynamicTypeSize.isAccessibilitySize {
        Text(caption)
          .font(.caption2.weight(.medium))
          .foregroundStyle(Color.KinoPub.subtitle)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .dynamicTypeSize(...DynamicTypeSize.xLarge)
          .accessibilityHidden(true)
      }
    }
    // Five columns of 70 fit a 402-point phone (362 points between the margins).
    .frame(width: 70)
  }

  private func actionLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .labelStyle(.iconOnly)
      .font(.title3)
      .frame(width: actionSide, height: actionSide)
  }

  /// Progress of this title's running downloads, and for shows how many episodes are already on the device.
  @ViewBuilder
  private var downloadStatus: some View {
    let downloaded = model.downloadedIDs.count - model.activeDownloads.count
    if !model.activeDownloads.isEmpty || (model.hasSeasons && downloaded > 0) {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(model.activeDownloads) { download in
          DownloadProgressRow(download: download, showsEpisode: model.hasSeasons)
        }
        if model.hasSeasons && downloaded > 0 {
          Label("MediaItem_EpisodesDownloaded \(downloaded)", systemImage: "arrow.down.circle.fill")
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      .padding(12)
      .frame(maxWidth: 420, alignment: .leading)
      .background(Color.KinoPub.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .accessibilityIdentifier("mediaItem.downloadStatus")
    }
  }

  private var hasTrailer: Bool {
    mediaItem.trailer?.url?.isEmpty == false
  }

  private var isMovieDownloaded: Bool {
    !model.hasSeasons && !model.downloadedIDs.isEmpty
  }

  /// Folder picker in the spirit of Apple TV's "Add to Up Next": a checkmark per folder, the menu stays open so
  /// several folders can be toggled in a row.
  var bookmarkMenu: some View {
    let memberCount = model.bookmarkFolders.filter(\.isMember).count
    return Menu {
      if model.bookmarkFolders.isEmpty {
        Text("Bookmark_NoFolders")
      } else {
        Section("Bookmark_MenuTitle") {
          ForEach(model.bookmarkFolders) { folder in
            // `StringProtocol` init: folder titles come from the server (default folders localized like the Bookmarks tab).
            Toggle(BookmarkFolderTitle.localized(folder.title), isOn: Binding(get: { folder.isMember },
                                               set: { _ in
                                                 bookmarkTapCount += 1
                                                 model.toggleBookmark(folderId: folder.id)
                                               }))
          }
        }
      }
    } label: {
      actionLabel(memberCount > 0 ? "Bookmark_Saved" : "Bookmark_Add",
                  systemImage: memberCount > 0 ? "bookmark.fill" : "bookmark")
    }
    .menuStyle(.button)
    .menuActionDismissBehavior(.disabled)
    .disabled(isSkeleton || !(model.bookmarkFoldersLoaded && network.isOnline))
    .help(Text(memberCount > 0 ? "Bookmark_Saved" : "Bookmark_Add"))
    .accessibilityLabel(Text("Bookmark_Accessibility_Label"))
    .accessibilityValue(memberCount > 0 ? Text("Bookmark_InFoldersCount \(memberCount)") : Text("Bookmark_NotInFolders"))
    .accessibilityHint(Text("Bookmark_Accessibility_Hint"))
    .accessibilityIdentifier("mediaItem.bookmarks")
    .sensoryFeedback(.selection, trigger: bookmarkTapCount)
  }

  // MARK: - Plot & qualities

  var plot: some View {
    Text(mediaItem.plot)
      .font(.body)
      .foregroundStyle(Color.KinoPub.text)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: 720, alignment: .leading)
      .skeleton(enabled: isSkeleton)
  }

  /// Real qualities of the item instead of hard-coded badges.
  var qualities: [String] {
    var seen = Set<String>()
    return mediaItem.files.map(\.quality).filter { seen.insert($0).inserted }
  }

  func qualityBadge(text: String) -> some View {
    Text(text)
      .font(.caption.weight(.semibold))
      .foregroundStyle(Color.KinoPub.subtitle)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .skeleton(enabled: isSkeleton)
  }

  // MARK: - Formatting

  /// Episode title, or "Episode N" when the server sends none.
  static func title(of episode: Episode) -> String {
    episode.title.isEmpty ? String(format: String(localized: "MediaItem_EpisodeNumber"), episode.number) : episode.title
  }

  /// "12:30" / "1:05:10".
  static func clock(_ seconds: TimeInterval) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute, .second] : [.minute, .second]
    formatter.unitsStyle = .positional
    formatter.zeroFormattingBehavior = .pad
    return formatter.string(from: seconds) ?? ""
  }

  /// "22 min" / "1 hr 5 min" in the user's language.
  static func minutes(_ seconds: TimeInterval) -> String {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
    formatter.unitsStyle = .short
    return formatter.string(from: (seconds / 60).rounded() * 60) ?? ""
  }
}

extension MediaItem {
  /// Series: "3 seasons · ~45 min" (average episode); movies: "1h 52m". `nil` when nothing is known.
  var runtimeSummary: String? {
    if let seasons, !seasons.isEmpty {
      let durations = seasons.flatMap(\.episodes).map(\.duration).filter { $0 > 0 }
      let average = durations.isEmpty ? duration.average : Double(durations.reduce(0, +)) / Double(durations.count)
      let count = String(localized: "MediaItem_SeasonsCount \(seasons.count)")
      guard average >= 60 else { return count }
      let minutes = Int((average / 60).rounded())
      return count + " · " + String(format: String(localized: "MediaItem_AverageMinutes"), minutes)
    }
    let videoSeconds = TimeInterval(videos?.first?.duration ?? 0)
    let seconds = videoSeconds > 0 ? videoSeconds : duration.total
    guard seconds >= 60 else { return nil }
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.hour, .minute]
    formatter.unitsStyle = .abbreviated
    return formatter.string(from: (seconds / 60).rounded() * 60)
  }
}

struct MediaItemDescriptionCard_Previews: PreviewProvider {
  static var previews: some View {
    NavigationStack {
      MediaItemDescriptionCard(model: MediaItemModel(mediaItemId: MediaItem.mock().id,
                                                     itemsService: VideoContentServiceMock(),
                                                     downloadManager: DownloadManager<DownloadMeta>(fileSaver: FileSaver(),
                                                                                                 database: DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())),
                                                     errorHandler: ErrorHandler()),
                               onDownload: {},
                               onPlayFromStart: { _ in })
      .environment(NetworkMonitor.shared)
      .padding()
    }
  }
}


/// One running download: episode, progress bar, state and pause / resume.
private struct DownloadProgressRow: View {
  var download: Download<DownloadMeta>
  let showsEpisode: Bool

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(title).font(.subheadline.weight(.semibold))
          Spacer(minLength: 8)
          Text(statusText)
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(download.state == .failed ? Color.KinoPub.accentRed : Color.KinoPub.subtitle)
        }
        ProgressView(value: Double(min(max(download.progress, 0), 1)))
          .tint(download.state == .paused ? Color.secondary : Color.KinoPub.accent)
      }
      Button {
        switch download.state {
        case .inProgress, .queued: download.pause()
        case .paused, .failed: download.resume()
        }
      } label: {
        Image(systemName: download.state == .inProgress || download.state == .queued ? "pause.circle.fill" : (download.state == .failed ? "arrow.clockwise.circle.fill" : "play.circle.fill"))
          .font(.title2)
      }
      .buttonStyle(.plain)
      .foregroundStyle(Color.KinoPub.accent)
      .accessibilityLabel(Text(download.state == .inProgress || download.state == .queued ? "Download_Pause" : "Download_Resume"))
    }
  }

  private var title: String {
    let meta = download.metadata.metadata
    if showsEpisode, let season = meta.season, let episode = meta.video {
      return EpisodeLabel.short(season: season, episode: episode)
    }
    return String(localized: "Downloads_Active")
  }

  private var statusText: String {
    let percent = "\(Int((download.progress * 100).rounded()))%"
    switch download.state {
    case .failed: return String(localized: "Download_Failed")
    case .paused: return "\(String(localized: "Download_Paused")) · \(percent)"
    case .queued, .inProgress:
      return download.writtenBytes == 0 ? String(localized: "Download_Waiting") : percent
    }
  }
}

/// Phone, design C: once the primary button has scrolled away, a glass bar at the bottom keeps
/// "Continue · S2 · E4" one tap away.
struct MediaItemResumeBar: View {
  let mediaItem: MediaItem
  let target: PlaybackTarget

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(MediaItemDescriptionCard.primaryTitle(for: target))
          .font(.caption.weight(.bold))
          .textCase(.uppercase)
          .foregroundStyle(Color.KinoPub.accent)
          .lineLimit(1)
        Text(mediaItem.localizedTitle)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
        if let caption = MediaItemDescriptionCard.caption(for: target) {
          Text(caption)
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      PlayerLink(item: target.item, route: AppRoute.player(target.item)) {
        Image(systemName: "play.fill")
          .font(.title3)
          .foregroundStyle(Color.black)
          .frame(width: 30, height: 30)
      }
      .buttonStyle(.glassProminent)
      .buttonBorderShape(.circle)
      .tint(Color.KinoPub.accent)
      .controlSize(.large)
      .accessibilityLabel(Text(MediaItemDescriptionCard.primaryTitle(for: target, spoken: true)))
      .accessibilityIdentifier("mediaItem.resumeBar.play")
    }
    .padding(.leading, 18)
    .padding(.trailing, 8)
    .padding(.vertical, 8)
    .glassEffect(.regular, in: Capsule())
    // A phone on its side: a bar, not a banner across the whole width.
    .frame(maxWidth: 560)
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mediaItem.resumeBar")
  }
}
