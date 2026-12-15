//
//  PlayerContinueWatchingView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 13.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI

/// Non-blocking glass capsule shown after playback resumed from the saved position: tap to start over.
struct PlayerStartOverCapsule: View {

  var resumedFrom: TimeInterval
  var onStartOver: () -> Void

  var body: some View {
    Button(action: onStartOver) {
      HStack(spacing: 10) {
        Image(systemName: "gobackward")
          .font(.subheadline.weight(.semibold))
        Text("Player_StartOver")
          .font(.subheadline.weight(.semibold))
        Text("Player_ResumedAt \(Self.format(resumedFrom))")
          .font(.footnote)
          .foregroundStyle(.secondary)
          .monospacedDigit()
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .foregroundStyle(.white)
    .glassEffect(.regular.interactive(), in: .capsule)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Player_StartOver"))
    .accessibilityValue(Text("Player_ResumedAt \(Self.format(resumedFrom))"))
    .accessibilityHint(Text("Player_StartOver_Hint"))
    .accessibilityAddTraits(.isButton)
  }

  static func format(_ interval: TimeInterval) -> String {
    let seconds = max(0, interval.isFinite ? interval : 0)
    return Duration.seconds(seconds).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
  }
}

/// Glass card offered during the last seconds of an episode that has a successor.
struct PlayerNextEpisodeCard: View {

  var offer: NextEpisodeOffer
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
          .lineLimit(2)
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
          .tint(Color.KinoPub.accent)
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
    .padding(16)
    .frame(maxWidth: 420, alignment: .leading)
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
          .tint(Color.KinoPub.accent)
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
          .tint(Color.KinoPub.accent)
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
