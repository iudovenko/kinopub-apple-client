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
  var rowThumbnailWidth: CGFloat = 112
  /// The player's panel: this episode is the one playing.
  var isPlaying = false
  /// The title page: the episode to continue, outlined for good (white, like any selection).
  var isUpNext = false
  /// When it aired, on a card.
  var airDate: Date?
  /// Named on a card where nothing around says the season (the player).
  var season: Int?

  @Environment(\.chromeMetrics) private var metrics
  private var isTV: Bool { metrics.isFocusDriven }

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

  /// «Серия 6 · 26 авг.» over the title on a card, or the date alone when the title already is «Серия 6».
  private var cardEyebrow: String {
    [season.map { EpisodeLabel.full(season: $0, episode: episode.number) } ?? (episode.title.isEmpty ? nil : numberText),
     airDate.map(ReleaseText.short)].compactMap { $0 }.joined(separator: " · ")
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

  /// Mockup: thumbnail, «4. Title» over «52 min · 24 min left», then ✓ and ↓ at the trailing edge.
  private var row: some View {
    HStack(alignment: .center, spacing: 12) {
      thumbnail.frame(width: rowThumbnailWidth)
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: episode.title.isEmpty ? MediaItemDescriptionCard.title(of: episode)
                                             : "\(episode.number). \(episode.title)")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        if !rowCaption.isEmpty {
          Text(rowCaption)
            .font(.footnote)
            .foregroundStyle(state.inProgress || isPlaying ? Color.KinoPub.watchProgress : Color.KinoPub.subtitle)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 14) {
        if state.isWatched {
          Image(systemName: "checkmark")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color.KinoPub.text)
        }
        if isDownloaded {
          Image(systemName: "arrow.down.to.line")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      .padding(.trailing, 6)
      .accessibilityHidden(true)
    }
    .padding(8)
    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .strokeBorder(Color.white, lineWidth: isHighlighted ? 2.5 : 1.5)
        .opacity(isHighlighted || isUpNext ? 1 : 0)
    }
  }

  private var card: some View {
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      thumbnail.artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 4) {
        if !cardEyebrow.isEmpty {
          Text(verbatim: cardEyebrow)
            .font(.system(size: metrics.cardTextSize, weight: .medium))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
        Text(MediaItemDescriptionCard.title(of: episode))
          .font(.system(size: metrics.cardTitleSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// On a card's picture, as in the Apple TV app: «▶ 48 мин», «▶ ━━── осталось 19 мин» or «✓ 48 мин» along the bottom, and
  /// a white capsule on the episode to press next.
  @ViewBuilder
  private var cardMarks: some View {
    LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
      .frame(height: metrics.cardMarkSize * 5.24)
      .frame(maxHeight: .infinity, alignment: .bottom)
    HStack(spacing: isTV ? 12 : 7) {
      Image(systemName: state.isWatched ? "checkmark.circle.fill" : "play.fill")
        .font(.system(size: isTV ? (state.isWatched ? 24 : 18) : (state.isWatched ? 15 : 12), weight: .bold))
      if let progress, progress > 0 {
        ProgressLine(progress: progress, height: isTV ? 6 : 4)
          .clipShape(Capsule())
          .frame(maxWidth: isTV ? 150 : 90)
      }
      if let time = leftText ?? durationText {
        Text(verbatim: time)
          .font(.system(size: metrics.cardMarkSize, weight: .semibold))
          .lineLimit(1)
          .fixedSize()
      }
      if !isTV, isDownloaded {
        Spacer(minLength: 0)
        Image(systemName: "arrow.down.to.line")
          .font(.system(size: metrics.cardMarkSize, weight: .bold))
      }
    }
    .foregroundStyle(.white)
    .padding(isTV ? 18 : 11)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    if isUpNext || isPlaying {
      Text(isPlaying ? "Player_NowPlaying" : (state.inProgress ? "Hero_Continue" : "Continue_Next"))
        .font(.system(size: isTV ? 20 : 12, weight: .bold))
        .foregroundStyle(.black)
        .padding(.horizontal, isTV ? 16 : 10)
        .frame(height: isTV ? 38 : 24)
        .background(Color.white, in: Capsule())
        .padding(metrics.posterMarkInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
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
        if isRow, let progress, progress > 0 {
          // Scrim keeps the bar readable over bright thumbnails.
          ZStack(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
              .frame(height: 36)
            ProgressView(value: progress)
              .tint(Color.KinoPub.watchProgress)
              .padding(.horizontal, 8)
              .padding(.bottom, 7)
          }
        }
      }
      // The picture of a watched episode steps back; its mark and the frame stay as bright as the others.
      .overlay { if !isRow, state.isWatched { Color.black.opacity(0.45) } }
      .overlay { if !isRow { cardMarks } }
      .clipShape(RoundedRectangle(cornerRadius: isRow ? 8 : metrics.posterCornerRadius, style: .continuous))
      .overlay {
        // The page was opened to pick this one (a TV shows it with the focus).
        if !isRow, !isTV, isHighlighted {
          RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous).strokeBorder(.white, lineWidth: 2.5)
        }
      }
      .overlay { RoundedRectangle(cornerRadius: isRow ? 8 : metrics.posterCornerRadius, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5) }
  }
}
