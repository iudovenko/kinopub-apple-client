//
//  SeasonView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 4.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct SeasonView: View {
  @StateObject private var model: SeasonModel
  @Environment(\.appContext) private var appContext
  @EnvironmentObject private var errorHandler: ErrorHandler
  /// Local watched state per episode number; seeded from the loaded season and refreshed after each toggle.
  @State private var watchedEpisodes: Set<Int> = []
  @State private var seeded = false
  
  init(model: @autoclosure @escaping () -> SeasonModel) {
    _model = StateObject(wrappedValue: model())
  }
  
  @Environment(\.horizontalSizeClass) private var sizeClass

  var cellSize: Double { sizeClass == .compact ? 150 : 220 }
  
  var body: some View {
    VStack {
      listView
    }
    .navigationTitle(model.season.fixedTitle)
    .background(Color.KinoPub.background)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          toggle(episode: nil)
        } label: {
          Label(allWatched ? "Mark_Season_Unwatched" : "Mark_Season_Watched",
                systemImage: allWatched ? "eye.slash" : "eye")
        }
        .disabled(model.season.mediaId == nil)
      }
    }
    .sensoryFeedback(.selection, trigger: watchedEpisodes)
    .onAppear {
      guard !seeded else { return }
      seeded = true
      watchedEpisodes = Set(model.season.episodes.filter { $0.watching.status == 1 }.map(\.number))
    }
  }

  private var allWatched: Bool {
    !model.season.episodes.isEmpty && model.season.episodes.allSatisfy { watchedEpisodes.contains($0.number) }
  }

  /// Toggles one episode (or the whole season when `episode` is nil). The UI updates right away;
  /// the server state is re-synced afterwards and the change is rolled back if the request fails.
  private func toggle(episode: Episode?) {
    guard let mediaId = model.season.mediaId else { return }
    let seasonNumber = model.season.number
    let previous = watchedEpisodes
    if let episode {
      if watchedEpisodes.contains(episode.number) {
        watchedEpisodes.remove(episode.number)
      } else {
        watchedEpisodes.insert(episode.number)
      }
    } else if allWatched {
      watchedEpisodes.removeAll()
    } else {
      watchedEpisodes = Set(model.season.episodes.map(\.number))
    }
    Task { @MainActor in
      do {
        try await appContext.actionsService.toggleWatching(id: mediaId, video: episode?.number, season: seasonNumber)
      } catch {
        watchedEpisodes = previous
        errorHandler.setError(error)
        return
      }
      if let watch = try? await appContext.actionsService.fetchWatchMark(id: mediaId, video: nil, season: nil),
         let season = watch.item.seasons?.first(where: { $0.number == seasonNumber }) {
        watchedEpisodes = Set(season.episodes.filter { $0.status == 1 }.map(\.number))
      }
    }
  }
  
  var gridLayout: [GridItem] {
    [GridItem(.adaptive(minimum: cellSize), spacing: 16, alignment: .top)]
  }
  
  var listView: some View {
    ScrollView {
      LazyVGrid(columns: gridLayout, content: {
        ForEach(model.season.episodes, id: \.id) { item in
          NavigationLink(value: model.linkProvider.player(for: model.filledEpisode(item))) {
            SeasonItemView(episode: item)
              .overlay(alignment: .topTrailing) {
                if watchedEpisodes.contains(item.number) {
                  Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white, Color.KinoPub.accent)
                    .accessibilityLabel("A11y_Watched")
                    .padding(6)
                }
              }
              .padding(.bottom, 16)
          }
          .contextMenu {
            Button {
              toggle(episode: item)
            } label: {
              Label(watchedEpisodes.contains(item.number) ? "Mark_Unwatched" : "Mark_Watched",
                    systemImage: watchedEpisodes.contains(item.number) ? "eye.slash" : "eye")
            }
          }
#if os(macOS)
          .buttonStyle(PlainButtonStyle())
#endif
        }
      })
      .padding(.horizontal, 16)
    }
  }
}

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
    return NavigationLink(value: model.linkProvider.player(for: episode)) {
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
