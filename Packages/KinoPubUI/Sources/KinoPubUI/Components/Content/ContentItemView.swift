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
  /// «фильм» / «сериал» under the title: on mixed shelves, not in a catalog of one kind.
  private let showsKind: Bool
  /// Only the poster (the title page's «Похожее»): the name is still read by VoiceOver.
  private let showsTitle: Bool
  /// Off where the card has its own long-press menu (a nested menu would win and hide the card's actions).
  private let showsMenu: Bool
  /// Bookmarks: where you are («5 из 10», «просмотрен», «не начат») instead of the kind, as in the mockup.
  private let showsStatus: Bool
  @Environment(\.watchStatus) private var watchStatus

  public init(mediaItem: MediaItem, showsKind: Bool = true, showsTitle: Bool = true, showsMenu: Bool = true,
              showsStatus: Bool = false) {
    self.showsStatus = showsStatus
    self.mediaItem = mediaItem
    self.showsKind = showsKind
    self.showsTitle = showsTitle
    self.showsMenu = showsMenu
  }

  private var isSkeleton: Bool { mediaItem.skeleton ?? false }
  private var status: WatchStatus? { isSkeleton ? nil : watchStatus(mediaItem.id) }

  public var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      poster
      if showsTitle {
        VStack(alignment: .leading, spacing: 2) {
          title
          if showsKind { kind }
        }
      }
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .modifier(PosterOnlyLabel(title: showsTitle ? nil : mediaItem.title))
    .accessibilityValue(status.flatMap(CardStatusOverlay.accessibilityValue) ?? Text(""))
    .posterContextMenu(for: mediaItem, isEnabled: !isSkeleton && showsMenu)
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
      .overlay {
        if let status { CardStatusOverlay(status: status) }
      }
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .skeleton(enabled: isSkeleton,
                size: CGSize(width: PosterStyle.Size.medium.width, height: PosterStyle.Size.medium.height))
  }

  var title: some View {
    // Soft hyphens: a long word breaks as «Рождествен-ская», not «Рождественск / ая».
    Text(verbatim: Hyphenation.soft(mediaItem.localizedTitle, minLength: 10))
      .accessibilityLabel(Text(verbatim: mediaItem.localizedTitle))  // VoiceOver gets the name without soft hyphens
      .lineLimit(2, reservesSpace: true)
      .multilineTextAlignment(.leading)
      .font(.system(size: 14, weight: .semibold))
      .foregroundStyle(Color.KinoPub.text)
      .skeleton(enabled: isSkeleton)
  }

  /// The kind under the title: «фильм», «сериал»; a series begun but not finished adds «· 5 из 10»
  /// (a movie's progress is the bar on the poster, a finished title the ✓).
  var kind: some View {
    Group {
      if showsStatus {
        // Nothing known on the device: the title has not been started.
        let status = status ?? WatchStatus()
        if status.watched {
          Text("Card_Watched")
        } else if let seen = status.episodesWatched, let total = status.episodesTotal, seen > 0, total > 0 {
          Text("Card_EpisodesOf \(seen) \(total)")
        } else if (status.progress ?? 0) > 0 {
          Text("Card_Started")
        } else {
          Text("Card_NotStarted")
        }
      } else if let type = MediaType(rawValue: mediaItem.type) {
        if let status, !status.watched, let seen = status.episodesWatched, let total = status.episodesTotal,
           seen > 0, total > 0 {
          Text("\(Text(type.singularTitle)) · \(Text("Card_EpisodesOf \(seen) \(total)"))")
        } else {
          Text(type.singularTitle)
        }
      } else {
        Text(verbatim: " ")
      }
    }
    .lineLimit(1)
    .font(.system(size: 13))
    .foregroundStyle(Color.KinoPub.subtitle)
    .skeleton(enabled: isSkeleton)
  }
}

#Preview {
  ContentItemView(mediaItem: MediaItem.mock(skeleton: true))
    .frame(width: 160)
    .padding()
}

/// Gives a poster without its caption the title as its VoiceOver label (a captioned card is read from its text).
private struct PosterOnlyLabel: ViewModifier {
  let title: String?
  func body(content: Content) -> some View {
    if let title { content.accessibilityLabel(Text(verbatim: title)) } else { content }
  }
}
