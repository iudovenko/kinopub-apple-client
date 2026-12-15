//
//  ContentItemView.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend

public struct ContentItemView: View {

  private var mediaItem: MediaItem
  @Environment(\.watchStatus) private var watchStatus

  public init(mediaItem: MediaItem) {
    self.mediaItem = mediaItem
  }

  private var isSkeleton: Bool { mediaItem.skeleton ?? false }
  private var status: WatchStatus? { isSkeleton ? nil : watchStatus(mediaItem.id) }

  public var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      poster
      VStack(alignment: .leading, spacing: 2) {
        title
        subtitle
      }
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityValue(status.flatMap(CardStatusOverlay.accessibilityValue) ?? Text(""))
    .posterContextMenu(for: mediaItem, isEnabled: !isSkeleton)
  }

  /// Poster fills the grid cell width and keeps the 2:3 cover ratio on every device.
  var poster: some View {
    Color.KinoPub.skeleton
      .aspectRatio(2.0 / 3.0, contentMode: .fit)
      .overlay {
        CachedImage(url: URL(string: mediaItem.posters.medium), transaction: Transaction(animation: .easeIn(duration: 0.25))) { phase in
          switch phase {
          case .success(let image):
            image.resizable().scaledToFill()
          case .failure:
            Image(systemName: "film")
              .font(.largeTitle)
              .foregroundStyle(.secondary)
          default:
            Color.clear
          }
        }
      }
      .overlay(alignment: .bottomLeading) {
        if !isSkeleton {
          ContentItemRatingView(imdbScore: mediaItem.imdbRating,
                                kinopoiskScore: mediaItem.kinopoiskRating)
            .padding(8)
            .padding(.bottom, status?.progress == nil ? 0 : 4)
        }
      }
      .overlay {
        if let status { CardStatusOverlay(status: status) }
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
      )
      .skeleton(enabled: isSkeleton,
                size: CGSize(width: PosterStyle.Size.medium.width, height: PosterStyle.Size.medium.height))
  }

  var title: some View {
    Text(mediaItem.localizedTitle)
      .lineLimit(1)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Color.KinoPub.text)
      .skeleton(enabled: isSkeleton)
  }

  /// Design C: the second line says where you are with the title in words ("Watched", "5 of 10 episodes watched",
  /// "Watched 40%"); without marks the original title when it differs, else the year.
  var subtitle: some View {
    subtitleText
      // The status already reaches VoiceOver as the card's value: do not read it twice.
      .accessibilityHidden(showsStatusLine)
      .lineLimit(1)
      .font(.caption)
      .foregroundStyle(Color.KinoPub.subtitle)
      .skeleton(enabled: isSkeleton)
  }

  private var showsStatusLine: Bool {
    guard let status else { return false }
    return status.watched || status.episodesTotal != nil || status.progress != nil
  }

  private var subtitleText: Text {
    if let status {
      if status.watched { return Text("Card_Status_Watched") }
      if let watched = status.episodesWatched, let total = status.episodesTotal {
        return Text("Card_Status_EpisodesLine \(watched) \(total)")
      }
      if let progress = status.progress { return Text("Card_Status_Progress \(Int((progress * 100).rounded()))") }
    }
    if mediaItem.originalTitle != mediaItem.localizedTitle { return Text(mediaItem.originalTitle) }
    return Text(mediaItem.year > 0 ? String(mediaItem.year) : " ")
  }

}

#Preview {
  ContentItemView(mediaItem: MediaItem.mock(skeleton: true))
    .frame(width: 160)
    .padding()
}
