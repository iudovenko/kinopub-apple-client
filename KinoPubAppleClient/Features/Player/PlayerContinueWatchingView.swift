//
//  PlayerContinueWatchingView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 13.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubKit

/// Glass card offered during the last seconds of an episode that has a successor.
struct PlayerNextEpisodeCard: View {

  var offer: NextEpisodeOffer
  /// A phone on its side: one-line title and tighter padding, so it fits above AVKit's ▶.
  var compact = false
  var onWatchNow: () -> Void
  var onCancel: () -> Void

  var body: some View {
    HStack(alignment: .center, spacing: 16) {
      if offer.autoplay {
        countdownRing
      }
      VStack(alignment: .leading, spacing: 4) {
        Text("Player_NextEpisodeTitle \(episodeTitle)")
          .font(.headline)
          .lineLimit(compact ? 1 : 2)
        if let season = offer.season {
          Text("Player_SeasonEpisode \(season) \(offer.episode)")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        HStack(spacing: 10) {
          Button(action: onWatchNow) {
            Text(offer.autoplay ? "Player_WatchNow" : "Player_NextEpisode")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Color.black)
              .padding(.horizontal, 6)
          }
          .buttonStyle(.glassProminent)
          .tint(Color.white)
          Button(action: onCancel) {
            Text("Player_Cancel")
              .font(.subheadline.weight(.semibold))
              .padding(.horizontal, 6)
          }
          .buttonStyle(.glass)
        }
        .padding(.top, 6)
      }
    }
    .foregroundStyle(.white)
    .padding(compact ? 12 : 16)
    .frame(maxWidth: compact ? 340 : 420, alignment: .leading)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .accessibilityElement(children: .contain)
  }

  private var episodeTitle: String {
    offer.title.isEmpty ? String(localized: "Player_EpisodeNumber \(offer.episode)") : offer.title
  }

  private var countdownRing: some View {
    ZStack {
      Circle()
        .stroke(.white.opacity(0.25), lineWidth: 4)
      Circle()
        .trim(from: 0, to: offer.progress)
        .stroke(Color.KinoPub.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .animation(.linear(duration: 0.5), value: offer.progress)
      Text(offer.secondsLeft, format: .number)
        .font(.headline)
        .monospacedDigit()
        .contentTransition(.numericText(countsDown: true))
    }
    .frame(width: 52, height: 52)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Player_NextIn \(offer.secondsLeft)"))
  }
}

/// Glass card shown when playback reached the end and nothing follows: the last frame and the native controls stay.
struct PlayerEndCard: View {

  var isEpisode: Bool
  /// Shown as "Next episode" when the show continues (the countdown card was cancelled).
  var onNextEpisode: (() -> Void)?
  var onReplay: () -> Void
  var onClose: () -> Void

  @AccessibilityFocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(isEpisode ? "Player_EpisodeEnded" : "Player_PlaybackEnded")
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($focused)
      HStack(spacing: 10) {
        if let onNextEpisode {
          Button(action: onNextEpisode) {
            Label("Player_NextEpisode", systemImage: "forward.end.fill")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Color.black)
              .padding(.horizontal, 6)
          }
          .buttonStyle(.glassProminent)
          .tint(Color.white)
          Button(action: onReplay) {
            Label("Player_WatchAgain", systemImage: "arrow.counterclockwise")
              .labelStyle(.iconOnly)
              .font(.subheadline.weight(.semibold))
          }
          .buttonStyle(.glass)
        } else {
          Button(action: onReplay) {
            Label("Player_WatchAgain", systemImage: "arrow.counterclockwise")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Color.black)
              .padding(.horizontal, 6)
          }
          .buttonStyle(.glassProminent)
          .tint(Color.white)
        }
        Button(action: onClose) {
          Text("Player_Close")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 6)
        }
        .buttonStyle(.glass)
      }
    }
    .foregroundStyle(.white)
    .padding(16)
    .frame(maxWidth: 420, alignment: .leading)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .accessibilityElement(children: .contain)
    .onAppear { focused = true }
  }
}

/// «Продолжить с 28:20» for a few seconds after a start from the beginning (an episode card, «Случайная серия», the
/// next episode): jumps to where the episode was left. A TV shows the same offer in its transport bar.
struct PlayerResumeOfferCard: View {
  var position: TimeInterval
  var onResume: () -> Void
  var onDismiss: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Button(action: onResume) {
        Label("Player_ResumeFrom \(MediaItemDescriptionCard.clock(position))", systemImage: "play.fill")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.black)
          .padding(.horizontal, 6)
      }
      .buttonStyle(.glassProminent)
      .tint(Color.white)
      .accessibilityIdentifier("player.resumeOffer")
      Button(action: onDismiss) {
        Label("Player_Close", systemImage: "xmark")
          .labelStyle(.iconOnly)
          .font(.subheadline.weight(.semibold))
      }
      .buttonStyle(.glass)
      .accessibilityIdentifier("player.resumeOffer.dismiss")
    }
  }
}

/// DEBUG only, for UI tests: the «Продолжить с X» offer is up (a TV draws it in AVKit's transport bar, which UI tests
/// cannot see). One point, no room taken.
struct ResumeOfferMarker: View {
  let offer: TimeInterval?

  var body: some View {
    #if DEBUG
    if let offer {
      Color.clear.frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("player.resumeOffer.state")
        .accessibilityLabel(MediaItemDescriptionCard.clock(offer))
    }
    #endif
  }
}

/// DEBUG only, for UI tests: the last seconds of an episode offer the next one (a TV shows «Следующая серия» as a
/// contextual action of AVKit's transport bar, which UI tests cannot see); the label is the seconds left. One point.
struct NextEpisodeOfferMarker: View {
  let offer: NextEpisodeOffer?

  var body: some View {
    #if DEBUG
    if let offer {
      Color.clear.frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("player.nextOffer.state")
        .accessibilityLabel(Text(verbatim: "\(offer.secondsLeft)"))
    }
    #endif
  }
}

/// DEBUG only, for UI tests: which episode plays («2-5»; AVKit's own title on a TV is out of their reach), and as its
/// value whether it has ended. One point, no room taken.
struct PlayingEpisodeMarker: View {
  let position: EpisodePosition?
  var ended = false

  var body: some View {
    #if DEBUG
    if let position {
      Color.clear.frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("player.episode.state")
        .accessibilityLabel(Text(verbatim: "\(position.season)-\(position.episode)"))
        .accessibilityValue(Text(verbatim: ended ? "ended" : "playing"))
    }
    #endif
  }
}
