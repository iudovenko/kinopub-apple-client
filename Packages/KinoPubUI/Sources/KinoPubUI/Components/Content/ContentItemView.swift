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
  /// Catalog, Discover, Search: the original title («The Odyssey») under the Russian one, as on kino.watch, when
  /// it differs; the kind otherwise. A status or progress line still wins.
  private let showsOriginalTitle: Bool
  /// «4K» in the poster's top-leading corner (off where «+N» sits there).
  private let showsQuality: Bool
  /// A line of the shelf's own in place of the kind («Далее: С3 · Э8» on «Новые серии»), right under the title.
  private let caption: Text?
  @Environment(\.watchStatus) private var watchStatus
  @Environment(\.chromeMetrics) private var metrics

  public init(mediaItem: MediaItem, showsKind: Bool = true, showsTitle: Bool = true, showsMenu: Bool = true,
              showsStatus: Bool = false, showsOriginalTitle: Bool = false, showsQuality: Bool = true,
              caption: Text? = nil) {
    self.caption = caption
    self.showsStatus = showsStatus
    self.showsOriginalTitle = showsOriginalTitle
    self.showsQuality = showsQuality
    self.mediaItem = mediaItem
    self.showsKind = showsKind
    self.showsTitle = showsTitle
    self.showsMenu = showsMenu
  }

  private var isSkeleton: Bool { mediaItem.skeleton ?? false }
  private var status: WatchStatus? { isSkeleton ? nil : watchStatus(mediaItem.id) }
  /// Kinopoisk and IMDb on the poster (variant A of the ratings mockup); none on a skeleton.
  private var ratings: TitleRatings? { isSkeleton ? nil : TitleRatings(mediaItem) }

  private var hasSubtitle: Bool { showsKind || showsOriginalTitle || caption != nil }

  /// Series progress («сериал · 5 из 10») outranks the original title.
  private var hasSeriesProgress: Bool {
    guard let status, !status.watched, let seen = status.episodesWatched, let total = status.episodesTotal else { return false }
    return seen > 0 && total > 0
  }

  private var shownOriginalTitle: String? {
    guard showsOriginalTitle, !isSkeleton, !hasSeriesProgress else { return nil }
    return ContentItemView.originalTitle(of: mediaItem)
  }

  /// The original title when the item has one apart from the Russian («Одиссея / The Odyssey» → «The Odyssey»).
  public static func originalTitle(of item: MediaItem) -> String? {
    let original = item.originalTitle, local = item.localizedTitle
    guard !original.isEmpty, original.caseInsensitiveCompare(local) != .orderedSame else { return nil }
    return original
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      poster
      if showsTitle {
        // «сериал» right under a one-line title, while every card keeps the height of a two-line one (an invisible
        // copy reserves it), so posters in a row stay the same size.
        ZStack(alignment: .topLeading) {
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "1\n2").font(.system(size: metrics.posterTitleSize, weight: .semibold)).lineLimit(2)
            if hasSubtitle { kind }
          }
          .hidden()
          .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 2) {
            title
            if hasSubtitle { kind }
          }
        }
      }
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .modifier(PosterOnlyLabel(title: showsTitle ? nil : mediaItem.localizedTitle))
    .accessibilityValue(Text.cardValue(status.flatMap(CardStatusOverlay.accessibilityValue), ratings: ratings))
    // The badge is drawn outside the combined element (inside it VoiceOver read «КП 8,1, IMDb 8,4» before the name,
    // hidden or not); placed over the poster's bounds. The value above says the scores.
    .overlayPreferenceValue(PosterBoundsKey.self) { anchor in
      if let anchor, let ratings, !ratings.isEmpty {
        GeometryReader { proxy in
          let rect = proxy[anchor]
          Color.clear
            .frame(width: rect.width, height: rect.height)
            .posterRatings(ratings, liftedForProgress: status?.progress != nil)
            .offset(x: rect.minX, y: rect.minY)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      }
    }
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
      .overlay(alignment: .topLeading) {
        if showsQuality, !isSkeleton, mediaItem.quality >= QualityFilter.uhd.minimumValue { QualityBadge() }
      }
      .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
      .anchorPreference(key: PosterBoundsKey.self, value: .bounds) { $0 }
      .skeleton(enabled: isSkeleton,
                size: CGSize(width: PosterStyle.Size.medium.width, height: PosterStyle.Size.medium.height))
  }

  var title: some View {
    // Soft hyphens: a long word breaks as «Рождествен-ская», not «Рождественск / ая».
    // Only words too long for a line of their own (14+ letters): a shorter one wraps whole («Американская / семейка»).
    Text(verbatim: Hyphenation.soft(mediaItem.localizedTitle, minLength: 14))
      .accessibilityLabel(Text(verbatim: mediaItem.localizedTitle))  // VoiceOver gets the name without soft hyphens
      // No reserved second line: «сериал» sits right under a one-line title (cells are top-aligned in rows).
      .lineLimit(2)
      .multilineTextAlignment(.leading)
      .font(.system(size: metrics.posterTitleSize, weight: .semibold))
      .foregroundStyle(Color.KinoPub.text)
      .skeleton(enabled: isSkeleton)
  }

  /// The kind under the title: «фильм», «сериал»; a series begun but not finished adds «· 5 из 10»
  /// (a movie's progress is the bar on the poster, a finished title the ✓).
  var kind: some View {
    Group {
      if let caption {
        caption
      } else if showsStatus {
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
      } else if let original = shownOriginalTitle {
        Text(verbatim: original)
      } else if !showsKind {
        if hasSeriesProgress, let status, let seen = status.episodesWatched, let total = status.episodesTotal {
          Text("Card_EpisodesOf \(seen) \(total)")
        } else {
          Text(verbatim: " ")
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
    .font(.system(size: metrics.posterSubtitleSize))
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

private struct PosterBoundsKey: PreferenceKey {
  static var defaultValue: Anchor<CGRect>? { nil }
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// «4K» on a poster: dark with a thin light border, never green (green is progress and «watched»).
struct QualityBadge: View {
  var body: some View {
    Text(verbatim: "4K")
      .font(.system(size: 10.5, weight: .heavy))
      .tracking(0.3)
      .foregroundStyle(.white)
      .padding(.horizontal, 6)
      .frame(height: 18)
      .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 1))
      .padding(6)
      .accessibilityHidden(true)
  }
}
