//
//  SeasonItemView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 10.11.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI

public struct SeasonItemView: View {
  
  private var episode: Episode
  
  init(episode: Episode) {
    self.episode = episode
  }
  
  public var body: some View {
    image
      .overlay(alignment: .bottom) {
        title
          .padding(.horizontal, 4)
          .padding(.bottom, 4)
      }
  }
  
  /// 16:9 thumbnail that fills whatever width the grid cell offers.
  var image: some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 9.0, contentMode: .fit)
      .overlay {
        CachedImage(url: URL(string: episode.thumbnail)) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
  }
  
  var title: some View {
    Text(episode.fixedTitle)
      .padding(.vertical, 3)
      .padding(.horizontal, 6)
      .font(.caption.weight(.medium))
      .lineLimit(2)
      // Text on a dark scrim over the thumbnail: white regardless of the appearance.
      .foregroundStyle(.white)
      .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

  }
  
}


/// Episode card of the title page shelf: 16:9 thumbnail with watched / downloaded badges and a progress bar,
/// then "Episode 6 · 22 min" and the title.
struct EpisodeCardView: View {

  let episode: Episode
  let state: WatchState
  let isDownloaded: Bool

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

  /// "Episode 6 · 22 min", or just the duration when the title already is "Episode 6".
  private var captionText: String {
    let number = episode.title.isEmpty ? nil : numberText
    return [number, durationText].compactMap { $0 }.joined(separator: " · ")
  }

  var body: some View {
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
    .contentShape(Rectangle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: [numberText, episode.title.isEmpty ? nil : episode.title, durationText]
      .compactMap { $0 }.joined(separator: ", ")))
    .accessibilityValue(accessibilityValue)
  }

  private var accessibilityValue: Text {
    var parts: [String] = []
    if state.isWatched { parts.append(String(localized: "A11y_Watched")) }
    if let progress { parts.append(progress.formatted(.percent.precision(.fractionLength(0)))) }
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
