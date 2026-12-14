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

/// Episodes of a series right on the title page: season picker + a horizontal shelf of episode cards.
/// Tap plays the episode (resuming where it was left), long press offers play from start / watched / download.
struct MediaItemEpisodesShelf: View {

  @ObservedObject var model: MediaItemModel
  @Environment(\.appContext) private var appContext
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// Horizontal inset of the page, so the first card lines up with the text while the shelf scrolls edge to edge.
  var horizontalInset: CGFloat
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

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      header
        .padding(.horizontal, horizontalInset)
      ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(alignment: .top, spacing: 16) {
            ForEach(episodes) { episode in
              card(episode)
                .id(episode.id)
                .containerRelativeFrame(.horizontal) { length, _ in
                  // About 1.3 cards on a phone, 3.3 on an iPad, never tiny or huge.
                  let visible: CGFloat = sizeClass == .compact ? 1.35 : 3.3
                  return min(max((length - horizontalInset) / visible - 16, 220), 380)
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
  }

  // MARK: - Header

  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Menu {
        if model.sortedSeasons.count > 1 {
          Picker(selection: $model.selectedSeason) {
            ForEach(model.sortedSeasons) { season in
              Text("MediaItem_Season \(season.number)").tag(season.number)
            }
          } label: {
            Text("MediaItem_Season \(model.selectedSeason)")
          }
          .pickerStyle(.inline)
        }
        if let season {
          Section {
            Button {
              model.toggleWatched(season: season, using: appContext.actionsService)
            } label: {
              Label(model.isSeasonWatched(season) ? "Mark_Season_Unwatched" : "Mark_Season_Watched",
                    systemImage: model.isSeasonWatched(season) ? "eye.slash" : "eye")
            }
          }
        }
      } label: {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Group {
            if model.sortedSeasons.count > 1 {
              Text("MediaItem_Season \(season?.number ?? 1)")
            } else {
              Text("MediaItem_Episodes")
            }
          }
          .font(.title2.weight(.bold))
          Image(systemName: "chevron.down")
            .font(.subheadline.weight(.bold))
            .accessibilityHidden(true)
        }
        .foregroundStyle(Color.KinoPub.text)
        .contentShape(Rectangle())
      }
      .menuStyle(.button)
      .buttonStyle(.plain)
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
      }
    }
  }

  // MARK: - Card

  private func card(_ episode: Episode) -> some View {
    let state = model.state(of: episode)
    let downloaded = model.isDownloaded(episode: episode)
    return PlayerLink(item: episode, route: model.linkProvider.player(for: episode)) {
      EpisodeCardView(episode: episode, state: state, isDownloaded: downloaded)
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
