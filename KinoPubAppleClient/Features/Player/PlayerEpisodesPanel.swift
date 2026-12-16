//
//  PlayerEpisodesPanel.swift
//  KinoPubAppleClient
//
//  The player's «Episodes» panel: another episode of the show without leaving the player.
//

import SwiftUI
import KinoPubBackend
import KinoPubUI

/// A glass panel at the right edge of the player: the show's title with a link to its page, the seasons as tabs and
/// the season's episodes as rows (watched ticked, the half-watched one with its progress), the playing one marked.
/// A tap plays the episode in the same player.
struct PlayerEpisodesPanel: View {

  @ObservedObject var manager: PlayerManager
  let onClose: () -> Void
  let onOpenShow: () -> Void
  @State private var season: Int?

  private var episodes: [Episode] { manager.catalogEpisodes ?? [] }

  private var seasons: [Int] {
    Array(Set(episodes.compactMap(\.seasonNumber))).sorted()
  }

  private var shownSeason: Int? { season ?? manager.currentEpisodePosition?.season ?? seasons.first }

  private func isCurrent(_ episode: Episode) -> Bool {
    guard let current = manager.currentEpisodePosition else { return false }
    return episode.seasonNumber == current.season && episode.number == current.episode
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      header
      if manager.catalogEpisodes == nil {
        Group {
          if manager.catalogFailed {
            VStack(spacing: 12) {
              Text("Player_Episodes_Failed")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
              Button { manager.loadEpisodesForPanel() } label: {
                Label("Error_Retry", systemImage: "arrow.clockwise")
              }
              .buttonStyle(.bordered)
              .tint(Color.white)
              .accessibilityIdentifier("player.episodes.retry")
            }
          } else {
            ProgressView().controlSize(.large)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        if seasons.count > 1 { seasonTabs }
        list
      }
    }
    .padding(.top, 20)
    .padding(.horizontal, 16)
    .frame(maxHeight: .infinity, alignment: .top)
    // A floating glass card with round corners, as in the mockup (not a sheet stuck to the edge).
    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    .environment(\.colorScheme, .dark)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("player.episodes")
    .task { manager.loadEpisodesForPanel() }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .center, spacing: 12) {
        Text(verbatim: (manager.catalogTitle ?? "").components(separatedBy: " / ")[0])
          .font(.title3.weight(.bold))
          .lineLimit(2)
        Spacer(minLength: 0)
        doneButton
      }
      Button(action: onOpenShow) {
        HStack(spacing: 2) {
          Text("Player_ShowPage")
          Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("player.episodes.showPage")
    }
  }

  private var doneButton: some View {
    Button(action: onClose) {
      Text("Done")
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
    }
    .buttonStyle(.glass)
    .accessibilityIdentifier("player.episodes.done")
  }

  private var seasonTabs: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(seasons, id: \.self) { number in
          let selected = number == shownSeason
          Button { season = number } label: {
            HStack(spacing: 6) {
              Text("MediaItem_Season \(number)")
              if isSeasonWatched(number) {
                Image(systemName: "checkmark").font(.caption.weight(.bold)).accessibilityHidden(true)
              }
            }
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(selected ? Color.black : Color.white)
              .padding(.horizontal, 14)
              .frame(minHeight: 36)
          }
          .buttonStyle(.plain)
          .glassEffect(selected ? .regular.tint(Color.white).interactive() : .regular.interactive(), in: Capsule())
          .accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
      .padding(.vertical, 2)
    }
    .scrollClipDisabled()
  }

  private var list: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 8) {
          ForEach(episodes.filter { $0.seasonNumber == shownSeason }) { episode in
            Button {
              manager.switchToEpisode(episode)
              onClose()
            } label: {
              EpisodeCardView(episode: episode,
                              state: WatchState(status: episode.watching.status, time: TimeInterval(episode.watching.time)),
                              isDownloaded: false,
                              isRow: true,
                              isHighlighted: isCurrent(episode),
                              rowThumbnailWidth: 104,
                              isPlaying: isCurrent(episode))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isCurrent(episode) ? .isSelected : [])
            .id(episode.id)
          }
        }
        .padding(.bottom, 24)
      }
      .scrollIndicators(.hidden)
      .onAppear { scrollToCurrent(proxy) }
      .onChange(of: manager.catalogEpisodes?.count) { scrollToCurrent(proxy) }
    }
  }

  private func isSeasonWatched(_ number: Int) -> Bool {
    let seasonEpisodes = episodes.filter { $0.seasonNumber == number }
    return !seasonEpisodes.isEmpty && seasonEpisodes.allSatisfy {
      WatchState(status: $0.watching.status, time: TimeInterval($0.watching.time)).isWatched
    }
  }

  private func scrollToCurrent(_ proxy: ScrollViewProxy) {
    guard let current = episodes.first(where: isCurrent) else { return }
    proxy.scrollTo(current.id, anchor: .center)
  }
}
