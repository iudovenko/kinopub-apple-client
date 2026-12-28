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

  /// An iPhone and an iPad show the card in parts: what lies on the art, what is read under it, and «···» in the
  /// navigation bar.
  enum Part { case whole, stage, story, menu }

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
  var part: Part = .whole
  @Environment(\.chromeMetrics) private var metrics
  @ScaledMetric(relativeTo: .largeTitle) private var regularTitleSize: CGFloat = 34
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
    switch part {
    case .whole: whole
    case .stage: stage
    case .story: story
    case .menu: moreMenu
    }
  }

  /// On the art: the name in big letters, what it is, what to press; in the middle on a phone, at the left on an iPad.
  private var stage: some View {
    // What the card that opened the page already knew is here at once; the rest comes with the title.
    let known = model.knownItem ?? mediaItem
    let isCentered = metrics.heroIsCentered
    return VStack(alignment: isCentered ? .center : .leading, spacing: 12) {
      VStack(alignment: isCentered ? .center : .leading, spacing: 4) {
        Text(known.localizedTitle)
          .font(.system(size: metrics.homeHeroTitleSize, weight: .heavy))
          .foregroundStyle(.white)
          .lineLimit(4)
          .minimumScaleFactor(0.6)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("mediaItem.title")
        if !known.originalTitle.isEmpty, known.originalTitle != known.localizedTitle {
          Text(known.originalTitle)
            .font(.system(size: metrics.heroTextSize, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .shadow(color: .black.opacity(0.35), radius: 12, y: 2)
      .skeleton(enabled: model.knownItem == nil)
      Text(verbatim: stageMeta(known))
        .font(.system(size: metrics.heroTextSize, weight: .medium))
        .foregroundStyle(.white.opacity(0.85))
        .skeleton(enabled: model.knownItem == nil)
        .accessibilityIdentifier("mediaItem.meta")
      stageMarks
      release
      stageActions
        .padding(.top, 4)
      progressCaption
      noVideoHint
    }
    .multilineTextAlignment(isCentered ? .center : .leading)
    .frame(maxWidth: isCentered ? .infinity : 760, alignment: isCentered ? .center : .leading)
  }

  /// Under the art: running downloads and the plot.
  private var story: some View {
    VStack(alignment: .leading, spacing: 14) {
      downloadStatus
      plot
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// «2019 · 2 сезона · Комедия, Фантастика».
  private func stageMeta(_ item: MediaItem) -> String {
    [item.year > 0 ? "\(item.year)" : nil,
     item.seasonsSummary ?? item.movieRuntime,
     item.genres.prefix(2).compactMap(\.title).joined(separator: ", ")]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  /// «КП 8,0  IMDb 8,5  👍 8,9» and «4K  CC  AC3», on one line when they fit.
  private var stageMarks: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 12) {
        ratings
        likes
        chips
      }
      VStack(alignment: metrics.heroIsCentered ? .center : .leading, spacing: 8) {
        HStack(spacing: 12) {
          ratings
          likes
        }
        chips
      }
    }
    .skeleton(enabled: isSkeleton)
  }

  @ViewBuilder
  private var chips: some View {
    let chips = techChips
    if !chips.isEmpty {
      HStack(spacing: 6) {
        ForEach(chips, id: \.self) { chip(text: $0) }
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("title.techChips")
    }
  }

  /// «Новая серия: среда, 30 декабря · С4 · Э11», once the schedule is known; quiet when there is no date.
  @ViewBuilder
  private var release: some View {
    if let next = model.nextRelease {
      let episode = ReleaseText.episode(next)
      HStack(spacing: 7) {
        Image(systemName: episode == nil ? "calendar" : "calendar.badge.clock")
        Text(verbatim: ReleaseText.headline(next))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        if let episode { Text(verbatim: episode).foregroundStyle(.white.opacity(0.65)).fixedSize() }
      }
      .font(.system(size: 14, weight: .semibold))
      .foregroundStyle(.white.opacity(episode == nil ? 0.65 : 1))
      .padding(.horizontal, episode == nil ? 0 : 12)
      .padding(.vertical, episode == nil ? 0 : 6)
      .background(.white.opacity(episode == nil ? 0 : 0.16), in: Capsule())
      .transition(.opacity)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("title.release")
    }
  }

  @ViewBuilder
  private var noVideoHint: some View {
    if hasNoVideo {
      Text(noVideoHintKey)
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
        .accessibilityIdentifier("title.noVideo.hint")
    }
  }

  private var noVideoHintKey: LocalizedStringKey {
    if metrics.showsArtHeaders { return "WatchLater_NoVideoHint" }
    return mediaItem.seasons?.isEmpty == false ? "MediaItem_NoVideoHint_Series" : "MediaItem_NoVideoHint_Movie"
  }

  private var whole: some View {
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
      noVideoHint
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
      .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.5), lineWidth: 1) }
      .fixedSize()
  }

  /// kino.pub's own score (the share of likes, out of 10), as on the site; none without votes.
  @ViewBuilder
  private var likes: some View {
    if let score = Self.likesScore(mediaItem) {
      HStack(spacing: 3) {
        Image(systemName: "hand.thumbsup.fill")
          .font(.system(size: 12))
          .foregroundStyle(metrics.markTint)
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
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.5), lineWidth: 1) }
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

  /// On the art only «▶ Продолжить» and a round «+»: everything else is in «···» in the navigation bar.
  private var stageActions: some View {
    HStack(spacing: 8) {
      primaryButton(long: layout == .compact ? nil : true, hidesEpisode: layout == .compact)
      MediaItemWatchLaterButton(model: model, side: actionSide)
        .modifier(RoundActions(controlSize: actionControlSize))
    }
    .frame(maxWidth: layout == .compact ? 480 : nil)
  }

  private var secondaryActions: some View { secondaryActions(compactBookmark: false) }

  @ViewBuilder
  private func secondaryActions(compactBookmark: Bool) -> some View {
    bookmarkMenu(compact: compactBookmark)
      .layoutPriority(1)
    Group {
      trailerButton
      if !hasNoVideo { downloadButton }
      moreMenu
    }
    .modifier(RoundActions(controlSize: actionControlSize))
  }

  @ViewBuilder
  private var trailerButton: some View {
    if hasTrailer || isSkeleton {
      PlayerLink(item: mediaItem, watchMode: .trailer) {
        roundLabel("Trailer", systemImage: "play.rectangle")
      }
      .help(Text("Trailer"))
      .accessibilityIdentifier("title.trailer")
      .disabled(isSkeleton)
    }
  }

  @ViewBuilder
  private var downloadButton: some View {
    if PlatformChrome.supportsDownloads {
      Button(action: onDownload) {
        roundLabel(isMovieDownloaded ? "MediaItem_Downloaded" : "Download",
                   systemImage: isMovieDownloaded ? "checkmark.circle" : "arrow.down.to.line")
      }
      .help(Text("Download"))
      .accessibilityIdentifier("title.download")
      .disabled(isSkeleton)
    }
  }

  private func roundLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .labelStyle(.iconOnly)
      .font(.body.weight(.semibold))
      .frame(width: actionSide, height: actionSide)
  }

  /// How the shared action views are drawn here: iPad 40-pt buttons with 15-pt text, phone large controls.
  private var actionStyle: MediaItemActionStyle {
    MediaItemActionStyle(labelFont: layout == .regular ? .system(size: 15, weight: .semibold) : .headline,
                         iconSide: actionSide, controlSize: actionControlSize,
                         fillsWidth: layout == .compact, sizesToFit: layout == .regular)
  }

  /// `long`: the spelled-out episode or the short code; nil (phone, the button fills its row) picks what fits.
  func primaryButton(long: Bool?, hidesEpisode: Bool = false) -> some View {
    MediaItemPrimaryButton(model: model, long: long, style: actionStyle, onPlayFromStart: onPlayFromStart,
                           onPrimaryVisible: onPrimaryVisible, hidesEpisode: hidesEpisode)
  }

  func bookmarkMenu(compact: Bool) -> some View {
    MediaItemBookmarkMenu(model: model, compact: compact, style: actionStyle)
  }

  /// A thin white line and «Чужие берега · осталось 24 мин» under the actions.
  @ViewBuilder
  private var progressCaption: some View {
    let target = model.playbackTarget
    if let caption = Self.caption(for: target) {
      HStack(spacing: 10) {
        if let progress = target?.progress, progress > 0 {
          ProgressView(value: progress)
            .tint(Color.KinoPub.watchProgress)
            .frame(width: part == .stage && layout == .compact ? 60 : 120)
            .accessibilityHidden(true)
        }
        Text(stageEpisode(target).map { "\($0) · \(caption)" } ?? Self.caption(for: target, spoken: true) ?? caption)
          .font(.footnote)
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(2)
      }
    }
  }

  /// «С2 · Э4» for the caption where the button does not name the episode (a phone).
  private func stageEpisode(_ target: PlaybackTarget?) -> String? {
    guard part == .stage, layout == .compact, let target, target.kind != .start else { return nil }
    return target.episodeLabel
  }

  static func primaryTitle(for target: PlaybackTarget?, spoken: Bool = false, long: Bool = false) -> LocalizedStringKey {
    guard let target else { return "Watch" }
    let isLong = spoken || long
    let episodeLabel = isLong ? (target.episodeInlineLabel ?? target.episodeAccessibilityLabel) : target.episodeLabel
    switch target.kind {
    case .start:
      return "Watch"
    case .resume:
      // On screen always the short «Продолжить · С2 · Э4» (one label on every device); VoiceOver gets it spelled out.
      if spoken, let label = target.episodeInlineLabel ?? target.episodeAccessibilityLabel {
        return "MediaItem_ResumeLong \(label)"
      }
      if let label = target.episodeLabel { return "MediaItem_Resume \(label)" }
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
      // Alone under «Смотреть: сезон 1, серия 6» a bare name («Звёздное качество») read as a label of the title;
      // in quotes it is the episode's name.
      if target.kind != .start, !episode.title.isEmpty {
        parts.append(String(localized: "MediaItem_EpisodeNameQuoted \(episode.title)"))
      } else {
        parts.append(Self.title(of: episode))
      }
    }
    if let remaining = target.remaining, remaining >= 60 {
      parts.append(String(format: String(localized: "MediaItem_TimeLeftInline"), Self.minutes(remaining)))
    }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// «···»: on a Mac what has no button of its own, in the bar of an iPhone and an iPad everything but «Смотреть» and «+».
  private var moreMenu: some View {
    Menu {
      if part == .menu {
        Section {
          downloadItem
          if hasTrailer {
            PlayerLink(item: mediaItem, watchMode: .trailer) { Label("Trailer", systemImage: "play.rectangle") }
              .accessibilityIdentifier("title.trailer")
          }
          playFromStartItem
        }
        Section {
          MediaItemFoldersMenu(model: model)
          watchlistItem
          watchedItem
        }
        Section { shareItem }
      } else {
        watchlistItem
        watchedItem
        shareItem
        playFromStartItem
      }
    } label: {
      if part == .menu {
        Label("MediaItem_MoreActions", systemImage: "ellipsis")
      } else {
        roundLabel("MediaItem_MoreActions", systemImage: "ellipsis")
      }
    }
    .menuStyle(.button)
    .help(Text("MediaItem_MoreActions"))
    .accessibilityLabel(Text("MediaItem_MoreActions"))
    .accessibilityIdentifier("title.more")
    .sensoryFeedback(.selection, trigger: model.inWatchlist)
    .sensoryFeedback(.selection, trigger: model.isWatched)
    .disabled(isSkeleton)
  }

  @ViewBuilder
  private var downloadItem: some View {
    if !hasNoVideo, PlatformChrome.supportsDownloads {
      Button(action: onDownload) {
        Label(isMovieDownloaded ? "MediaItem_Downloaded" : "Download",
              systemImage: isMovieDownloaded ? "checkmark.circle" : "arrow.down.to.line")
      }
      .accessibilityIdentifier("title.download")
    }
  }

  @ViewBuilder
  private var watchlistItem: some View {
    if model.supportsWatchlist {
      Toggle(isOn: Binding(get: { model.inWatchlist },
                           set: { _ in model.toggleWatchlist(using: appContext.actionsService) })) {
        // The server's list of followed series, not the «Смотреть позже» folder.
        Label(metrics.showsArtHeaders ? "Watchlist_Follow" : "Watchlist_Add", systemImage: metrics.showsArtHeaders ? "bell" : "eye")
      }
      .accessibilityIdentifier("title.watchlist")
    }
  }

  @ViewBuilder
  private var watchedItem: some View {
    if !model.hasSeasons {
      Toggle(isOn: Binding(get: { model.isWatched },
                           set: { _ in model.toggleWatched(using: appContext.actionsService) })) {
        Label("Mark_Watched", systemImage: "checkmark.circle")
      }
      .accessibilityIdentifier("title.watched")
    }
  }

  @ViewBuilder
  private var shareItem: some View {
    if let url = URL(string: "https://kino.pub/item/view/\(model.mediaItemId)") {
      PlatformShareLink(item: url) {
        Label("MediaItem_Share", systemImage: "square.and.arrow.up")
      }
      .accessibilityIdentifier("title.share")
    }
  }

  @ViewBuilder
  private var playFromStartItem: some View {
    if let target = model.playbackTarget, target.kind == .resume {
      Button {
        onPlayFromStart(target.item)
      } label: {
        Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
      }
    }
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
    .frame(maxWidth: metrics.showsArtHeaders ? 720 : (isRegular ? 600 : 560), alignment: .leading)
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

#Preview {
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


/// The round glass buttons beside «Смотреть».
private struct RoundActions: ViewModifier {
  let controlSize: ControlSize

  func body(content: Content) -> some View {
    content
      .buttonStyle(.glass)
      .buttonBorderShape(.circle)
      .controlSize(controlSize)
      .tint(Color.KinoPub.text)
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .accessibilityShowsLargeContentViewer()
  }
}

/// One running download: episode, progress bar, state and pause / resume.
private struct DownloadProgressRow: View {
  var download: Download<DownloadMeta>
  let showsEpisode: Bool
  @Environment(\.chromeMetrics) private var metrics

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
          .tint(download.state == .paused ? Color.secondary : metrics.markTint)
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
      .foregroundStyle(metrics.markTint)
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
/// "Continue · S2 · E4" one tap away. The whole bar is the button, not just its play circle.
struct MediaItemResumeBar: View {
  /// The bar with the gap under it.
  static let height: CGFloat = barHeight + bottomGap

  let mediaItem: MediaItem
  let target: PlaybackTarget

  var body: some View {
    PlayerLink(item: target.item, start: target.kind == .resume ? .resume : .beginning) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(MediaItemDescriptionCard.primaryTitle(for: target))
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
          Text(verbatim: caption)
            .font(.system(size: 13))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "play.fill")
          .font(.system(size: 18, weight: .bold))
          .foregroundStyle(Color.black)
          .frame(width: 48, height: 48)
          .background(Color.white, in: Circle())
      }
      .padding(.leading, 20)
      .padding(.trailing, 8)
      .frame(height: Self.barHeight)
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(MediaItemDescriptionCard.primaryTitle(for: target, spoken: true)))
    .accessibilityValue(Text(verbatim: caption))
    .accessibilityIdentifier("mediaItem.resumeBar.play")
    .glassEffect(.regular.interactive(), in: Capsule())
    // A phone on its side: a bar, not a banner across the whole width.
    .frame(maxWidth: 560)
    .padding(.horizontal, 16)
    .padding(.bottom, Self.bottomGap)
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

  private static let barHeight: CGFloat = 64
  private static let bottomGap: CGFloat = 4

  private var caption: String { MediaItemDescriptionCard.caption(for: target) ?? mediaItem.localizedTitle }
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
