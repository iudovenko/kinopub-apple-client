//
//  NewEpisodesShelf.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

/// One show with unwatched episodes after the one the user stopped at.
struct NewEpisodesEntry: Identifiable, Hashable, Codable {
  let item: MediaItem
  let summary: NewEpisodesSummary
  var id: Int { item.id }
}

/// Shows the user really watches that got episodes since (`NewEpisodesResolver.isOwn` / `hasNews`); without the
/// server's list, the history and the newest bookmark folders.
/// Kept light for a flaky backend: bounded candidates, three requests at a time, nothing retried.
@MainActor
@Observable
final class NewEpisodesModel {

  private(set) var entries: [NewEpisodesEntry] = [] { didSet { TopShelfPublisher.publishNewEpisodes(entries) } }
  private var loadedToken: ContinueReloadKey?
  /// The latest pull-to-refresh token whose load has finished (or was cancelled).
  private(set) var finishedRefresh = 0
  private let hidden: ContinueHiddenStore

  private let snapshot = SnapshotCache<[NewEpisodesEntry]>(name: NewEpisodesModel.snapshotName, maxAge: 3 * 24 * 3600)
  /// A new name with the «own shows» rule: the old shelf held every show ever opened.
  static let snapshotName = "newEpisodes.own"

  init(hidden: ContinueHiddenStore = NewEpisodesHidden.store()) {
    self.hidden = hidden
    if let saved = snapshot.load(accountKey: RecoAccountEpoch.current()) {
      let hiddenIds = Set(hidden.marks().keys)
      entries = saved.value.filter { !hiddenIds.contains($0.id) }
    }
  }

  /// Removes a show from this shelf on this device only; it comes back only through the reset in Profile.
  func hide(_ entry: NewEpisodesEntry) {
    hidden.hide(entry.id, NewEpisodesHidden.mark(now: .now))
    withAnimation(.snappy) { entries.removeAll { $0.id == entry.id } }
  }

  private static let maxCandidates = 16
  private static let maxFolders = 3
  private static let concurrency = 3

  func load(content: VideoContentService, actions: UserActionsService, token: ContinueReloadKey, force: Bool = false) async {
    guard force || loadedToken != token else { return }
    // Pull to refresh waits for this.
    defer { finishedRefresh = max(finishedRefresh, token.refresh) }
    // After the player closed, "Continue watching" refetches the history a moment later: wait for that one. Otherwise
    // the history is shared with it, so there is nothing to wait for.
    let afterPlayer = loadedToken != nil && token.playerDismissals != loadedToken?.playerDismissals
    if afterPlayer { try? await Task.sleep(for: .seconds(2)) }
    guard !Task.isCancelled else { return }

    // Optional and slow: background priority (takes turns, quiet while the server struggles).
    let found: [NewEpisodesEntry]? = await RequestPriority.runInBackground { () -> [NewEpisodesEntry]? in
      var candidates: [Int: (item: MediaItem?, lastSeen: Int?)] = [:]
      var order: [Int] = []
      func add(_ id: Int, item: MediaItem?, lastSeen: Int?) {
        if candidates[id] == nil { order.append(id); candidates[id] = (item, lastSeen) }
        else if candidates[id]?.item == nil, let item { candidates[id] = (item, candidates[id]?.lastSeen) }
      }

      var seenAt: [Int: Int] = [:]
      // A sick server fails every request: then nothing is known and the saved shelf must stay as it is (an empty
      // answer would wipe it and its snapshot).
      var reachedServer = false
      let history = try? await SharedHistory.fetch(content: content, fresh: force)
      if history != nil { reachedServer = true }
      var rows = history ?? []
      if let history, let more = try? await SharedHistory.fetchSecondPage(content: content, firstPage: history) { rows += more }
      // Rows are per episode, the newest first: the first row of a show is its last view.
      for entry in rows where entry.isSeries && seenAt[entry.item.id] == nil { seenAt[entry.item.id] = entry.lastSeen }
      // The server already knows which started shows have unwatched episodes: one request, and shows outside the
      // history are found too.
      if let serials = try? await actions.fetchWatchingSerials() {
        reachedServer = true
        // It lists every show ever opened, if only for a few seconds: only the user's own ones, the latest watched
        // first.
        let own = serials.filter {
          $0.new > 0 && NewEpisodesResolver.isOwn(watched: $0.watched, inHistory: seenAt[$0.id] != nil)
        }
        for serial in own.sorted(by: { seenAt[$0.id] ?? 0 > seenAt[$1.id] ?? 0 }) {
          add(serial.id, item: nil, lastSeen: seenAt[serial.id])
        }
      } else {
        // Older server / request failed: history, then the newest bookmark folders.
        for (id, lastSeen) in seenAt.sorted(by: { $0.value > $1.value }) { add(id, item: nil, lastSeen: lastSeen) }
        if let folders = try? await content.fetchBookmarks().items {
          for folder in folders.sorted(by: { $0.updated > $1.updated }).prefix(Self.maxFolders) {
            guard let items = try? await content.fetchBookmarkItems(id: "\(folder.id)").items else { continue }
            for item in items where MediaType(rawValue: item.type)?.kind == .series { add(item.id, item: item, lastSeen: seenAt[item.id]) }
          }
        }
      }
      guard !Task.isCancelled, reachedServer else { return nil }

      let ids = NewEpisodesHidden.candidates(order: order, hidden: Set(hidden.marks().keys), max: Self.maxCandidates)
      var result: [NewEpisodesEntry] = []
      await withTaskGroup(of: NewEpisodesEntry?.self) { group in
        var pending = ids[...]
        func startNext() {
          guard let id = pending.popFirst() else { return }
          let seed = candidates[id]
          group.addTask {
            guard let watch = try? await actions.fetchWatchMark(id: id, video: nil, season: nil),
                  var summary = NewEpisodesResolver.summary(showId: id, watch: watch) else { return nil }
            let item: MediaItem
            if let known = seed?.item { item = known }
            else if let loaded = await ContinueDetailsCache.shared.details(for: id, content: content) { item = loaded }
            else { return nil }
            guard NewEpisodesResolver.hasNews(updatedAt: item.updatedAt, lastSeen: seed?.lastSeen, now: .now) else { return nil }
            summary.isFresh = NewEpisodesResolver.isFresh(updatedAt: item.updatedAt, lastSeen: seed?.lastSeen)
            return NewEpisodesEntry(item: item, summary: summary)
          }
        }
        for _ in 0..<Self.concurrency { startNext() }
        for await entry in group {
          if let entry { result.append(entry) }
          startNext()
        }
      }
      return Task.isCancelled ? nil : result
    }
    guard let result = found else { return }
    // Fresh updates first, then by how many episodes are waiting.
    entries = result.sorted {
      if $0.summary.isFresh != $1.summary.isFresh { return $0.summary.isFresh }
      return $0.summary.unwatched > $1.summary.unwatched
    }
    loadedToken = token
    snapshot.save(entries, accountKey: RecoAccountEpoch.current())
    Logger.app.info("New episodes: \(result.count, privacy: .public) shows")
  }
}

struct NewEpisodesShelf: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

  /// Owned by Home, which also hands it to the «Все» screen.
  var model: NewEpisodesModel
  @Environment(NavigationState.self) private var navigationState: NavigationState
  @Environment(\.horizontalSizeClass) private var sizeClass
  let content: VideoContentService
  let actions: UserActionsService
  var reloadToken: Int = 0
  /// Shows already offered by "Continue watching" are not repeated here.
  var hiddenIds: Set<Int> = []

  private var key: ContinueReloadKey {
    ContinueReloadKey(refresh: reloadToken, playerDismissals: navigationState.playerDismissals)
  }

  private var visible: [NewEpisodesEntry] { model.entries.filter { !hiddenIds.contains($0.id) || $0.summary.isFresh } }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Color.clear.frame(height: 0)
        .task(id: key) { await model.load(content: content, actions: actions, token: key) }
      if !visible.isEmpty {
        ShelfHeader(title: "NewEpisodes_Title", seeAll: .newEpisodes, seeAllIdentifier: "main.newEpisodes.all",
                    // What «Все» opens holds every show, those offered by «Продолжить» too.
                    count: model.entries.count,
                    cardsWidth: CGFloat(visible.count) * (metrics.posterWidth + metrics.cardSpacing))
        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
            ForEach(visible) { entry in
              NavigationLink(value: AppRoute.details(entry.item)) { card(entry).reportsShelfFocus() }
                .cardButtonStyle()
                .opensTitle(entry.item.id)
            }
          }
          .padding(.horizontal, screenInset)
          .padding(.top, metrics.cardFocusRoom)
        }
        .scrollIndicators(.never)
        .shelfScrollClip()
        .newEpisodesMarks()
        .accessibilityIdentifier("main.newEpisodes")
        .padding(.bottom, 12)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .continueHiddenChanged)) { _ in
      Task { await model.load(content: content, actions: actions, token: key, force: true) }
    }
    .shelfArea()
  }

  private func card(_ entry: NewEpisodesEntry) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      // The card's own menu (hide this show / the shelf), not the poster's.
      ContentItemView(mediaItem: entry.item, showsKind: false, showsMenu: false, showsQuality: false,
                      caption: Text(NewEpisodesCaption.text(entry))
                        .fontWeight(.semibold)
                        .foregroundStyle(entry.summary.isFresh ? Color.KinoPub.text : Color.KinoPub.subtitle),
                      // On the poster, so it rises with it in a TV's focus.
                      cornerBadge: Text("+\(entry.summary.unwatched)"))
    }
    .frame(width: metrics.posterWidth)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: "\(entry.item.localizedTitle), +\(entry.summary.unwatched), "
      + EpisodeLabel.full(season: entry.summary.next.season, episode: entry.summary.next.episode)))
    .accessibilityValue(Text.cardValue(nil, ratings: TitleRatings(entry.item)))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("main.newEpisodes.card")
    .titleActions(entry.titleMenu(extras: [
      .custom("hide", "NewEpisodes_Hide", "eye.slash", role: .destructive) { model.hide(entry) },
      .custom("hideShelf", "NewEpisodes_HideShelf", "rectangle.stack.badge.minus") { hideShelf() },
    ]))
  }

  /// Turns the whole shelf off (a Profile switch brings it back).
  private func hideShelf() {
    withAnimation { UserDefaults.standard.set(false, forKey: AppFeatureFlags.showNewEpisodesKey) }
  }
}

enum NewEpisodesCaption {
  /// "Далее: С3 · Э8" (white when the show was updated after the last view): the card says which episode is next,
  /// the «+N» badge that there are new ones.
  static func text(_ entry: NewEpisodesEntry) -> String {
    String(localized: "NewEpisodes_NextLine \(EpisodeLabel.short(season: entry.summary.next.season, episode: entry.summary.next.episode))")
  }
}

/// «All ›» of «New episodes»: every show with episodes waiting, two to a line on an iPad, in «На этой неделе» and
/// «Раньше» (by when the show was updated). Uses Home's model (already loaded), else loads its own. Long-press
/// offers hiding a show (the Profile reset brings it back).
struct NewEpisodesListView: View {
  @Environment(NewEpisodesModel.self) private var shared: NewEpisodesModel?
  @Environment(\.appContext) private var appContext
  @Environment(NavigationState.self) private var navigationState: NavigationState
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.screenInset) private var screenInset
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.chromeMetrics) private var metrics
  @State private var own = NewEpisodesModel()
  @State private var loading = false
  @State private var opening: Int?

  private var model: NewEpisodesModel { shared ?? own }

  private var sections: [(title: LocalizedStringKey, entries: [NewEpisodesEntry])] {
    let weekAgo = Date.now.addingTimeInterval(-7 * 24 * 3600).timeIntervalSince1970
    let recent = model.entries.filter { TimeInterval($0.item.updatedAt) >= weekAgo }
    let older = model.entries.filter { TimeInterval($0.item.updatedAt) < weekAgo }
    return [("NewEpisodes_ThisWeek", recent), ("NewEpisodes_Earlier", older)].filter { !$0.entries.isEmpty }
  }

  var body: some View {
    Group {
      if metrics.wallTitleSize != nil { wall } else { list }
    }
    .newEpisodesMarks()
    .navigationTitle("NewEpisodes_Title")
    .inlineLargeTitle()
    .accessibilityIdentifier("newEpisodesList")
    .task {
      // Opened without Home's model, or before it finished: load (the shared history makes it cheap).
      guard model.entries.isEmpty else { return }
      loading = true
      await model.load(content: appContext.contentService, actions: appContext.actionsService,
                       token: ContinueReloadKey(refresh: -1, playerDismissals: navigationState.playerDismissals))
      loading = false
    }
  }

  /// A TV: «Новые серии» in big letters with the count, then the list's rows at a TV's sizes in «На этой неделе» and
  /// «Раньше»: the frame lifts in focus, the row lights up a little; a press plays the next episode, «О сериале» beside
  /// it opens the page.
  private var wall: some View {
    WallPage(title: Text("NewEpisodes_Title"),
             subtitle: model.entries.isEmpty ? nil : Text("Bookmark_ItemsCount \(model.entries.count)")) {
      EmptyView()
    } content: {
      if model.entries.isEmpty {
        emptyOrLoading
      } else {
        LazyVStack(alignment: .leading, spacing: metrics.wallRowSpacing) {
          // One group needs no name: a lone «Раньше» over the whole list said nothing.
          let named = sections.count > 1
          ForEach(sections, id: \.entries.first?.id) { section in
            if named {
              Text(section.title)
                .font(.system(size: metrics.shelfTitleSize, weight: .bold))
                .foregroundStyle(Color.KinoPub.text)
                .padding(.top, metrics.cardFocusRoom)
            } else {
              Color.clear.frame(height: metrics.cardFocusRoom)
            }
            ForEach(section.entries) { entry in wallRow(entry) }
          }
        }
        .padding(.horizontal, screenInset)
      }
    }
  }

  private func wallRow(_ entry: NewEpisodesEntry) -> some View {
    let next = entry.summary.next
    let full = EpisodeLabel.full(season: next.season, episode: next.episode)
    let nextLine = String(localized: "NewEpisodes_NextLine \(full)")
    return WallListRow(thumbnail: URL(string: entry.item.posters.wide ?? entry.item.posters.medium), title: entry.item.localizedTitle,
                       lines: [WallListRowLine(text: Text(verbatim: countLine(entry)), spoken: countLine(entry),
                                               isProminent: entry.summary.isFresh),
                               WallListRowLine(text: Text(verbatim: nextLine), spoken: nextLine,
                                               ratings: TitleRatings(entry.item))],
                       isSeries: true, isOpening: opening == entry.id,
                       menu: entry.titleMenu(extras: [
                         .custom("hide", "NewEpisodes_Hide", "eye.slash", role: .destructive) { model.hide(entry) },
                       ]),
                       rowIdentifier: "newEpisodesList.card", pageIdentifier: "newEpisodesList.page",
                       onPlay: { Task { await play(entry) } },
                       onOpenPage: { navigationState.mainRoutes.append(.details(entry.item)) })
  }

  private var emptyOrLoading: some View {
    Group {
      if loading {
        ProgressView().controlSize(.large).padding(.top, 120)
      } else {
        ContentUnavailableView("NewEpisodes_Empty_Title", systemImage: "sparkles.tv",
                               description: Text("NewEpisodes_Empty_Hint"))
          .padding(.top, 80)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private var list: some View {
    let columns = sizeClass == .regular
      ? [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), spacing: 14, alignment: .top)]
      : [GridItem(.flexible(), alignment: .top)]
    return ScrollView {
      if model.entries.isEmpty {
        emptyOrLoading
      } else {
        LazyVStack(alignment: .leading, spacing: 12) {
          ForEach(sections, id: \.entries.first?.id) { section in
            Text(section.title)
              .font(.title3.weight(.bold))
              .foregroundStyle(Color.KinoPub.text)
              .padding(.top, 10)
            LazyVGrid(columns: columns, spacing: 12) {
              ForEach(section.entries) { entry in row(entry) }
            }
          }
        }
        .padding(.horizontal, screenInset)
        .padding(.bottom, 16)
      }
    }
    .background(Color.KinoPub.background)
  }

  /// Poster, title, «+3 серии · 12 дек.», «Далее: С4 · Э8» and ▶ that plays the next episode. The row opens the
  /// title page.
  private func row(_ entry: NewEpisodesEntry) -> some View {
    HStack(spacing: 14) {
      NavigationLink(value: AppRoute.details(entry.item)) {
        HStack(spacing: 14) {
          Color(white: 0.12)
            .frame(width: 60, height: 90)
            .overlay {
              CachedImage(url: URL(string: entry.item.posters.small)) { phase in
                if case .success(let image) = phase { image.resizable().scaledToFill() }
              }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
          VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: entry.item.localizedTitle)
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(Color.KinoPub.text)
              .lineLimit(2)
            Text(verbatim: countLine(entry))
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(entry.summary.isFresh ? Color.KinoPub.text : Color.KinoPub.subtitle)
              .lineLimit(1)
            // «Далее: Сезон 3, серия 8   КП 8,8  IMDb 9,1» on an iPad; the phone (the scores need the room) and
            // Accessibility text sizes keep «Далее: С3 · Э8» on all rows.
            let next = entry.summary.next
            let full = EpisodeLabel.full(season: next.season, episode: next.episode)
            let short = sizeClass == .compact || dynamicTypeSize.isAccessibilitySize
            let ratings = TitleRatings(entry.item)
            Text("NewEpisodes_NextLine \(short ? EpisodeLabel.short(season: next.season, episode: next.episode) : full)")
              .font(.system(size: 13))
              .foregroundStyle(Color.KinoPub.subtitle)
              .lineLimit(1)
              .accessibilityLabel(Text(verbatim: [String(localized: "NewEpisodes_NextLine \(full)"), ratings.spokenText()]
                .compactMap { $0 }.joined(separator: ", ")))
              .trailingRatings(ratings, style: .inline, size: 13, textFirst: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("newEpisodesList.card")
      Button { Task { await play(entry) } } label: {
        Group {
          if opening == entry.id {
            ProgressView().controlSize(.small).tint(.black)
          } else {
            Image(systemName: "play.fill").font(.system(size: 14))
          }
        }
        .foregroundStyle(.black)
        .frame(width: 40, height: 40)
        .background(Color.white, in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Continue_Watch"))
      .accessibilityIdentifier("newEpisodesList.play")
    }
    .padding(10)
    .padding(.trailing, 4)
    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5) }
    .titleActions(entry.titleMenu(extras: [
      .custom("hide", "NewEpisodes_Hide", "eye.slash", role: .destructive) { model.hide(entry) },
    ]))
  }

  private func countLine(_ entry: NewEpisodesEntry) -> String {
    let count = String(localized: "NewEpisodes_Count \(entry.summary.unwatched)")
    guard entry.item.updatedAt > 0 else { return count }
    let date = Date(timeIntervalSince1970: TimeInterval(entry.item.updatedAt))
    return count + " · " + date.formatted(.dateTime.day().month(.abbreviated))
  }

  /// Plays the next episode (the details come from the shared cache); falls back to the title page.
  private func play(_ entry: NewEpisodesEntry) async {
    guard opening == nil, navigationState.player == nil else { return }
    opening = entry.id
    defer { opening = nil }
    let key = EpisodeKey(season: entry.summary.next.season, episode: entry.summary.next.episode)
    if let details = await ContinueDetailsCache.shared.details(for: entry.id, content: appContext.contentService),
       let episode = ContinueTarget.episode(in: details, key: key) {
      navigationState.player = PlayerPresentation(item: episode, watchMode: .media)
    } else {
      navigationState.mainRoutes.append(.details(entry.item))
    }
  }
}

extension View {
  /// A show with new episodes is not "watched", whatever an older mark says: keep only progress, "N of M" and ↓
  /// (and the "+N" badge keeps the top right corner).
  func newEpisodesMarks() -> some View { modifier(NewEpisodesMarks()) }
}

private struct NewEpisodesMarks: ViewModifier {
  @Environment(\.watchStatus) private var watchStatus
  func body(content: Content) -> some View {
    content.environment(\.watchStatus, watchStatus.hidingWatched())
  }
}

extension NewEpisodesEntry {
  /// Shared title actions (always a series here) plus the shelf's own entries.
  func titleMenu(extras: [TitleAction]) -> TitleMenu {
    TitleMenu(subject: TitleSubject(id: item.id, isSeries: true, title: item.localizedTitle),
              idPrefix: "newEpisodes", extras: extras)
  }
}
