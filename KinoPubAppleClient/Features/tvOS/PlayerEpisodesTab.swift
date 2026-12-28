//
//  PlayerEpisodesTab.swift
//  KinoPubAppleClient
//
//  «Серии» under the video of the Apple TV player (Down on the remote), beside the system's info card
//  (docs/specs/tvos-1.3.md §15): the show's episodes in one row of the title page's cards, the focus on the one playing.
//  Picking one switches to it and closes the panel.
//

#if os(tvOS)
import SwiftUI
import KinoPubBackend
import KinoPubUI

struct PlayerEpisodesTab: View {
  @ObservedObject var manager: PlayerManager
  /// After an episode was picked.
  let onPick: () -> Void
  @Environment(\.chromeMetrics) private var metrics
  @FocusState private var focused: Int?
  @State private var scrolledTo: Int?

  var body: some View {
    Group {
      if let episodes = manager.catalogEpisodes {
        row(episodes)
      } else if manager.catalogFailed {
        Button { manager.loadEpisodesForPanel() } label: { Label("Error_Retry", systemImage: "arrow.clockwise") }
          .accessibilityIdentifier("player.episodesTab.retry")
      } else {
        ProgressView()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .environment(\.colorScheme, .dark)
    .accessibilityIdentifier("player.episodesTab")
  }

  private func row(_ episodes: [Episode]) -> some View {
    ScrollView(.horizontal) {
      LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
        ForEach(episodes) { episode in
          Button {
            manager.switchToEpisode(episode)
            onPick()
          } label: {
            // The one playing is outlined, as the episode to continue on the title page.
            EpisodeCardView(episode: episode,
                            state: WatchState(status: episode.watching.status, time: TimeInterval(episode.watching.time)),
                            isDownloaded: false,
                            isHighlighted: isPlaying(episode),
                            isPlaying: isPlaying(episode))
          }
          .cardButtonStyle()
          .frame(width: metrics.playerEpisodeCardWidth)
          .focused($focused, equals: episode.id)
          .id(episode.id)
          .accessibilityIdentifier("player.episodesTab.card")
        }
      }
      .scrollTargetLayout()
      .padding(.vertical, metrics.cardFocusRoom)
    }
    // No margin of its own: the panel already keeps the TV's safe area, where its tabs begin.
    .scrollIndicators(.never)
    .scrollClipDisabled()
    // Opens on the episode playing (the panel is built before it shows, so a one-off scroll would be lost).
    .scrollPosition(id: $scrolledTo, anchor: .center)
    .focusSection()
    .onAppear { scrolledTo = playingID(in: episodes) }
    .onChange(of: manager.currentEpisodePosition) { scrolledTo = playingID(in: episodes) }
    // Coming down from the tab's title AVKit hands the focus to the first card it sees: on to the one playing.
    .onChange(of: focused) { old, new in
      guard old == nil, new != nil, let current = playingID(in: episodes), new != current else { return }
      focused = current
    }
  }

  private func playingID(in episodes: [Episode]) -> Int? { episodes.first(where: isPlaying)?.id }

  private func isPlaying(_ episode: Episode) -> Bool {
    guard let current = manager.currentEpisodePosition else { return false }
    return episode.seasonNumber == current.season && episode.number == current.episode
  }
}
#endif
