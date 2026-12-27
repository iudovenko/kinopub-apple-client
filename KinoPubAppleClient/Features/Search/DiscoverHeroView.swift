//
//  DiscoverHeroView.swift
//  KinoPubAppleClient
//
//  The full-screen banners on top of a TV's «Обзор»: the new films or series, whichever is chosen, over their wide art,
//  one per screen, turned with the remote. The art runs up under the tabs to the screen's edge and dissolves at the
//  bottom into the page, which takes its colours (`FocusedArt`).
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct DiscoverHeroView: View {
  let type: MediaType
  let content: VideoContentService

  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.focusedArt) private var focusedArt
  @Environment(AuthState.self) private var authState: AuthState
  @State private var fresh: ShelfLoader<[MediaItem]>

  /// The feed's safe area above the banners: the art runs under it.
  private static let rise: CGFloat = 130
  /// The kinds and «Фильтры» on the art.
  private static let tabsRoom: CGFloat = 140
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
    .onChange(of: banners.first?.item.id, initial: true) { focusedArt?.show(banners.first?.artURL) }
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

  private var height: CGFloat { metrics.homeHeroHeight + metrics.screenVerticalInset }

  private func row(_ banners: [Banner]) -> some View {
    HeroPager(pages: banners, height: height, rise: Self.rise, controlsRoom: Self.tabsRoom,
              artURL: { $0.artURL }, onTurn: { focusedArt?.show($0.artURL) }) { banner, focus in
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
        .font(.system(size: 24, weight: .semibold))
        .foregroundStyle(.white.opacity(0.7))
      Text(verbatim: item.localizedTitle)
        .font(.system(size: metrics.homeHeroTitleSize, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(2)
        .minimumScaleFactor(0.6)
      HStack(spacing: 20) {
        Text(verbatim: Self.caption(item))
          .foregroundStyle(.white.opacity(0.85))
          .lineLimit(1)
        TitleRatingsView(TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating), style: .caption, size: 24)
      }
      .font(.system(size: 24, weight: .medium))
      if !item.plot.isEmpty {
        Text(verbatim: item.plot)
          .font(.system(size: 24))
          .foregroundStyle(.white.opacity(0.7))
          .lineLimit(2)
      }
      BannerPill(title: Text(type.kind == .series ? "Hero_AboutSeries" : "Hero_AboutMovie"))
        .padding(.top, 12)
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: 900, alignment: .leading)
    .padding(.leading, screenInset)
    .padding(.bottom, 48)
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
      .modifier(HeroArtFades())
      .overlay(alignment: .bottomLeading) {
        VStack(alignment: .leading, spacing: 16) {
          SkeletonBar(width: 620, height: metrics.homeHeroTitleSize * 0.8)
          SkeletonBar(width: 380, height: 24)
          SkeletonBar(width: 240, height: 66)
        }
        .padding(.leading, screenInset)
        .padding(.bottom, 48)
      }
      .padding(.top, -Self.rise)
      .loadingPlaceholder(title: "Shelf_Fresh", identifier: "discover.hero.loading")
  }
}
