//
//  DiscoverHeroView.swift
//  KinoPubAppleClient
//
//  The full-screen banners on top of «Обзор»: the new films or series, whichever is chosen, over their wide art, one per
//  screen, turned with the remote or a finger. The art runs up under the tabs to the screen's edge and dissolves at
//  the bottom into the page, which takes its colours (`FocusedArt`).
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct DiscoverHeroView: View {
  let type: MediaType
  let content: VideoContentService

  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.pageGeometry) private var page
  @Environment(\.focusedArt) private var focusedArt
  @Environment(AuthState.self) private var authState: AuthState
  @State private var fresh: ShelfLoader<[MediaItem]>

  /// The feed's safe area above the banners: the art runs under it (on an iPhone the feed starts at the very top).
  private var rise: CGFloat { metrics.isFocusDriven ? 130 : 0 }
  /// The kinds and «Фильтры» on a TV's art.
  private var tabsRoom: CGFloat { metrics.isFocusDriven ? 140 : 0 }
  private static let limit = 8

  init(type: MediaType, content: VideoContentService) {
    self.type = type
    self.content = content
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
    // Before the focus reaches a banner the page already has the first one's colours.
    .onChange(of: banners.first?.item.id, initial: true) { focusedArt?.show(banners.first?.art.url) }
  }

  private struct Banner: Identifiable {
    let item: MediaItem
    let art: PageArt
    var id: Int { item.id }

    init?(_ item: MediaItem) {
      guard let art = PageArt(item.posters.wide) else { return nil }
      self.item = item
      self.art = art
    }
  }

  private var isAuthorized: Bool { authState.userState == .authorized }

  /// What came out this year or last goes first: «Новинки» are new on the server, old titles among them.
  private var banners: [Banner] {
    let recent = Calendar.current.component(.year, from: .now) - 1
    let banners = (fresh.value ?? []).compactMap(Banner.init)
    return Array((banners.filter { $0.item.year >= recent } + banners.filter { $0.item.year < recent }).prefix(Self.limit))
  }

  private func load() async {
    guard isAuthorized else { return }
    await ItemsShelfView.load(fresh, shortcut: .fresh, type: type, content: content)
  }

  private var height: CGFloat { metrics.bannerHeight(on: page) + metrics.screenVerticalInset }

  private func row(_ banners: [Banner]) -> some View {
    HeroPager(pages: banners, height: height, rise: rise, controlsRoom: tabsRoom,
              art: { $0.art }, onTurn: { focusedArt?.show($0.art.url) }) { banner, focus in
      NavigationLink(value: AppRoute.details(banner.item)) {
        text(banner)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: metrics.heroIsCentered ? .bottom : .bottomLeading)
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
    let isTouch = !metrics.isFocusDriven
    return VStack(alignment: metrics.heroIsCentered ? .center : .leading, spacing: isTouch ? 8 : 12) {
      Text("Shelf_Fresh")
        .font(.system(size: metrics.heroTextSize, weight: .semibold))
        .foregroundStyle(.white.opacity(0.7))
      Text(verbatim: item.localizedTitle)
        .font(.system(size: metrics.homeHeroTitleSize, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(isTouch ? 3 : 2)
        .minimumScaleFactor(0.6)
        .shadow(color: .black.opacity(isTouch ? 0.35 : 0), radius: 12, y: 2)
      HStack(spacing: 20) {
        Text(verbatim: Self.caption(item))
          .foregroundStyle(.white.opacity(0.85))
          .lineLimit(1)
        if !isTouch {
          TitleRatingsView(TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating), style: .caption, size: 24)
        }
      }
      .font(.system(size: metrics.heroTextSize, weight: .medium))
      if !item.plot.isEmpty {
        Text(verbatim: item.plot)
          .font(.system(size: metrics.heroTextSize))
          .foregroundStyle(.white.opacity(0.7))
          .lineLimit(2)
      }
      BannerPill(title: Text(type.kind == .series ? "Hero_AboutSeries" : "Hero_AboutMovie"))
        .padding(.top, isTouch ? 8 : 12)
    }
    .multilineTextAlignment(metrics.heroIsCentered ? .center : .leading)
    .frame(maxWidth: metrics.heroTextWidth, alignment: metrics.heroIsCentered ? .center : .leading)
    .padding(metrics.heroIsCentered ? .horizontal : .leading, screenInset)
    .padding(.bottom, metrics.heroBottomInset)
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
      .frame(height: height + rise)
      .modifier(HeroArtFades())
      .overlay(alignment: metrics.heroIsCentered ? .bottom : .bottomLeading) {
        VStack(alignment: metrics.heroIsCentered ? .center : .leading, spacing: 16) {
          SkeletonBar(width: metrics.homeHeroTitleSize * 8, height: metrics.homeHeroTitleSize * 0.8)
          SkeletonBar(width: metrics.homeHeroTitleSize * 5, height: metrics.heroTextSize)
          SkeletonBar(width: metrics.heroPillHeight * 3.6, height: metrics.heroPillHeight)
        }
        .padding(.horizontal, screenInset)
        .padding(.bottom, metrics.heroBottomInset)
      }
      .padding(.top, -rise)
      .loadingPlaceholder(title: "Shelf_Fresh", identifier: "discover.hero.loading")
  }
}
