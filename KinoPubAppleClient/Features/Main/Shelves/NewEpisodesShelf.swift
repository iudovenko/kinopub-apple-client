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

/// Shows from the history and the newest bookmark folders that have episodes after the furthest watched one.
/// Kept light for a flaky backend: bounded candidates, three requests at a time, nothing retried.
@MainActor
@Observable
final class NewEpisodesModel {

  private(set) var entries: [NewEpisodesEntry] = []
  private var loadedToken: ContinueReloadKey?
  private let hidden: ContinueHiddenStore

  private let snapshot = SnapshotCache<[NewEpisodesEntry]>(name: "newEpisodes", maxAge: 3 * 24 * 3600)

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

  private static let maxCandidates = 10
  private static let maxFolders = 3
  private static let concurrency = 3

  func load(content: VideoContentService, actions: UserActionsService, token: ContinueReloadKey, force: Bool = false) async {
    guard force || loadedToken != token else { return }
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
      for entry in (try? await SharedHistory.fetch(content: content, fresh: force)) ?? [] where entry.isSeries { seenAt[entry.item.id] = entry.lastSeen }
      // The server already knows which started shows have unwatched episodes: one request, and shows outside the
      // history are found too.
      if let serials = try? await actions.fetchWatchingSerials() {
        for serial in serials where serial.new > 0 { add(serial.id, item: nil, lastSeen: seenAt[serial.id]) }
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
      guard !Task.isCancelled else { return nil }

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

  @State private var model = NewEpisodesModel()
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
        HStack {
          ShelfHeader(title: "NewEpisodes_Title")
          Spacer()
          // Visible way to the same actions as the long press: nothing on the card hints at it.
          Menu {
            hideShelfButton
          } label: {
            Image(systemName: "ellipsis.circle")
              .font(.title3)
              .frame(width: 44, height: 44)
              .contentShape(Rectangle())
          }
          .padding(.trailing, 6)
          .accessibilityLabel(Text("NewEpisodes_More"))
          .accessibilityIdentifier("newEpisodes.menu")
        }
        ScrollView(.horizontal, showsIndicators: false) {
          LazyHStack(alignment: .top, spacing: 14) {
            ForEach(visible) { entry in
              ZStack(alignment: .topLeading) {
                NavigationLink(value: AppRoute.details(entry.item)) { card(entry) }
                  .buttonStyle(.plain)
                cardMenu(entry)
              }
            }
          }
          .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
        .accessibilityIdentifier("main.newEpisodes")
        .padding(.bottom, 12)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .continueHiddenChanged)) { _ in
      Task { await model.load(content: content, actions: actions, token: key, force: true) }
    }
  }

  private func card(_ entry: NewEpisodesEntry) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      ContentItemView(mediaItem: entry.item)
        .overlay(alignment: .topTrailing) {
          Text("+\(entry.summary.unwatched)")
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.KinoPub.accent, in: Capsule())
            .foregroundStyle(.white)
            .padding(6)
        }
      Text(entry.summary.isFresh
           ? String(localized: "NewEpisodes_Fresh")
           : EpisodeLabel.short(season: entry.summary.next.season, episode: entry.summary.next.episode))
        .font(.caption)
        .foregroundStyle(entry.summary.isFresh ? Color.KinoPub.accent : Color.KinoPub.subtitle)
        .lineLimit(1)
    }
    .containerRelativeFrame(.horizontal) { length, _ in
      min(max(length / (sizeClass == .compact ? 2.8 : 6.5), 120), 200)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: "\(entry.item.localizedTitle), +\(entry.summary.unwatched), "
      + EpisodeLabel.full(season: entry.summary.next.season, episode: entry.summary.next.episode)))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("main.newEpisodes.card")
    .contextMenu { cardActions(entry) }
    .accessibilityAction(named: Text("NewEpisodes_Hide")) { model.hide(entry) }
    .accessibilityAction(named: Text("NewEpisodes_HideShelf")) { hideShelf() }
  }

  @ViewBuilder
  private func cardActions(_ entry: NewEpisodesEntry) -> some View {
    Button(role: .destructive) { model.hide(entry) } label: { Label("NewEpisodes_Hide", systemImage: "eye.slash") }
      .accessibilityIdentifier("newEpisodes.hide")
    hideShelfButton
  }

  private var hideShelfButton: some View {
    Button { hideShelf() } label: { Label("NewEpisodes_HideShelf", systemImage: "rectangle.stack.badge.minus") }
      .accessibilityIdentifier("newEpisodes.hideShelf")
  }

  /// Turns the whole shelf off (a Profile switch brings it back).
  private func hideShelf() {
    withAnimation { UserDefaults.standard.set(false, forKey: AppFeatureFlags.showNewEpisodesKey) }
  }

  /// A button on the card itself (outside the link, so it taps on its own and VoiceOver sees it).
  private func cardMenu(_ entry: NewEpisodesEntry) -> some View {
    Menu { cardActions(entry) } label: {
      Image(systemName: "ellipsis")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.white)
        .frame(width: 30, height: 30)
        .background(.black.opacity(0.45), in: Circle())
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .accessibilityLabel(Text("NewEpisodes_More"))
    .accessibilityIdentifier("newEpisodes.card.more")
  }
}
