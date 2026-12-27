//
//  PlayerEpisodesTab.swift
//  KinoPubAppleClient
//
//  «Серии» under the video of the Apple TV player (Down on the remote), beside the system's info card: the show's
//  episodes in one row, on the one playing.
//

import SwiftUI
import KinoPubBackend
import KinoPubUI

struct PlayerEpisodesTab: View {
  static let height: CGFloat = 380

  @ObservedObject var manager: PlayerManager
  /// After an episode was picked.
  let onPick: () -> Void
  @Environment(\.chromeMetrics) private var metrics
  @FocusState private var focused: Int?

  var body: some View {
    Group {
      if let episodes = manager.catalogEpisodes {
        row(episodes)
      } else if manager.catalogFailed {
        Button { manager.loadEpisodesForPanel() } label: { Label("Error_Retry", systemImage: "arrow.clockwise") }
      } else {
        ProgressView()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .environment(\.colorScheme, .dark)
  }

  private func row(_ episodes: [Episode]) -> some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
          ForEach(episodes) { episode in
            Button {
              manager.switchToEpisode(episode)
              onPick()
            } label: {
              EpisodeCardView(episode: episode,
                              state: WatchState(status: episode.watching.status, time: TimeInterval(episode.watching.time)),
                              isDownloaded: false,
                              isPlaying: isPlaying(episode),
                              season: episode.seasonNumber)
            }
            .cardButtonStyle()
            .frame(width: 340)
            .focused($focused, equals: episode.id)
            .id(episode.id)
          }
        }
        .padding(.vertical, metrics.cardFocusRoom)
      }
      // No margin of its own: the panel already keeps the TV's safe area, where its tabs begin.
      .scrollIndicators(.never)
      .scrollClipDisabled()
      .defaultFocus($focused, episodes.first(where: isPlaying)?.id)
      .onAppear { show(episodes, proxy) }
      .onChange(of: manager.currentEpisodePosition) { show(episodes, proxy) }
    }
  }

  private func show(_ episodes: [Episode], _ proxy: ScrollViewProxy) {
    guard let current = episodes.first(where: isPlaying) else { return }
    proxy.scrollTo(current.id, anchor: .center)
  }

  private func isPlaying(_ episode: Episode) -> Bool {
    guard let current = manager.currentEpisodePosition else { return false }
    return episode.seasonNumber == current.season && episode.number == current.episode
  }
}
