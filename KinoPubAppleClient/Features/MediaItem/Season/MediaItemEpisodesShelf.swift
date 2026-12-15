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

/// Episodes of a series right on the title page: glass season tabs, then a horizontal shelf of episode cards
/// (phone) or rows two to a line (iPad).
/// Tap plays the episode (resuming where it was left), long press offers play from start / watched / download.
struct MediaItemEpisodesShelf: View {

  @Bindable var model: MediaItemModel
  @Environment(\.appContext) private var appContext
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  /// Horizontal inset of the page, so the first card lines up with the text while the shelf scrolls edge to edge.
  var horizontalInset: CGFloat
  /// Opened to pick another episode: outline the up-next episode for a moment.
  var highlightUpNext = false
  var onPlayFromStart: (Episode) -> Void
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

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      header
        .padding(.horizontal, horizontalInset)
      if model.sortedSeasons.count > 1 {
        seasonTabs
      }
      if sizeClass == .regular {
        rows
      } else {
        cards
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

  /// Phone: a horizontal shelf of cards that starts at the up-next episode.
  private var cards: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 16) {
          ForEach(episodes) { episode in
            card(episode)
              .id(episode.id)
              .containerRelativeFrame(.horizontal) { length, _ in
                // About 1.35 cards on an upright phone, 2.6 on its side (little height), never tiny or huge.
                min(max((length - horizontalInset) / (verticalSizeClass == .compact ? 2.6 : 1.35) - 16, 220), 380)
              }
          }
        }
        .scrollTargetLayout()
      }
      .contentMargins(.horizontal, horizontalInset, for: .scrollContent)
      .scrollTargetBehavior(.viewAligned)
      .onAppear { scrollToUpNext(proxy, animated: false) }
      .onChange(of: model.selectedSeason) { scrollToUpNext(proxy, animated: true) }
    }
  }

  /// iPad, design A: the season's episodes as rows, two to a line.
  private var rows: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 12) {
      ForEach(episodes) { episode in
        card(episode, isRow: true)
          .id(episode.id)
      }
    }
    .padding(.horizontal, horizontalInset)
  }

  /// Design A: the seasons as glass tabs, the shown one tinted with the accent.
  private var seasonTabs: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(model.sortedSeasons) { season in
            let selected = season.number == model.selectedSeason
            Button {
              model.selectedSeason = season.number
            } label: {
              HStack(spacing: 6) {
                Text("MediaItem_Season \(season.number)")
                if model.isSeasonWatched(season) {
                  Image(systemName: "checkmark").font(.caption.weight(.bold)).accessibilityHidden(true)
                }
              }
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(selected ? Color.black : Color.KinoPub.text)
              .padding(.horizontal, 16)
              .frame(minHeight: 40)
            }
            .buttonStyle(.plain)
            .glassEffect(selected ? .regular.tint(Color.KinoPub.accent).interactive() : .regular.interactive(),
                         in: Capsule())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("mediaItem.seasonTab")
            .id(season.number)
          }
        }
        .padding(.vertical, 2)
      }
      .contentMargins(.horizontal, horizontalInset, for: .scrollContent)
      .scrollClipDisabled()
      .sensoryFeedback(.selection, trigger: model.selectedSeason)
      .onAppear { proxy.scrollTo(model.selectedSeason, anchor: .center) }
    }
  }

  // MARK: - Header

  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text("MediaItem_Episodes")
        .font(.title2.weight(.heavy))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)

      Spacer(minLength: 0)

      if let season {
        let watched = season.episodes.filter { model.episodeStates[EpisodeKey(season: season.number, episode: $0.number)]?.isWatched == true }.count
        if watched > 0 {
          Text("Seasons_WatchedOf \(watched) \(season.episodes.count)")
            .font(.footnote)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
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
            .frame(width: 24, height: 24)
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
  }

  // MARK: - Card

  private func card(_ episode: Episode, isRow: Bool = false) -> some View {
    let state = model.state(of: episode)
    let downloaded = model.isDownloaded(episode: episode)
    return PlayerLink(item: episode, route: AppRoute.player(episode)) {
      EpisodeCardView(episode: episode, state: state, isDownloaded: downloaded, isRow: isRow,
                      isHighlighted: highlighted == episode.id)
    }
    .buttonStyle(.plain)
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
      } else if model.downloadable(for: episode) != nil {
        Button {
          onDownload(episode)
        } label: {
          Label("Download", systemImage: "arrow.down.circle")
        }
      }
    }
  }

  /// Brings the "up next" episode into view when it is in the shown season, otherwise the season start.
  private func scrollToUpNext(_ proxy: ScrollViewProxy, animated: Bool) {
    let target = model.upNext.flatMap { next in episodes.contains(next) ? next.id : nil } ?? episodes.first?.id
    guard let target else { return }
    if animated {
      withAnimation { proxy.scrollTo(target, anchor: .leading) }
    } else {
      proxy.scrollTo(target, anchor: .leading)
    }
  }
}
