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

/// Title, meta line with ratings, one row of actions (white «Watch / Continue», the bookmarks menu, trailer,
/// download, «···»), where the user is, and the plot.
struct MediaItemDescriptionCard: View {

  enum Layout { case regular, compact }

  var model: MediaItemModel
  @Environment(\.appContext) private var appContext
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor
  /// Opens the download sheet (series: episode picker, movie: quality / tracks).
  var onDownload: () -> Void
  /// Plays the item from 0:00 (resets the saved position first).
  var onPlayFromStart: (any PlayableItem) -> Void
  /// Whether the primary button is on screen (the phone shows a sticky resume bar once it scrolls away).
  var onPrimaryVisible: (Bool) -> Void = { _ in }
  /// iPad: every action in one row beside the poster; phone: the primary button gets a row of its own.
  var layout: Layout = .compact
  @ScaledMetric(relativeTo: .largeTitle) private var regularTitleSize: CGFloat = 34
  /// Bumped on every folder tap (not on load / rollback) to drive the haptic.
  @State private var bookmarkTapCount: Int = 0
  /// Icon area of the round buttons (44 pt circles at the default size); grows with Dynamic Type.
  @ScaledMetric(relativeTo: .body) private var actionSide: CGFloat = 18
  @State private var plotExpanded = false
  
  private var mediaItem: MediaItem { model.mediaItem }
  /// iPad: 40-pt buttons and 15-pt text, so every action fits one row beside the poster (as in the mockup).
  private var actionControlSize: ControlSize { layout == .regular ? .regular : .large }
  private var isSkeleton: Bool { !model.itemLoaded }
  /// Loaded, but nothing to play yet (a premiere not on KinoPub): the primary button says so and ↓ is hidden.
  private var hasNoVideo: Bool { !isSkeleton && model.playbackTarget == nil }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        Text(mediaItem.localizedTitle)
          .font(layout == .regular ? .system(size: regularTitleSize, weight: .heavy) : .system(size: 30, weight: .heavy))
          .foregroundStyle(Color.KinoPub.text)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .skeleton(enabled: isSkeleton)
        if !mediaItem.originalTitle.isEmpty, mediaItem.originalTitle != mediaItem.localizedTitle {
          Text(mediaItem.originalTitle)
            .font(.subheadline)
            .foregroundStyle(Color.KinoPub.subtitle)
            .fixedSize(horizontal: false, vertical: true)
            .skeleton(enabled: isSkeleton)
        }
      }
      metaLine
      actionsRow
        .padding(.top, 4)
      progressCaption
      if hasNoVideo {
        Text(mediaItem.seasons?.isEmpty == false ? "MediaItem_NoVideoHint_Series" : "MediaItem_NoVideoHint_Movie")
          .font(.footnote)
          .foregroundStyle(Color.KinoPub.subtitle)
          .accessibilityIdentifier("title.noVideo.hint")
      }
      downloadStatus
      plot
        .padding(.top, 2)
    }
  }

  // MARK: - Meta line

  /// "2019 · 2 сезона [4K] КП 8,0  IMDb 8,7"; the ratings wrap under it when narrow.
  @ViewBuilder
  var metaLine: some View {
    if layout == .compact {
      compactMetaLines
    } else {
      regularMetaLine
    }
  }

  /// Phone: «2019 · 2 сезона  КП 8,0  IMDb 8,5  👍 8,9» (the scores drop before the year is cut), then the outlined
  /// chips «1080p  CC  AC3» on a line of their own.
  private var compactMetaLines: some View {
    VStack(alignment: .leading, spacing: 8) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          metaTextView.lineLimit(1)
          ratings
          likes
        }
        HStack(spacing: 10) {
          metaTextView.lineLimit(1)
          ratings
        }
        VStack(alignment: .leading, spacing: 6) {
          metaTextView
          HStack(spacing: 10) {
            ratings
            likes
          }
        }
      }
      let chips = techChips
      if !chips.isEmpty {
        HStack(spacing: 6) {
          ForEach(chips, id: \.self) { chip(text: $0) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("title.techChips")
      }
    }
    .skeleton(enabled: isSkeleton)
  }

  /// «1080p» / «4K», «CC» when there are subtitles, «AC3» for a 5.1 track.
  private var techChips: [String] {
    var chips: [String] = []
    if let best = model.qualities.first { chips.append(best) }
    if !model.subtitleNames.isEmpty { chips.append("CC") }
    if (mediaItem.ac3 ?? 0) > 0 { chips.append("AC3") }
    return chips
  }

  private func chip(text: String) -> some View {
    Text(verbatim: text)
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(Color.KinoPub.text)
      .padding(.horizontal, 5)
      .padding(.vertical, 2)
      .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
      .fixedSize()
  }

  /// kino.pub's own score (the share of likes, out of 10), as on the site; none without votes.
  @ViewBuilder
  private var likes: some View {
    if let score = Self.likesScore(mediaItem) {
      HStack(spacing: 3) {
        Image(systemName: "hand.thumbsup.fill")
          .font(.system(size: 12))
          .foregroundStyle(Color.KinoPub.accent)
        Text(verbatim: score)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
      }
      .fixedSize()
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("MediaItem_Likes \(score)"))
      .accessibilityIdentifier("title.likes")
    }
  }

  /// 89 % → «8,9», 100 % → «10»; nil when nobody voted.
  static func likesScore(_ item: MediaItem) -> String? {
    guard item.ratingVotes > 0, item.ratingPercentage > 0 else { return nil }
    let value = (item.ratingPercentage / 10 * 10).rounded() / 10
    return value >= 10 ? "10" : TitleRatings.format(value)
  }

  private var regularMetaLine: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) {
        metaTextView.lineLimit(1)
        qualityBadge
        ratings
      }
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 10) {
          metaTextView
          qualityBadge
        }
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
  private var qualityBadge: some View {
    if let best = model.qualities.first {
      Text(verbatim: best)
        .font(.caption2.weight(.bold))
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
        .fixedSize()
    }
  }

  /// «КП 8,0  IMDb 8,7» after the quality badge: the cards' text style, Kinopoisk first.
  @ViewBuilder
  private var ratings: some View {
    let ratings = TitleRatings(mediaItem)
    if !ratings.isEmpty {
      TitleRatingsView(ratings, style: .inline, size: 15)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ratings.spokenText() ?? ""))
        .accessibilityIdentifier("title.ratings")
    }
  }

  var metaText: String {
    [mediaItem.year > 0 ? "\(mediaItem.year)" : nil,
     mediaItem.seasonsSummary ?? mediaItem.movieRuntime]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  // MARK: - Actions

  /// iPad: «▶ Продолжить С2 · Э4», «🔖 Смотрю ▾», trailer, download, «···» in one row. Phone: the primary button
  /// fills a row of its own, the rest go under it.
  @ViewBuilder
  var actionsRow: some View {
    if layout == .regular {
      // Beside the facts card the row may not fit: then the smaller buttons go under «Продолжить».
      // Narrow column (sidebar open): the bookmark capsule drops its name before anything wraps (as in the mockup).
      // «Продолжить: сезон 2, серия 4» shortens to «Продолжить С2 · Э4» before anything else gives way.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) {
          primaryButton(long: true)
          secondaryActions
        }
        HStack(spacing: 8) {
          primaryButton(long: false)
          secondaryActions
        }
        HStack(spacing: 8) {
          primaryButton(long: false)
          secondaryActions(compactBookmark: true)
        }
        VStack(alignment: .leading, spacing: 10) {
          primaryButton(long: true)
          HStack(spacing: 10) { secondaryActions }
        }
      }
    } else {
      VStack(alignment: .leading, spacing: 10) {
        primaryButton(long: nil)
        HStack(spacing: 10) {
          secondaryActions
          Spacer(minLength: 0)
        }
      }
    }
  }

  private var secondaryActions: some View { secondaryActions(compactBookmark: false) }

  @ViewBuilder
  private func secondaryActions(compactBookmark: Bool) -> some View {
    bookmarkMenu(compact: compactBookmark)
      .layoutPriority(1)
    Group {
      if hasTrailer || isSkeleton {
        PlayerLink(item: mediaItem, watchMode: .trailer, route: AppRoute.trailerPlayer(mediaItem)) {
          roundLabel("Trailer", systemImage: "play.rectangle")
        }
        .help(Text("Trailer"))
        .accessibilityIdentifier("title.trailer")
        .disabled(isSkeleton)
      }
      if !hasNoVideo {
        Button(action: onDownload) {
          roundLabel(isMovieDownloaded ? "MediaItem_Downloaded" : "Download",
                     systemImage: isMovieDownloaded ? "checkmark.circle" : "arrow.down.to.line")
        }
        .help(Text("Download"))
        .accessibilityIdentifier("title.download")
        .disabled(isSkeleton)
      }
      moreMenu
    }
    .buttonStyle(.glass)
    .buttonBorderShape(.circle)
    .controlSize(actionControlSize)
    .tint(Color.KinoPub.text)
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    .accessibilityShowsLargeContentViewer()
  }

  private func roundLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .labelStyle(.iconOnly)
      .font(.body.weight(.semibold))
      .frame(width: actionSide, height: actionSide)
  }

  /// `long`: the spelled-out episode or the short code; nil (phone, the button fills its row) picks what fits.
  @ViewBuilder
  func primaryButton(long: Bool?) -> some View {
    let target = model.playbackTarget
    Group {
      if let target {
        PlayerLink(item: target.item, route: AppRoute.player(target.item)) {
          primaryLabel(for: target, long: long)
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
      } else if hasNoVideo {
        noVideoLabel
      } else {
        // Loading: same size as the real button.
        Button {} label: { primaryLabel(for: nil, long: long) }
          .disabled(true)
      }
    }
    .buttonStyle(.glassProminent)
    .tint(Color.white)
    .controlSize(actionControlSize)
    .skeleton(enabled: isSkeleton)
    .accessibilityIdentifier("mediaItem.primary")
    .onScrollVisibilityChange(threshold: 0.2) { onPrimaryVisible($0) }
  }

  /// «Видео пока нет» on a dim capsule: not a button, nothing to press.
  private var noVideoLabel: some View {
    Label("MediaItem_NoVideo", systemImage: "clock")
      .font(.headline)
      .foregroundStyle(Color.white.opacity(0.55))
      .padding(.horizontal, 20)
      .frame(minHeight: 50)
      .frame(maxWidth: layout == .compact ? .infinity : nil)
      .background(Color.white.opacity(0.12), in: Capsule())
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("title.noVideo")
  }

  private func primaryLabel(for target: PlaybackTarget?, long: Bool?) -> some View {
    Label {
      if layout == .compact {
        // «Продолжить: С2 · Э4»: the short form always, as in the phone mockup.
        Text(Self.primaryTitle(for: target))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      } else if let long {
        Text(Self.primaryTitle(for: target, long: long))
          .lineLimit(1)
      } else {
        ViewThatFits(in: .horizontal) {
          Text(Self.primaryTitle(for: target, long: true))
            .lineLimit(1)
          Text(Self.primaryTitle(for: target))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
    } icon: {
      Image(systemName: "play.fill")
    }
    .font(layout == .regular ? .system(size: 15, weight: .semibold) : .headline)
    .foregroundStyle(Color.black)
    .padding(.horizontal, 6)
    .frame(maxWidth: layout == .compact ? .infinity : nil)
    .fixedSize(horizontal: layout == .regular, vertical: false)
    // VoiceOver reads «Продолжить: сезон 1, серия 6» instead of the abbreviated «С1 · Э6».
    .accessibilityLabel(Text(Self.primaryTitle(for: target, spoken: true)))
  }

  /// A thin green line and «Чужие берега · осталось 24 мин» under the actions.
  @ViewBuilder
  private var progressCaption: some View {
    let target = model.playbackTarget
    if let caption = Self.caption(for: target) {
      HStack(spacing: 10) {
        if let progress = target?.progress, progress > 0 {
          ProgressView(value: progress)
            .tint(Color.KinoPub.accent)
            .frame(width: 120)
            .accessibilityHidden(true)
        }
        Text(Self.caption(for: target, spoken: true) ?? caption)
          .font(.footnote)
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(2)
      }
    }
  }

  static func primaryTitle(for target: PlaybackTarget?, spoken: Bool = false, long: Bool = false) -> LocalizedStringKey {
    guard let target else { return "Watch" }
    let isLong = spoken || long
    let episodeLabel = isLong ? (target.episodeInlineLabel ?? target.episodeAccessibilityLabel) : target.episodeLabel
    switch target.kind {
    case .start:
      return "Watch"
    case .resume:
      if let label = episodeLabel { return isLong ? "MediaItem_ResumeLong \(label)" : "MediaItem_Resume \(label)" }
      // A movie says just «Продолжить»: the time left is under the progress line.
      return "Continue_Resume"
    case .next:
      if let label = episodeLabel { return isLong ? "MediaItem_PlayEpisodeLong \(label)" : "MediaItem_PlayEpisode \(label)" }
      return "Watch"
    }
  }

  /// Episode title and / or the remaining time under the actions.
  static func caption(for target: PlaybackTarget?, spoken: Bool = false) -> String? {
    guard let target else { return nil }
    var parts: [String] = []
    if let episode = target.item as? Episode {
      let episodeLabel = spoken ? target.episodeAccessibilityLabel : target.episodeLabel
      if target.kind == .start, let label = episodeLabel { parts.append(label) }
      parts.append(Self.title(of: episode))
    }
    if let remaining = target.remaining, remaining >= 60 {
      parts.append(String(format: String(localized: "MediaItem_TimeLeftInline"), Self.minutes(remaining)))
    }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// «Буду смотреть», «Просмотрено» (movies), «Поделиться», «Смотреть сначала».
  private var moreMenu: some View {
    Menu {
      if model.supportsWatchlist {
        Toggle(isOn: Binding(get: { model.inWatchlist },
                             set: { _ in model.toggleWatchlist(using: appContext.actionsService) })) {
          Label("Watchlist_Add", systemImage: "eye")
        }
        .accessibilityIdentifier("title.watchlist")
      }
      if !model.hasSeasons {
        Toggle(isOn: Binding(get: { model.isWatched },
                             set: { _ in model.toggleWatched(using: appContext.actionsService) })) {
          Label("Mark_Watched", systemImage: "checkmark.circle")
        }
        .accessibilityIdentifier("title.watched")
      }
      if let url = URL(string: "https://kino.pub/item/view/\(model.mediaItemId)") {
        ShareLink(item: url) {
          Label("MediaItem_Share", systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("title.share")
      }
      if let target = model.playbackTarget, target.kind == .resume {
        Button {
          onPlayFromStart(target.item)
        } label: {
          Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
        }
      }
    } label: {
      roundLabel("MediaItem_MoreActions", systemImage: "ellipsis")
    }
    .menuStyle(.button)
    .help(Text("MediaItem_MoreActions"))
    .accessibilityLabel(Text("MediaItem_MoreActions"))
    .accessibilityIdentifier("title.more")
    .sensoryFeedback(.selection, trigger: model.inWatchlist)
    .sensoryFeedback(.selection, trigger: model.isWatched)
    .disabled(isSkeleton)
  }

  /// Progress of this title's running downloads (the episodes already on the device are counted in their header).
  @ViewBuilder
  private var downloadStatus: some View {
    if !model.activeDownloads.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(model.activeDownloads) { download in
          DownloadProgressRow(download: download, showsEpisode: model.hasSeasons)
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

  /// «Смотрю», «Смотрю +1» or «В закладки».
  private var bookmarkTitle: String {
    let members = model.bookmarkFolders.filter(\.isMember)
    guard let first = members.first else { return String(localized: "Bookmark_Add") }
    let name = BookmarkFolderTitle.localized(first.title)
    return members.count == 1 ? name : String(localized: "Bookmark_FolderAndMore \(name) \(members.count - 1)")
  }

  /// Folder picker in the spirit of Apple TV's "Add to Up Next": a checkmark per folder, the menu stays open so
  /// several folders can be toggled in a row. The capsule names the folder the title is in.
  var bookmarkMenu: some View { bookmarkMenu(compact: false) }

  func bookmarkMenu(compact: Bool) -> some View {
    let members = model.bookmarkFolders.filter(\.isMember)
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
      HStack(spacing: 6) {
        Image(systemName: members.isEmpty ? "bookmark" : "bookmark.fill")
        if !compact {
          Text(verbatim: bookmarkTitle)
            .lineLimit(1)
            .fixedSize(horizontal: layout == .regular, vertical: false)
          Image(systemName: "chevron.down")
            .font(.caption.weight(.semibold))
        }
      }
      .font(.subheadline.weight(.semibold))
      .frame(minHeight: actionSide)
    }
    .menuStyle(.button)
    .buttonStyle(.glass)
    .buttonBorderShape(.capsule)
    .controlSize(actionControlSize)
    .tint(Color.KinoPub.text)
    .menuActionDismissBehavior(.disabled)
    .disabled(isSkeleton || !(model.bookmarkFoldersLoaded && network.isOnline))
    .help(Text(members.isEmpty ? "Bookmark_Add" : "Bookmark_Saved"))
    .accessibilityLabel(Text("Bookmark_Accessibility_Label"))
    .accessibilityValue(members.isEmpty ? Text("Bookmark_NotInFolders")
                        : Text(verbatim: members.map { BookmarkFolderTitle.localized($0.title) }.joined(separator: ", ")))
    .accessibilityHint(Text("Bookmark_Accessibility_Hint"))
    .accessibilityIdentifier("mediaItem.bookmarks")
    .sensoryFeedback(.selection, trigger: bookmarkTapCount)
  }

  // MARK: - Plot

  /// Cut at a whole word with «… ещё» (as in the mockup); a tap shows the rest. Phone: three lines. iPad: about
  /// 600 characters, so the narrow column beside the facts card shows more lines than the full width. Never hides
  /// just a line or two behind «ещё».
  var plot: some View {
    let isRegular = layout == .regular
    let uiFont = isRegular ? PlotTruncation.Font.systemFont(ofSize: plotFontSize) : PlotTruncation.Font.preferredFont(forTextStyle: .callout)
    let spacing: CGFloat = isRegular ? 4 : 0
    let lines = isRegular ? PlotTruncation.lines(forCharacters: 600, width: plotWidth, font: uiFont) : 3
    let cut = plotExpanded ? nil : PlotTruncation.cut(mediaItem.plot, width: plotWidth, font: uiFont, lineSpacing: spacing,
                                                     more: String(localized: "MediaItem_PlotMore"), lines: lines,
                                                     slack: isRegular ? 2 : 1)
    return Group {
      if let cut {
        Button {
          withAnimation(.snappy) { plotExpanded = true }
        } label: {
          Text("\(Text(verbatim: cut + "… "))\(Text("MediaItem_PlotMore").fontWeight(.bold))")
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: mediaItem.plot))
        .accessibilityHint(Text("MediaItem_PlotMore_A11y"))
        .accessibilityIdentifier("title.plot.more")
      } else {
        Text(mediaItem.plot)
      }
    }
    .font(isRegular ? .system(size: plotFontSize) : .callout)
    .foregroundStyle(Color.KinoPub.text)
    .lineSpacing(spacing)
    .fixedSize(horizontal: false, vertical: true)
    // About 75–80 characters a line at most: longer lines are hard to read.
    .frame(maxWidth: isRegular ? 600 : 560, alignment: .leading)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { plotWidth = $0 }
    .skeleton(enabled: isSkeleton)
  }
  @State private var plotWidth: CGFloat = 0
  /// The iPad plot's 15 pt, following Dynamic Type.
  @ScaledMetric(relativeTo: .callout) private var plotFontSize: CGFloat = 15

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
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
        Text(verbatim: MediaItemDescriptionCard.caption(for: target) ?? mediaItem.localizedTitle)
          .font(.system(size: 13))
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      PlayerLink(item: target.item, route: AppRoute.player(target.item)) {
        Image(systemName: "play.fill")
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(Color.black)
          .frame(width: 48, height: 48)
          .background(Color.white, in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(MediaItemDescriptionCard.primaryTitle(for: target, spoken: true)))
      .accessibilityIdentifier("mediaItem.resumeBar.play")
    }
    .padding(.leading, 20)
    .padding(.trailing, 8)
    .frame(height: 64)
    .glassEffect(.regular, in: Capsule())
    // A phone on its side: a bar, not a banner across the whole width.
    .frame(maxWidth: 560)
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
    // The page fades to black under the bar, so its text never shows through the glass.
    .background(alignment: .bottom) {
      LinearGradient(colors: [.black.opacity(0), .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
        .frame(height: 150)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mediaItem.resumeBar")
  }
}


/// Where to cut a plot so that «<text>… ещё» fills at most `lines` lines, ending on a whole word.
enum PlotTruncation {
  #if canImport(UIKit)
  typealias Font = UIFont
  #else
  typealias Font = NSFont
  #endif
  /// How many lines show about `characters` characters at this width: between 6 and 12.
  static func lines(forCharacters characters: Int, width: CGFloat, font: Font) -> Int {
    guard width > 0 else { return 6 }
    let sample = "Уинифред осваивается, персонал начинает исчезать" as NSString
    let average = sample.size(withAttributes: [.font: font]).width / CGFloat(sample.length)
    let perLine = max(width / max(average, 1), 1)
    return min(max(Int((CGFloat(characters) / perLine).rounded(.up)), 6), 12)
  }

  /// nil when the whole text fits in `lines` + `slack` lines (so «ещё» never hides just a line or two), or the
  /// width is not known yet.
  static func cut(_ text: String, width: CGFloat, font: Font, lineSpacing: CGFloat, more: String, lines: Int = 3,
                  slack: Int = 0) -> String? {
    guard width > 0 else { return nil }
    let style = NSMutableParagraphStyle()
    style.lineSpacing = lineSpacing
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
    let bold = Font.systemFont(ofSize: font.pointSize, weight: .bold)
    func height(_ string: NSAttributedString) -> CGFloat {
      string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                          options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
    }
    // `count` lines of this font as the text system lays them out.
    func linesHeight(_ count: Int) -> CGFloat {
      height(NSAttributedString(string: Array(repeating: "А", count: count).joined(separator: "\n"), attributes: attributes)) + 1
    }
    let limit = linesHeight(lines)
    if height(NSAttributedString(string: text, attributes: attributes)) <= linesHeight(lines + slack) { return nil }
    let words = text.split(separator: " ", omittingEmptySubsequences: false)
    func fits(_ count: Int) -> Bool {
      let candidate = NSMutableAttributedString(string: words.prefix(count).joined(separator: " ") + "… ", attributes: attributes)
      var boldAttributes = attributes
      boldAttributes[.font] = bold
      candidate.append(NSAttributedString(string: more, attributes: boldAttributes))
      return height(candidate) <= limit
    }
    var low = 1, high = words.count - 1
    guard fits(low) else { return String(words.first ?? "") }
    while low < high {
      let mid = (low + high + 1) / 2
      if fits(mid) { low = mid } else { high = mid - 1 }
    }
    var result = words.prefix(low).joined(separator: " ")
    while let last = result.last, ",.;:—-".contains(last) { result.removeLast() }
    return result
  }
}
