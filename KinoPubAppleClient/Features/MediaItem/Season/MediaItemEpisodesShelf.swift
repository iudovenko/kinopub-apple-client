//
//  MediaItemEpisodesShelf.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 4.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubKit

/// Episodes of a series right on the title page: a header with the seasons as a segmented control, then rows
/// (two to a line on an iPad, one on a phone).
/// Tap plays the episode (resuming where it was left), long press offers play from start / watched / download.
struct MediaItemEpisodesShelf: View {

  @Bindable var model: MediaItemModel
  @Environment(\.appContext) private var appContext
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  /// Horizontal inset of the page, so the first card lines up with the text while the shelf scrolls edge to edge.
  var horizontalInset: CGFloat
  /// Opened to pick another episode: outline the up-next episode for a moment.
  var highlightUpNext = false
  var onPlayFromStart: (Episode) -> Void
  /// «Случайная серия»: plays from the start and the next episodes are random too.
  var onPlayRandom: ((Episode) -> Void)?
  /// Opens the download sheet with this episode preselected.
  var onDownload: (Episode) -> Void

  private var season: Season? {
    model.sortedSeasons.first { $0.number == model.selectedSeason } ?? model.sortedSeasons.first
  }

  /// Episodes of the shown season in order, with season / media ids filled in (the player needs them).
  private var episodes: [Episode] {
    model.orderedEpisodes.filter { $0.seasonNumber == season?.number }
  }

  @State private var highlighted: Episode.ID?
  /// Some card of the card row has focus.
  @State private var cardFocused = false
  /// The card in focus in the card row; coming down into the row it is the episode to continue.
  @FocusState private var focusedCard: Episode.ID?
  /// The season tab in focus.
  @FocusState private var focusedSeason: Int?
  private static let headerAnchor = "mediaItem.episodes.headerAnchor"

  var body: some View {
    ScrollViewReader { proxy in
      VStack(alignment: .leading, spacing: 14) {
        header
          .padding(.horizontal, horizontalInset)
          .id(Self.headerAnchor)
        rows
      }
      // A card row (TV): when focus comes down into it, bring «Серии» into view with it (the system scrolls just
      // enough to show the focused card, which hides the header).
      .onChange(of: cardFocused) { _, focused in
        guard focused else { return }
        withAnimation(.snappy) { proxy.scrollTo(Self.headerAnchor, anchor: UnitPoint(x: 0.5, y: 0.08)) }
      }
    }
    .task {
      guard highlightUpNext, let next = model.upNext else { return }
      // After the page has scrolled to the episodes, so the outline is seen.
      try? await Task.sleep(for: .milliseconds(900))
      withAnimation(.easeIn(duration: 0.2)) { highlighted = next.id }
      try? await Task.sleep(for: .seconds(2))
      withAnimation(.easeOut(duration: 0.6)) { highlighted = nil }
    }
  }

  /// The season's episodes: as rows, two to a line on an iPad and one on a phone; as one row of 16:9 cards where
  /// the metrics say so (a TV).
  @ViewBuilder
  private var rows: some View {
    if let width = metrics.episodeCardWidth {
      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
          ForEach(episodes) { episode in
            card(episode, reportsFocus: true)
              .focused($focusedCard, equals: episode.id)
              .frame(width: width)
              .id(episode.id)
          }
          // Dated episodes still to come (TVmaze), after the last one here.
          ForEach(model.upcomingEpisodes(inSeason: season?.number)) { airing in
            UpcomingEpisodeCard(airing: airing)
              .frame(width: width)
              .id(airing.id)
          }
        }
        .defaultFocus($focusedCard, model.upNext?.id, priority: .userInitiated)
        .scrollTargetLayout()
        .padding(.vertical, metrics.chipFocusRoom)
      }
      // The cards stop at the page's column (its margin), not wherever the focus left them: the first one shown
      // starts under «Серии», never cut at the left.
      .contentMargins(.horizontal, horizontalInset, for: .scrollContent)
      .scrollTargetBehavior(.viewAligned)
      .scrollIndicators(.never)
      .shelfScrollClip()
      .focusGroup()
    } else {
      rowsList
    }
  }

  private var rowsList: some View {
    let columns = sizeClass == .regular
      ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
      : [GridItem(.flexible())]
    return LazyVGrid(columns: columns, spacing: 10) {
      ForEach(episodes) { episode in
        card(episode)
          .id(episode.id)
      }
      ForEach(model.upcomingEpisodes(inSeason: season?.number)) { airing in
        UpcomingEpisodeRow(airing: airing)
          .id(airing.id)
      }
    }
    .padding(.horizontal, horizontalInset)
  }

  /// The seasons as a segmented control: the shown one is a white pill with black text. Buttons, not a
  /// `Picker`, so each segment keeps its id and «selected» trait.
  private var seasonPicker: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: 2) {
          ForEach(model.sortedSeasons) { season in
            let selected = season.number == model.selectedSeason
            Button {
              pickSeason(season.number)
            } label: {
              HStack(spacing: 4) {
                Text("MediaItem_Season \(season.number)")
                if model.isSeasonWatched(season) {
                  Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(selected ? 1 : 0.7)
                    .accessibilityHidden(true)
                }
              }
              .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
              .padding(.horizontal, metrics.chipPadding ?? 14)
              .frame(minHeight: metrics.chipHeight ?? 32)
              .chipSelection(selected)
              .contentShape(Capsule())
              // A TV: the season the focus rests on shows, as the system's top tabs.
              .selectsOnFocus(isSelected: selected) { pickSeason(season.number) }
            }
            .chipButtonStyle()
            .focused($focusedSeason, equals: season.number)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("mediaItem.seasonTab")
            .id(season.number)
          }
        }
        .padding(3)
        .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
      }
      .scrollIndicators(.never)
      .shelfScrollClip()
      .fixedSize(horizontal: model.sortedSeasons.count <= 4, vertical: false)
      .sensoryFeedback(.selection, trigger: model.selectedSeason)
      .onAppear { proxy.scrollTo(model.selectedSeason, anchor: .center) }
      // Coming in from the episodes (or the header) the remote lands on the shown season, so it switches nothing.
      .onChange(of: focusedSeason) { old, new in
        if old == nil, let new, new != model.selectedSeason { focusedSeason = model.selectedSeason }
      }
    }
  }

  private func pickSeason(_ number: Int) {
    withAnimation(.snappy) { model.selectedSeason = number }
  }

  // MARK: - Header

  /// «Серии [Сезон 1 ✓ | Сезон 2] … Просмотрено 3 из 8 · скачано 2 ···» on one line; on a phone (or with many
  /// seasons) the seasons go under it.
  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center, spacing: 14) {
        title
        if model.sortedSeasons.count > 1 { seasonPicker }
        Spacer(minLength: 12)
        stats
        randomButton
        seasonMenu
      }
      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .center, spacing: 12) {
          title
          Spacer(minLength: 8)
          stats
          randomButton
          seasonMenu
        }
        if model.sortedSeasons.count > 1 { seasonPicker.fixedSize(horizontal: false, vertical: true) }
      }
    }
  }

  private var title: some View {
    Text("MediaItem_Episodes")
      .font(metrics.sectionTitleSize.map { .system(size: $0, weight: .heavy) } ?? .title2.weight(.heavy))
      .foregroundStyle(Color.KinoPub.text)
      .lineLimit(1)
      .fixedSize()
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("mediaItem.episodes.header")
  }

  @ViewBuilder
  private var stats: some View {
    if let season {
      let watched = season.episodes.filter { model.episodeStates[EpisodeKey(season: season.number, episode: $0.number)]?.isWatched == true }.count
      let downloaded = episodes.filter { model.isDownloaded(episode: $0) }.count
      let parts = [watched > 0 ? String(localized: "Seasons_WatchedOf \(watched) \(season.episodes.count)") : nil,
                   downloaded > 0 ? String(localized: "MediaItem_DownloadedInline \(downloaded)") : nil].compactMap { $0 }
      if !parts.isEmpty {
        Text(verbatim: parts.joined(separator: " · "))
          .font(.footnote)
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
      }
    }
  }

  /// «Случайная серия»: any episode of the show from the start (not one of the last ten picks). Just a button.
  @ViewBuilder
  private var randomButton: some View {
    let all = model.orderedEpisodes
    if all.count > 1 {
      Button {
        guard let id = RandomEpisodePicker().pick(from: all.map(\.id), showId: model.mediaItem.id),
              let episode = all.first(where: { $0.id == id }) else { return }
        (onPlayRandom ?? onPlayFromStart)(episode)
      } label: {
        Label("MediaItem_RandomEpisode", systemImage: "dice")
          .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
          .labelStyle(RandomLabelStyle(compact: sizeClass == .compact))
          .padding(.horizontal, metrics.chipPadding ?? (sizeClass == .compact ? 10 : 14))
          .frame(height: metrics.chipHeight ?? 36)
          .chipGlass()
          .contentShape(Capsule())
      }
      // A TV: the capsule itself turns white and grows a little, no platter over «Просмотрено» and «⋯» beside it.
      .chipButtonStyle()
      .fixedSize()
      .accessibilityIdentifier("title.randomEpisode")
    }
  }

  @ViewBuilder
  private var seasonMenu: some View {
    if let season {
      Menu {
        Button {
          model.toggleWatched(season: season, using: appContext.actionsService)
        } label: {
          Label(model.isSeasonWatched(season) ? "Mark_Season_Unwatched" : "Mark_Season_Watched",
                systemImage: model.isSeasonWatched(season) ? "eye.slash" : "eye")
        }
      } label: {
        Image(systemName: "ellipsis")
          .font(.body.weight(.semibold))
          .frame(width: 20, height: 20)
          .contentShape(Circle())
      }
      .menuStyle(.button)
      .buttonStyle(.glass)
      .buttonBorderShape(.circle)
      .tint(Color.KinoPub.text)
      .accessibilityLabel(Text("MediaItem_SeasonActions"))
      .accessibilityIdentifier("mediaItem.seasonMenu")
    }
  }

  // MARK: - Card

  private func card(_ episode: Episode, reportsFocus: Bool = false) -> some View {
    let state = model.state(of: episode)
    let downloaded = model.isDownloaded(episode: episode)
    // A card plays from 0:00 and offers the saved position; only «Продолжить» resumes on its own.
    return PlayerLink(item: episode, start: .beginning) {
      FocusReporter(isOn: reportsFocus, focused: $cardFocused) {
      EpisodeCardView(episode: episode, state: state, isDownloaded: downloaded, isRow: metrics.episodeCardWidth == nil,
                      isHighlighted: highlighted == episode.id,
                      // A TV's card says «Далее» on an episode not started yet as well.
                      isUpNext: (state.inProgress || metrics.episodeMarkSize != nil) && model.upNext?.id == episode.id,
                      airDate: model.airDate(of: episode))
      }
    }
    .cardButtonStyle()
    // The card's own, not joined with its «Продолжить» capsule's.
    .accessibilityIdentifier("episode.card")
    .contextMenu {
      Button {
        onPlayFromStart(episode)
      } label: {
        Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
      }
      Button {
        model.toggleWatched(episode: episode, using: appContext.actionsService)
      } label: {
        Label(state.isWatched ? "Mark_Unwatched" : "Mark_Watched",
              systemImage: state.isWatched ? "eye.slash" : "eye")
      }
      if downloaded {
        Label("MediaItem_Downloaded", systemImage: "checkmark.circle")
      } else if PlatformChrome.supportsDownloads, model.downloadable(for: episode) != nil {
        Button {
          onDownload(episode)
        } label: {
          Label("Download", systemImage: "arrow.down.circle")
        }
      }
    }
  }
}


/// The dice with «Случайная серия» on an iPad; the dice alone on a phone, where the header is narrow.
private struct RandomLabelStyle: LabelStyle {
  let compact: Bool
  func makeBody(configuration: LabelStyleConfiguration) -> some View {
    HStack(spacing: 7) {
      configuration.icon
      if !compact { configuration.title }
    }
  }
}

/// Tells whether the button around it has focus (a TV); does nothing when off.
private struct FocusReporter<Content: View>: View {
  let isOn: Bool
  @Binding var focused: Bool
  @ViewBuilder let content: Content
  @Environment(\.isFocused) private var isFocused

  var body: some View {
    content.onChange(of: isFocused) { _, now in
      guard isOn else { return }
      focused = now
    }
  }
}
