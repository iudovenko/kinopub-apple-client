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
  /// A white capsule in the poster's top-leading corner («+3» on «Новые серии»), in place of «4K». Part of the
  /// poster, so it rises with it in a TV's focus.
  private let cornerBadge: Text?
  @Environment(\.watchStatus) private var watchStatus
  @Environment(\.chromeMetrics) private var metrics
  /// The card's button has a TV's focus: the caption under the lifted artwork lights up.
  @Environment(\.isFocused) private var isFocused

  public init(mediaItem: MediaItem, showsKind: Bool = true, showsTitle: Bool = true, showsMenu: Bool = true,
              showsStatus: Bool = false, showsOriginalTitle: Bool = false, showsQuality: Bool = true,
              caption: Text? = nil, cornerBadge: Text? = nil) {
    self.caption = caption
    self.cornerBadge = cornerBadge
    self.showsStatus = showsStatus
    self.showsOriginalTitle = showsOriginalTitle
    self.showsQuality = showsQuality
    self.mediaItem = mediaItem
    self.showsKind = showsKind
    self.showsTitle = showsTitle
    self.showsMenu = showsMenu
  }

  private var isSkeleton: Bool { mediaItem.skeleton ?? false }
  private var status: WatchStatus? { isSkeleton ? nil : watchStatus.status(for: mediaItem.id) }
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
    // A TV page with the focused title's art behind it (`FocusedArt`); nothing elsewhere.
    .showsArtInFocus(isSkeleton ? nil : URL(string: mediaItem.posters.medium))
    .accessibilityElement(children: .combine)
    .modifier(PosterOnlyLabel(title: showsTitle ? nil : mediaItem.localizedTitle))
    // A lifted artwork carries its badges inside the element, and the combined label would start with «4K, КП 8,1»:
    // the label is said in words instead, name first.
    .modifier(SpokenLabel(label: metrics.liftsArtwork && showsTitle && !isSkeleton ? spokenLabel : nil))
    .accessibilityValue(Text.cardValue(status.flatMap(CardStatusOverlay.accessibilityValue), ratings: ratings))
    // The badge is drawn outside the combined element (inside it VoiceOver read «КП 8,1, IMDb 8,4» before the name,
    // hidden or not); placed over the poster's bounds. The value above says the scores. A TV draws it inside the
    // poster (see `poster`): there it must rise with the artwork.
    .overlayPreferenceValue(PosterBoundsKey.self) { anchor in
      if !metrics.liftsArtwork, let anchor, let ratings, !ratings.isEmpty {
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
      .overlay {
        if metrics.liftsArtwork, let ratings, !ratings.isEmpty {
          Color.clear.posterRatings(ratings, liftedForProgress: status?.progress != nil)
        }
      }
      .overlay(alignment: .topLeading) {
        if let cornerBadge {
          cornerBadge
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.white, in: Capsule())
            .foregroundStyle(.black)
            .padding(6)
        } else if showsQuality, !isSkeleton, mediaItem.quality >= QualityFilter.uhd.minimumValue { QualityBadge() }
      }
      .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
      .anchorPreference(key: PosterBoundsKey.self, value: .bounds) { $0 }
      .skeleton(enabled: isSkeleton,
                size: CGSize(width: 165, height: 250))
      .artworkLift(cornerRadius: metrics.posterCornerRadius)
  }

  /// «Одиссея, фильм»: the name, then the line under it.
  private var spokenLabel: Text {
    let name = Text(verbatim: mediaItem.localizedTitle)
    guard hasSubtitle, let line = kindText else { return name }
    return name + Text(verbatim: ", ") + line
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
    (kindText ?? Text(verbatim: " "))
      .lineLimit(1)
      .font(.system(size: metrics.posterSubtitleSize))
      .foregroundStyle(metrics.liftsArtwork && isFocused ? Color.KinoPub.text : Color.KinoPub.subtitle)
      .skeleton(enabled: isSkeleton)
  }

  /// nil: an empty line (it keeps the card's height).
  private var kindText: Text? {
    if let caption {
      return caption
    } else if showsStatus {
      // Nothing known on the device: the title has not been started.
      let status = status ?? WatchStatus()
      if status.watched {
        return Text("Card_Watched")
      } else if let seen = status.episodesWatched, let total = status.episodesTotal, seen > 0, total > 0 {
        return Text("Card_EpisodesOf \(seen) \(total)")
      } else if (status.progress ?? 0) > 0 {
        return Text("Card_Started")
      } else {
        return Text("Card_NotStarted")
      }
    } else if let original = shownOriginalTitle {
      return Text(verbatim: original)
    } else if !showsKind {
      if hasSeriesProgress, let status, let seen = status.episodesWatched, let total = status.episodesTotal {
        return Text("Card_EpisodesOf \(seen) \(total)")
      } else {
        return nil
      }
    } else if let type = MediaType(rawValue: mediaItem.type) {
      if let status, !status.watched, let seen = status.episodesWatched, let total = status.episodesTotal,
         seen > 0, total > 0 {
        return Text("\(Text(type.singularTitle)) · \(Text("Card_EpisodesOf \(seen) \(total)"))")
      } else {
        return Text(type.singularTitle)
      }
    } else {
      return nil
    }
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

/// The card's label said in words (a TV's lifted card, see `body`).
private struct SpokenLabel: ViewModifier {
  let label: Text?
  func body(content: Content) -> some View {
    if let label { content.accessibilityLabel(label) } else { content }
  }
}

private struct PosterBoundsKey: PreferenceKey {
  static var defaultValue: Anchor<CGRect>? { nil }
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// «4K» on a poster: dark with a thin light border, never green (green is progress and «watched»). A TV's is bigger
/// (`posterMarkHeight`, the text 0.58 of it); nil keeps the 18 pt mark.
struct QualityBadge: View {
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let height = metrics.posterMarkHeight ?? 18
    let shape = RoundedRectangle(cornerRadius: height / 3, style: .continuous)
    Text(verbatim: "4K")
      .font(.system(size: metrics.posterMarkHeight.map { $0 * 0.58 } ?? 10.5, weight: .heavy))
      .tracking(0.3)
      .foregroundStyle(.white)
      .padding(.horizontal, height / 3)
      .frame(height: height)
      .background(.black.opacity(0.62), in: shape)
      .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
      .padding(metrics.posterMarkInset)
      .accessibilityHidden(true)
  }
}
