//
//  MainHeroView.swift
//  KinoPubAppleClient
//
//  Apple TV Home's hero (docs/specs/tvos.md §1.2, tvos-1.3.md §3): up to 8 titles being watched, each a full-screen
//  banner over its art that fades to the left and down, turned with the remote (`HeroPager`). The latest is first,
//  with «Продолжить» in focus on launch and «О сериале» beside it; right of that the next banner. A long press opens
//  the title's menu. Nothing to continue: «Сейчас смотрят» titles with «Смотреть».
//  Reuses the Continue item's caption, ratings and progress line; opening goes through `NavigationState.play`.
//

#if os(tvOS)
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MainHeroView: View {
  let continueModel: ContinueWatchingModel
  @Environment(\.appContext) private var appContext
  @Environment(NavigationState.self) private var navigationState
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  /// The title being opened.
  @State private var openingId: Int?
  /// «Сейчас смотрят» from the snapshot the shelf below keeps: the hero when nothing is being watched.
  @State private var hot = ShelfLoader<[MediaItem]>(snapshot: .init(name: "discover.\(MediaShortcut.hot.rawValue)",
                                                                     maxAge: 7 * 24 * 3600),
                                                     freshFor: 6 * 3600)

  /// The feed's top padding plus the tab bar's safe area above the hero.
  private static let riseUnderTabs: CGFloat = 260
  /// Under the last button: the page dots sit 14 pt above the hero's bottom edge.
  private static let buttonsBottom: CGFloat = 44

  /// One page of the hero: a title being watched, or one of «Сейчас смотрят».
  private struct Subject: Identifiable {
    let page: HeroPages.Page<ContinueItem, MediaItem>

    var id: Int {
      switch page {
      case .resume(let item): item.id
      case .hot(let item): item.id
      }
    }
  }

  private var pages: [Subject] {
    HeroPages.make(resume: continueModel.items, hot: hot.value ?? [], hasWideArt: { $0.posters.wide?.isEmpty == false },
                   resumePending: continueModel.isFirstLoadPending)
      .map(Subject.init)
  }

  var body: some View {
    let pages = pages
    VStack(spacing: 0) {
      if !pages.isEmpty {
        HeroPager(pages: pages, height: metrics.homeHeroHeight, rise: Self.riseUnderTabs, takesFocus: true,
                  artURL: artURL) { banner($0, focus: $1) }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("main.hero")
      } else if isPending {
        skeleton
      }
    }
    .animation(.easeOut(duration: 0.25), value: isPending)
    .task(id: continueModel.items.isEmpty) {
      // Only when there is nothing to continue; the shelf below loads the same list, so normally from its snapshot.
      guard continueModel.items.isEmpty, hot.value == nil else { return }
      let content = appContext.contentService
      await hot.load(label: "hero.hot") {
        async let movies = try? await content.fetchShelf(shortcut: .hot, type: .movie).items
        async let series = try? await content.fetchShelf(shortcut: .hot, type: .serial).items
        let lists = [await movies, await series]
        guard lists.contains(where: { $0 != nil }) else { throw URLError(.cannotConnectToHost) }
        return ShelfMerge.interleave(lists.map { $0 ?? [] }, id: \.id, limit: 20)
      }
    }
  }

  /// Nothing to show yet, and either list may still bring something: the hero's skeleton holds its place.
  private var isPending: Bool {
    pages.isEmpty && (continueModel.isFirstLoadPending || (hot.value == nil && !hot.failed))
  }

  /// The hero's shape while it loads: blank art under the same fades, bars for the eyebrow, title and caption, and
  /// two blank buttons. Nothing in it is focusable (the focus stays in the tab bar until the real hero takes it).
  private var skeleton: some View {
    ZStack(alignment: .bottomLeading) {
      Color.KinoPub.skeleton
        .frame(height: metrics.homeHeroHeight + Self.riseUnderTabs)
        .frame(maxWidth: .infinity)
        .modifier(HeroArtFades())
      VStack(alignment: .leading, spacing: 12) {
        SkeletonBar(width: 200, height: 24)
        SkeletonBar(width: 560, height: metrics.homeHeroTitleSize * 0.8)
        SkeletonBar(width: 380, height: 24)
        HStack(spacing: 24) {
          SkeletonBar(width: 300, height: 66)
          SkeletonBar(width: 220, height: 66)
        }
        .padding(.top, 12)
      }
      .padding(.leading, screenInset)
      .padding(.bottom, Self.buttonsBottom)
    }
    .frame(height: metrics.homeHeroHeight, alignment: .bottom)
    .frame(maxWidth: .infinity)
    .loadingPlaceholder(title: "Hero_ContinueWatching", identifier: "main.hero.loading")
    .transition(.opacity)
  }

  private func artURL(_ subject: Subject) -> URL? {
    switch subject.page {
    case .resume(let item):
      URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")
    case .hot(let item):
      URL(string: item.posters.wide ?? item.posters.big)
    }
  }

  /// The text over the art, then the buttons: the main one, and «О сериале» reaching to the page's edge, so the
  /// next banner's main button is right beside it for the remote.
  private func banner(_ subject: Subject, focus: FocusState<HeroTarget<Int>?>.Binding) -> some View {
    let page = pageRoute(subject)
    return VStack(alignment: .leading, spacing: 24) {
      text(subject)
      HStack(spacing: 24) {
        mainButton(subject, isLast: page == nil)
          .focused(focus, equals: HeroTarget(page: subject.id))
        if let page {
          Button { navigationState.mainRoutes.append(page) } label: {
            lastPill(BannerPill(title: Text(isSeries(subject) ? "Hero_AboutSeries" : "Hero_AboutMovie")))
          }
          .focused(focus, equals: HeroTarget(page: subject.id, isSecond: true))
          .accessibilityIdentifier("main.hero.about")
        }
      }
      .disabled(openingId != nil)
    }
    .padding(.leading, screenInset)
    .padding(.bottom, Self.buttonsBottom)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }

  @ViewBuilder
  private func mainButton(_ subject: Subject, isLast: Bool) -> some View {
    let isBusy = openingId == subject.id
    switch subject.page {
    case .resume(let item):
      let pill = BannerPill(title: Text(verbatim: primaryTitle(item)), systemImage: "play.fill", isBusy: isBusy)
      Button { play(item) } label: { if isLast { lastPill(pill) } else { pill } }
        .accessibilityLabel(Text(verbatim: primarySpoken(item)))
        .accessibilityIdentifier("main.hero.continue")
        .titleActions(item.titleMenu(hide: { continueModel.hide(item) }))
    case .hot(let item):
      let pill = BannerPill(title: Text("Hero_Watch"), systemImage: "play.fill", isBusy: isBusy)
      Button { watch(item) } label: { if isLast { lastPill(pill) } else { pill } }
        .accessibilityIdentifier("main.hero.watch")
        .posterContextMenu(for: item)
    }
  }

  /// The last button reaches the edge of the page.
  private func lastPill(_ pill: BannerPill) -> some View {
    pill
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
  }

  /// Where the second button leads; nil when the main one already opens the page (a series from «Сейчас смотрят»).
  private func pageRoute(_ subject: Subject) -> AppRoute? {
    switch subject.page {
    case .resume(let item): .detailsById(item.id)
    case .hot(let item): Self.movieTypes.contains(item.type) ? .details(item) : nil
    }
  }

  private func isSeries(_ subject: Subject) -> Bool {
    switch subject.page {
    case .resume(let item): item.episode != nil
    case .hot(let item): !Self.movieTypes.contains(item.type)
    }
  }

  private func text(_ subject: Subject) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(eyebrow(subject))
        .font(.callout.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
      Text(verbatim: title(subject))
        .font(.system(size: metrics.homeHeroTitleSize, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
      HStack(spacing: 20) {
        if let caption = caption(subject) {
          caption
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
        }
        TitleRatingsView(ratings(subject), style: .caption, size: 24)
      }
      .font(.system(size: 24, weight: .medium))
      if case .resume(let item) = subject.page, let progress = item.progress, progress > 0 {
        ProgressLine(progress: progress, height: 6)
          .frame(width: 520, height: 6)
          .clipShape(Capsule())
      }
    }
    .frame(maxWidth: 900, alignment: .leading)
  }

  private func eyebrow(_ subject: Subject) -> LocalizedStringKey {
    if case .resume = subject.page { return "Hero_ContinueWatching" }
    return "Shelf_Hot"
  }

  private func title(_ subject: Subject) -> String {
    switch subject.page {
    case .resume(let item): item.displayTitle
    case .hot(let item): item.localizedTitle
    }
  }

  /// «С2 · Э4 · осталось 24 мин» for a title being watched; «2019 · сериал» for one from «Сейчас смотрят».
  private func caption(_ subject: Subject) -> Text? {
    switch subject.page {
    case .resume(let item):
      return Text(verbatim: item.caption())
    case .hot(let item):
      let kind = MediaType(rawValue: item.type).map { Text($0.singularTitle) }
      switch (item.year > 0, kind) {
      case (true, let kind?): return Text("\(String(item.year)) · \(kind)")
      case (true, nil): return Text(verbatim: String(item.year))
      case (false, let kind?): return kind
      case (false, nil): return nil
      }
    }
  }

  private func ratings(_ subject: Subject) -> TitleRatings {
    switch subject.page {
    case .resume(let item): item.displayRatings
    case .hot(let item): TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating)
    }
  }

  private func primaryTitle(_ item: ContinueItem) -> String {
    guard let label = item.episodeLabel else { return String(localized: "Hero_Continue") }
    return String(localized: "MediaItem_Resume \(label)")
  }

  /// VoiceOver: the episode spelled out («Продолжить: сезон 2, серия 4»).
  private func primarySpoken(_ item: ContinueItem) -> String {
    guard let episode = item.episode else { return String(localized: "Hero_Continue") }
    return String(localized: "MediaItem_ResumeLong \(EpisodeLabel.inline(season: episode.season, episode: episode.episode))")
  }

  private func play(_ item: ContinueItem) {
    guard openingId == nil else { return }
    openingId = item.id
    Task {
      await navigationState.play(item, content: appContext.contentService)
      openingId = nil
    }
  }

  /// A movie starts at once; a series opens its page to pick the episode (and so does a movie whose details fail).
  private func watch(_ item: MediaItem) {
    guard openingId == nil else { return }
    guard Self.movieTypes.contains(item.type) else {
      navigationState.mainRoutes.append(.details(item))
      return
    }
    openingId = item.id
    Task {
      defer { openingId = nil }
      if let loaded = await ContinueDetailsCache.shared.details(for: item.id, content: appContext.contentService) {
        navigationState.player = PlayerPresentation(item: loaded, watchMode: .media)
      } else {
        navigationState.mainRoutes.append(.details(item))
      }
    }
  }

  private static let movieTypes: Set<String> = ["movie", "documovie", "3D", "concert"]
}
#endif
