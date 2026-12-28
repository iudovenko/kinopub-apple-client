//
//  MainHeroView.swift
//  KinoPubAppleClient
//
//  Apple TV Home's hero (docs/specs/tvos.md §1.2, board 1): the latest «Продолжить» title over full-width art that
//  fades to the left and down, with «Продолжить» in focus on launch and «О сериале» beside it. Nothing to continue:
//  the first «Сейчас смотрят» title with «Смотреть».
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
  /// Told when the focus is on the hero: no shelf offers «Все ›» then.
  @Environment(\.pageFocus) private var pageFocus
  /// The page's backdrop: the hero's art while the hero has the focus (and before anything else had it).
  @Environment(\.focusedArt) private var focusedArt
  @FocusState private var focus: HeroButton?
  @State private var isOpening = false
  @State private var didTakeFocus = false
  /// «Сейчас смотрят» from the snapshot the shelf below keeps: the hero when nothing is being watched.
  @State private var hot = ShelfLoader<[MediaItem]>(snapshot: .init(name: "discover.\(MediaShortcut.hot.rawValue)",
                                                                     maxAge: 7 * 24 * 3600),
                                                     freshFor: 6 * 3600)

  private enum HeroButton: Hashable { case primary, about }
  /// The feed's top padding plus the tab bar's safe area above the hero.
  private static let riseUnderTabs: CGFloat = 260

  /// What the hero shows: the latest «Продолжить» title, else the first «Сейчас смотрят» one.
  private enum Subject {
    case resume(ContinueItem)
    case hot(MediaItem)
  }

  private var subject: Subject? {
    if let item = continueModel.items.first { return .resume(item) }
    if let item = hot.value?.first { return .hot(item) }
    return nil
  }

  var body: some View {
    VStack(spacing: 0) {
      if let subject {
        ZStack(alignment: .bottomLeading) {
          art(subject)
          text(subject)
            .padding(.leading, screenInset)
            .padding(.bottom, 32)
        }
        .frame(height: metrics.homeHeroHeight, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .defaultFocus($focus, .primary)
        .task {
          // The system starts in the tab bar; Home's first screen hands the focus to the hero's first button once
          // (board 1). The tab bar may still be settling and refuse the first request: asks a few times, and stops
          // once the focus is in the hero (where the user's own press would also have put it).
          guard !didTakeFocus else { return }
          didTakeFocus = true
          for _ in 0..<8 where focus == nil {
            try? await Task.sleep(for: .milliseconds(250))
            focus = .primary
          }
        }
      } else if isPending {
        skeleton
      }
    }
    .animation(.easeOut(duration: 0.25), value: isPending)
    .onChange(of: focus) { _, button in
      pageFocus?.isOnHero = button != nil
      if button != nil, let subject { focusedArt?.show(artURL(subject)) }
    }
    .onChange(of: subject.flatMap(artURL), initial: true) { _, url in
      if focus != nil || focusedArt?.url == nil { focusedArt?.show(url) }
    }
    .onDisappear { pageFocus?.isOnHero = false }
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
    subject == nil && (continueModel.isFirstLoadPending || (hot.value == nil && !hot.failed))
  }

  /// The hero's shape while it loads: blank art under the same fades, bars for the eyebrow, title and caption, and
  /// two blank buttons. Nothing in it is focusable (the focus stays in the tab bar until the real hero takes it).
  private var skeleton: some View {
    ZStack(alignment: .bottomLeading) {
      Color.KinoPub.skeleton
        .frame(height: metrics.homeHeroHeight + Self.riseUnderTabs)
        .frame(maxWidth: .infinity)
        .overlay {
          LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.55), location: 0.35),
                                 .init(color: .clear, location: 0.7)],
                         startPoint: .leading, endPoint: .trailing)
        }
        .overlay {
          LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: Color.KinoPub.background, location: 1)],
                         startPoint: .top, endPoint: .bottom)
        }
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
      .padding(.bottom, 32)
    }
    .frame(height: metrics.homeHeroHeight, alignment: .bottom)
    .frame(maxWidth: .infinity)
    .loadingPlaceholder(title: "Hero_ContinueWatching", identifier: "main.hero.loading")
    .transition(.opacity)
  }

  private func artURL(_ subject: Subject) -> URL? {
    switch subject {
    case .resume(let item):
      URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")
    case .hot(let item):
      URL(string: item.posters.wide ?? item.posters.big)
    }
  }

  private func art(_ subject: Subject) -> some View {
    CachedImage(url: artURL(subject)) { phase in
      if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.KinoPub.skeleton }
    }
    // Taller than the hero: the art runs up under the tab bar to the screen's top edge (board 1).
    .frame(height: metrics.homeHeroHeight + Self.riseUnderTabs)
    .frame(maxWidth: .infinity)
    .clipped()
    .overlay {
      LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.55), location: 0.35),
                             .init(color: .clear, location: 0.7)],
                     startPoint: .leading, endPoint: .trailing)
    }
    // Fades out at the bottom into whatever is behind it: the page's backdrop (`FocusedArt`), black without one.
    .mask {
      LinearGradient(stops: [.init(color: .black, location: 0.3), .init(color: .clear, location: 1)],
                     startPoint: .top, endPoint: .bottom)
    }
    .accessibilityHidden(true)
    .accessibilityIdentifier("main.hero")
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
      if case .resume(let item) = subject, let progress = item.progress, progress > 0 {
        ProgressLine(progress: progress, height: 6)
          .frame(width: 520, height: 6)
          .clipShape(Capsule())
      }
      buttons(subject)
        .focusSection()
        .padding(.top, 12)
        .disabled(isOpening)
    }
    .frame(maxWidth: 900, alignment: .leading)
  }

  @ViewBuilder
  private func buttons(_ subject: Subject) -> some View {
    HStack(spacing: 24) {
      switch subject {
      case .resume(let item):
        Button { play(item) } label: {
          Label(primaryTitle(item), systemImage: "play.fill").foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .focused($focus, equals: .primary)
        .accessibilityLabel(Text(verbatim: primarySpoken(item)))
        .accessibilityIdentifier("main.hero.continue")
        Button {
          navigationState.mainRoutes.append(.detailsById(item.id))
        } label: {
          // The tab's white tint would paint the label white on the focused (white) platter.
          Text(item.episode == nil ? "Hero_AboutMovie" : "Hero_AboutSeries")
            .foregroundStyle(focus == .about ? Color.black : Color.white)
        }
        .buttonStyle(.bordered)
        .focused($focus, equals: .about)
        .accessibilityIdentifier("main.hero.about")
      case .hot(let item):
        Button { watch(item) } label: {
          Label("Hero_Watch", systemImage: "play.fill").foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .focused($focus, equals: .primary)
        .accessibilityIdentifier("main.hero.watch")
      }
    }
  }

  private func eyebrow(_ subject: Subject) -> LocalizedStringKey {
    if case .resume = subject { return "Hero_ContinueWatching" }
    return "Shelf_Hot"
  }

  private func title(_ subject: Subject) -> String {
    switch subject {
    case .resume(let item): item.displayTitle
    case .hot(let item): item.localizedTitle
    }
  }

  /// «С2 · Э4 · осталось 24 мин» for a title being watched; «2019 · сериал» for one from «Сейчас смотрят».
  private func caption(_ subject: Subject) -> Text? {
    switch subject {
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
    switch subject {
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
    guard !isOpening else { return }
    isOpening = true
    Task {
      await navigationState.play(item, content: appContext.contentService)
      isOpening = false
    }
  }

  /// A movie starts at once; a series opens its page to pick the episode (and so does a movie whose details fail).
  private func watch(_ item: MediaItem) {
    guard !isOpening else { return }
    guard Self.movieTypes.contains(item.type) else {
      navigationState.mainRoutes.append(.details(item))
      return
    }
    isOpening = true
    Task {
      defer { isOpening = false }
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
