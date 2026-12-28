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
/// then "Episode 6 · 22 min" and the title. A TV's card (`ChromeMetrics.episodeMarkSize`, docs/specs/tvos-1.3.md §10)
/// carries its marks on the picture, as in the Apple TV app.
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
  /// The title page: the episode to continue, outlined for good (white, like any selection); on a TV's card a white
  /// capsule «Продолжить» (started) or «Далее» instead.
  var isUpNext = false
  /// When it aired (TVmaze, docs/specs/tvos-1.3.md §17): «26 авг.» in the caption; nil says nothing.
  var airDate: Date? = nil

  @Environment(\.chromeMetrics) private var metrics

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

  /// «26 авг.» when the air date is known.
  private var airDateText: String? { airDate.map(ReleaseText.short) }

  /// "52 min · 26 Aug · 24 min left" under the row title.
  private var rowCaption: String {
    [isPlaying ? String(localized: "Player_NowPlaying") : durationText, airDateText, leftText]
      .compactMap { $0 }.joined(separator: " · ")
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
    .overlay(alignment: .topLeading) {
      // The capsule as an element of its own (the card is one element that hides its children): VoiceOver reads it
      // after the card, and the UI tests find it. The button around the card keeps the card's identifier.
      if let badgeKey {
        Color.clear
          .frame(width: 1, height: 1)
          .accessibilityElement()
          .accessibilityLabel(Text(badgeKey))
          .accessibilityIdentifier("episode.badge")
      }
    }
  }

  /// Mockup: thumbnail, «4. Title» over «52 min · 24 min left», then ✓ (green) and ↓ at the trailing edge.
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
            .foregroundStyle(state.inProgress || isPlaying ? Color.KinoPub.accent : Color.KinoPub.subtitle)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 14) {
        if state.isWatched {
          Image(systemName: "checkmark")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color.KinoPub.accent)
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

  @ViewBuilder
  private var card: some View {
    if let markSize = metrics.episodeMarkSize { tvCard(markSize: markSize) } else { touchCard }
  }

  private var touchCard: some View {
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

  // MARK: - A TV's card

  /// «Серия 6 · 26 авг.» over the name (without the number when the name already is «Серия 6»).
  private var cardEyebrow: String? {
    let parts = [episode.title.isEmpty ? nil : numberText, airDateText].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  /// The capsule on the episode to press next; nil on the others.
  private var badgeKey: LocalizedStringKey? {
    guard isUpNext, metrics.episodeMarkSize != nil else { return nil }
    return state.inProgress ? "Hero_Continue" : "Continue_Next"
  }

  /// The picture rises in focus with everything on it; the eyebrow and the name stay below.
  private func tvCard(markSize: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      picture
        // The picture of a watched episode steps back; its mark stays as bright as the others.
        .overlay { if state.isWatched { Color.black.opacity(0.45) } }
        .overlay { cardMarks(size: markSize) }
        .overlay(alignment: .topLeading) { badge }
        .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
        .overlay {
          // Opened to pick another episode: the one to continue is outlined for a moment.
          RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
            .strokeBorder(Color.white, lineWidth: 3)
            .opacity(isHighlighted ? 1 : 0)
        }
        .artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 4) {
        if let cardEyebrow {
          Text(verbatim: cardEyebrow)
            .font(.system(size: metrics.episodeEyebrowSize ?? markSize, weight: .medium))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
        Text(MediaItemDescriptionCard.title(of: episode))
          .font(.system(size: metrics.episodeTitleSize ?? markSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Along the bottom of the picture: «▶ 48 мин», «▶ ━━── осталось 19 мин» or a green ✓ with «48 мин».
  private func cardMarks(size: CGFloat) -> some View {
    ZStack(alignment: .bottomLeading) {
      LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
        .frame(height: 110)
        .frame(maxHeight: .infinity, alignment: .bottom)
      HStack(spacing: 12) {
        Image(systemName: state.isWatched ? "checkmark.circle.fill" : "play.fill")
          .font(.system(size: state.isWatched ? size + 4 : size - 3, weight: .bold))
          .foregroundStyle(state.isWatched ? Color.KinoPub.accent : Color.white)
        if let progress, progress > 0 {
          ProgressLine(progress: progress, height: 6)
            .clipShape(Capsule())
            .frame(maxWidth: 150)
        }
        if let time = leftText ?? durationText {
          Text(verbatim: time)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
        }
      }
      .padding(18)
    }
  }

  /// «Продолжить» / «Далее»: a white capsule with black text in the top left corner of the picture.
  @ViewBuilder
  private var badge: some View {
    if let badgeKey {
      Text(badgeKey)
        .font(.system(size: (metrics.posterMarkHeight ?? 38) * 0.53, weight: .bold))
        .foregroundStyle(.black)
        .padding(.horizontal, 16)
        .frame(height: metrics.posterMarkHeight ?? 38)
        .background(Color.white, in: Capsule())
        .padding(metrics.posterMarkInset)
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

  /// The 16:9 picture alone (a placeholder until it loads).
  private var picture: some View {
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
  }

  private var thumbnail: some View {
    picture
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
        if !isRow {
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
      }
      .clipShape(RoundedRectangle(cornerRadius: isRow ? 8 : 12, style: .continuous))
      .overlay { RoundedRectangle(cornerRadius: isRow ? 8 : 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5) }
      .overlay {
        if !isRow {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.white, lineWidth: 2)
            .opacity(isHighlighted || isUpNext ? 1 : 0)
        }
      }
      // Cards of watched episodes step back a little, like in the TV app; rows carry a ✓ instead.
      .opacity(state.isWatched && !isRow ? 0.75 : 1)
  }

  private func badge(_ systemName: String) -> some View {
    Image(systemName: systemName)
      .font(.title3)
      .symbolRenderingMode(.palette)
      .foregroundStyle(.white, Color.KinoPub.accent)
      .shadow(color: .black.opacity(0.3), radius: 2)
  }
}
