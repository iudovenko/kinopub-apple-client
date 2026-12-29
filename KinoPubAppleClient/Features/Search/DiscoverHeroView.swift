//
//  DiscoverHeroView.swift
//  KinoPubAppleClient
//
//  The full-screen banners on top of a TV's «Обзор» (docs/specs/tvos-1.3.md §6): the new films or series, whichever
//  is chosen, over their wide art, one per screen, turned with the remote (`HeroPager`). The kinds and «Фильтры» lie
//  on the art above the banner's text; a press opens the title. It does not take the focus when the tab opens.
//  The «Новинки» shelf right under it leaves out the titles on the banners (`BannerPicks`), so none shows twice.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct DiscoverHeroView: View {
  let type: MediaType
  let content: VideoContentService

  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(AuthState.self) private var authState: AuthState
  @State private var fresh: ShelfLoader<[MediaItem]>

  /// The tab bar's safe area above the feed: the art runs up under it to the screen's edge.
  private static let rise: CGFloat = 200
  /// The kinds and «Фильтры» on the art, above the banner's text.
  private static let kindsRoom: CGFloat = 110
  private static let limit = 8

  init(type: MediaType, content: VideoContentService) {
    self.type = type
    self.content = content
    // «Новинки» of the kind: the same list (and snapshot) as the shelf below.
    _fresh = State(wrappedValue: ItemsShelfView.loader(shortcut: .fresh, type: type))
  }

  var body: some View {
    let banners = banners
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: isAuthorized) { await load() }
      if !banners.isEmpty {
        row(banners)
          .transition(.opacity)
      } else if fresh.value == nil && !fresh.failed {
        skeleton
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: 0.25), value: banners.isEmpty)
  }

  private struct Banner: Identifiable {
    let item: MediaItem
    let artURL: URL
    var id: Int { item.id }

    init?(_ item: MediaItem) {
      guard let wide = item.posters.wide, !wide.isEmpty, let url = URL(string: wide) else { return nil }
      self.item = item
      self.artURL = url
    }
  }

  private var isAuthorized: Bool { authState.userState == .authorized }

  private var banners: [Banner] {
    Self.picks(fresh.value ?? []).compactMap(Banner.init)
  }

  /// The titles of «Новинки» on the banners: with wide art, what came out this year or last first, at most 8, and the
  /// shelf below keeps at least 4 (`BannerPicks`). The shelf leaves these out.
  static func picks(_ items: [MediaItem]) -> [MediaItem] {
    let recent = Calendar.current.component(.year, from: .now) - 1
    return BannerPicks.pick(items, hasWideArt: { Banner($0) != nil }, isRecent: { $0.year >= recent }, limit: limit)
  }

  private func load() async {
    guard isAuthorized else { return }
    await ItemsShelfView.load(fresh, shortcut: .fresh, type: type, content: content)
  }

  private var height: CGFloat { metrics.homeHeroHeight + metrics.screenVerticalInset }

  private func row(_ banners: [Banner]) -> some View {
    HeroPager(pages: banners, height: height, rise: Self.rise, controlsRoom: Self.kindsRoom,
              artURL: { $0.artURL }) { banner, focus in
      NavigationLink(value: AppRoute.details(banner.item)) {
        text(banner)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
          .contentShape(Rectangle())
      }
      .focused(focus, equals: HeroTarget(page: banner.id))
      .accessibilityIdentifier("discover.hero.banner")
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("discover.hero")
  }

  private func text(_ banner: Banner) -> some View {
    let item = banner.item
    return VStack(alignment: .leading, spacing: 12) {
      Text("Shelf_Fresh")
        .font(.callout.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
      Text(verbatim: item.localizedTitle)
        .font(.system(size: metrics.homeHeroTitleSize, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      HStack(spacing: 20) {
        Text(verbatim: Self.caption(item))
          .foregroundStyle(.white.opacity(0.85))
          .lineLimit(1)
        TitleRatingsView(TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating), style: .caption, size: 24)
      }
      .font(.system(size: 24, weight: .medium))
      BannerPill(title: Text(type == .serial ? "Hero_AboutSeries" : "Hero_AboutMovie"))
        .padding(.top, 12)
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: 900, alignment: .leading)
    .padding(.leading, screenInset)
    .padding(.bottom, 44)
  }

  /// «2024 · Драма, Триллер».
  private static func caption(_ item: MediaItem) -> String {
    let year = item.year > 0 ? String(item.year) : nil
    let genres = item.genres.prefix(2).compactMap(\.title).joined(separator: ", ")
    return [year, genres].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
  }

  /// Blank art under the same fades and bars in place of the text; nothing in it takes the focus.
  private var skeleton: some View {
    Color.KinoPub.skeleton
      .frame(height: height + Self.rise)
      .modifier(HeroArtFades(rise: Self.rise))
      .overlay(alignment: .bottomLeading) {
        VStack(alignment: .leading, spacing: 16) {
          SkeletonBar(width: 620, height: metrics.homeHeroTitleSize * 0.8)
          SkeletonBar(width: 380, height: 24)
          SkeletonBar(width: 240, height: 66)
        }
        .padding(.leading, screenInset)
        .padding(.bottom, 44)
      }
      .padding(.top, -Self.rise)
      .loadingPlaceholder(title: "Shelf_Fresh", identifier: "discover.hero.loading")
  }
}
