//
//  EpisodeCardView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 10.11.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI

/// Episode card of the title page shelf: 16:9 thumbnail with watched / downloaded badges and a progress bar,
/// then "Episode 6 · 22 min" and the title.
struct EpisodeCardView: View {

  let episode: Episode
  let state: WatchState
  let isDownloaded: Bool
  /// iPad, design A: a row ("4. Title" over "52 min · 24 min left", thumbnail on the left) instead of a card.
  var isRow = false
  /// Outlined with the accent: the episode to continue, when the page was opened to pick another one.
  var isHighlighted = false
  /// Row thumbnail width (the player's «Episodes» panel is narrower than the title page).
  var rowThumbnailWidth: CGFloat = 140
  /// The player's panel: this episode is the one playing.
  var isPlaying = false

  private var progress: Double? {
    guard state.inProgress else { return nil }
    return MediaItemModel.progress(time: state.time, duration: episode.duration)
  }

  private var numberText: String {
    String(format: String(localized: "MediaItem_EpisodeNumber"), episode.number)
  }

  private var durationText: String? {
    guard episode.duration >= 60 else { return nil }
    return String(format: String(localized: "MediaItem_Minutes"), Int((Double(episode.duration) / 60).rounded()))
  }

  /// "24 min left" while the episode is half-watched (a minute or more to go).
  private var leftText: String? {
    guard state.inProgress, let remaining = MediaItemModel.remaining(time: state.time, duration: episode.duration),
          remaining >= 60 else { return nil }
    return String(format: String(localized: "MediaItem_TimeLeftInline"), MediaItemDescriptionCard.minutes(remaining))
  }

  /// "Episode 6 · 22 min · 24 min left", or without the number when the title already is "Episode 6".
  private var captionText: String {
    let number = episode.title.isEmpty ? nil : numberText
    return [number, durationText, leftText].compactMap { $0 }.joined(separator: " · ")
  }

  /// "52 min · 24 min left" under the row title.
  private var rowCaption: String {
    [isPlaying ? String(localized: "Player_NowPlaying") : durationText, leftText].compactMap { $0 }.joined(separator: " · ")
  }

  var body: some View {
    Group {
      if isRow { row } else { card }
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: [numberText, episode.title.isEmpty ? nil : episode.title, durationText]
      .compactMap { $0 }.joined(separator: ", ")))
    .accessibilityValue(accessibilityValue)
    .accessibilityIdentifier("episode.card")
  }

  private var row: some View {
    HStack(alignment: .center, spacing: 14) {
      thumbnail.frame(width: rowThumbnailWidth)
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: episode.title.isEmpty ? MediaItemDescriptionCard.title(of: episode)
                                             : "\(episode.number). \(episode.title)")
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        if !rowCaption.isEmpty {
          Text(rowCaption)
            .font(.subheadline)
            .foregroundStyle(state.inProgress || isPlaying ? Color.KinoPub.accent : Color.KinoPub.subtitle)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .background(Color.KinoPub.skeleton.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .strokeBorder(Color.KinoPub.accent, lineWidth: 2)
        .opacity(isHighlighted ? 1 : 0)
    }
  }

  private var card: some View {
    VStack(alignment: .leading, spacing: 6) {
      thumbnail
      VStack(alignment: .leading, spacing: 2) {
        if !captionText.isEmpty {
          Text(captionText)
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
        Text(MediaItemDescriptionCard.title(of: episode))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.leading)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var accessibilityValue: Text {
    var parts: [String] = []
    if state.isWatched { parts.append(String(localized: "A11y_Watched")) }
    if let progress { parts.append(progress.formatted(.percent.precision(.fractionLength(0)))) }
    if let leftText { parts.append(leftText) }
    if isDownloaded { parts.append(String(localized: "MediaItem_Downloaded")) }
    return Text(verbatim: parts.joined(separator: ", "))
  }

  private var thumbnail: some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 9.0, contentMode: .fit)
      .overlay {
        CachedImage(url: URL(string: episode.thumbnail), transaction: Transaction(animation: .easeIn(duration: 0.2))) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            Image(systemName: "play.rectangle")
              .font(.title2)
              .foregroundStyle(Color.KinoPub.subtitle)
          }
        }
      }
      .overlay(alignment: .bottom) {
        if let progress, progress > 0 {
          // Scrim keeps the bar readable over bright thumbnails.
          ZStack(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
              .frame(height: 36)
            ProgressView(value: progress)
              .tint(Color.KinoPub.accent)
              .padding(.horizontal, 8)
              .padding(.bottom, 7)
          }
        }
      }
      .overlay(alignment: .topTrailing) {
        HStack(spacing: 6) {
          if isDownloaded {
            badge("arrow.down.circle.fill")
          }
          if state.isWatched {
            badge("checkmark.circle.fill")
          }
        }
        .padding(6)
      }
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
      .overlay {
        if !isRow {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.KinoPub.accent, lineWidth: 2)
            .opacity(isHighlighted ? 1 : 0)
        }
      }
      // Watched episodes step back a little, like in the TV app.
      .opacity(state.isWatched ? 0.75 : 1)
  }

  private func badge(_ systemName: String) -> some View {
    Image(systemName: systemName)
      .font(.title3)
      .symbolRenderingMode(.palette)
      .foregroundStyle(.white, Color.KinoPub.accent)
      .shadow(color: .black.opacity(0.3), radius: 2)
  }
}
