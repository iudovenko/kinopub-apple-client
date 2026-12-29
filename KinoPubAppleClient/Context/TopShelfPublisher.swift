//
//  TopShelfPublisher.swift
//  KinoPubAppleClient
//
//  Hands the Apple TV Top Shelf its rows: «Продолжить» and «Новые серии» as Home shows them, and the first bookmark
//  folder (fetched here, on a TV only). Each part keeps its last value, so one source arriving does not wipe the
//  others; the first use starts from the saved snapshot. Other platforms keep nothing and ask nothing.
//

import Foundation
import KinoPubKit
import KinoPubBackend
import KinoPubLogging
import OSLog
#if canImport(TVServices)
import TVServices
#endif

@MainActor
enum TopShelfPublisher {
  static let store: TopShelfSnapshotStore = {
#if os(tvOS)
    FileTopShelfSnapshotStore()
#else
    NoopTopShelfSnapshotStore()
#endif
  }()

  private struct Parts: Equatable {
    var continueItems: [TopShelfSnapshot.Item] = []
    var newEpisodes: [TopShelfSnapshot.Item] = []
    var bookmarks: TopShelfSnapshot.Folder?
  }

  /// nil until first used: then the saved snapshot (the app was relaunched, the shelf already shows it).
  private static var parts: Parts?
  /// When the folder was last asked for; nil: not yet in this session (or signed out since).
  private static var bookmarksFetchedAt: Date?
  private static var bookmarksTask: Task<Void, Never>?
  /// The folder is asked for at most this often (Home loads «Продолжить» on every return).
  static let bookmarksInterval: TimeInterval = 15 * 60

  static func publish(_ items: [ContinueItem]) {
    update { $0.continueItems = items.prefix(TopShelfSnapshot.maxItems).map(\.topShelfItem) }
  }

  /// «Новые серии» as Home's shelf has them; none while the shelf is switched off in Profile.
  static func publishNewEpisodes(_ entries: [NewEpisodesEntry]) {
    update { $0.newEpisodes = entries.prefix(TopShelfSnapshot.maxItems).map(\.topShelfItem) }
  }

  /// The first bookmark folder with titles (server order), in the background and not more often than
  /// `bookmarksInterval`. TV only: elsewhere nothing is fetched.
  static func refreshBookmarks(content: VideoContentService, force: Bool = false) {
#if os(tvOS)
    if !force, let bookmarksFetchedAt, Date().timeIntervalSince(bookmarksFetchedAt) < bookmarksInterval { return }
    guard bookmarksTask == nil else { return }
    bookmarksFetchedAt = Date()
    bookmarksTask = Task { @MainActor in
      defer { bookmarksTask = nil }
      let folder = await RequestPriority.runInBackground { await firstFolder(content: content) }
      // nil: the server could not be asked; the saved row stays.
      guard !Task.isCancelled, let folder else { return }
      update { $0.bookmarks = folder.items.isEmpty ? nil : folder }
    }
#endif
  }

  /// Signing out: the previous account's titles leave the TV home screen.
  static func clear() {
    bookmarksTask?.cancel()
    bookmarksTask = nil
    bookmarksFetchedAt = nil
    parts = Parts()
    store.clear()
    changed()
  }

  private static func update(_ change: (inout Parts) -> Void) {
    var next = parts ?? saved()
    change(&next)
    // The shelf switched off in Profile (or from its card's menu) does not reload: its row goes on the next save.
    if !(UserDefaults.standard.object(forKey: AppFeatureFlags.showNewEpisodesKey) as? Bool ?? true) { next.newEpisodes = [] }
    guard next != parts else { return }
    parts = next
    store.save(TopShelfSnapshot(continueItems: next.continueItems, newEpisodes: next.newEpisodes, bookmarks: next.bookmarks))
    changed()
  }

  private static func saved() -> Parts {
    guard let snapshot = store.load() else { return Parts() }
    return Parts(continueItems: snapshot.continueItems, newEpisodes: snapshot.newEpisodes, bookmarks: snapshot.bookmarks)
  }

  /// `.some(empty folder)` when the account has no titles in any folder; nil when the server did not answer.
  private static func firstFolder(content: VideoContentService) async -> TopShelfSnapshot.Folder? {
    let folders: [Bookmark]
    #if DEBUG
    if let fixture = DesignFixtures.bookmarks() { folders = fixture } else {
      guard let loaded = try? await content.fetchBookmarks().items else { return nil }
      folders = loaded
    }
    #else
    guard let loaded = try? await content.fetchBookmarks().items else { return nil }
    folders = loaded
    #endif
    // The listed count can be stale: at most three folders are opened looking for titles.
    for folder in folders.filter({ (Int($0.count) ?? 1) > 0 }).prefix(3) {
      let items: [MediaItem]
      #if DEBUG
      if let fixture = DesignFixtures.bookmarkItems(folderId: folder.id) { items = fixture } else {
        guard let loaded = try? await content.fetchBookmarkItems(id: "\(folder.id)").items else { return nil }
        items = loaded
      }
      #else
      guard let loaded = try? await content.fetchBookmarkItems(id: "\(folder.id)").items else { return nil }
      items = loaded
      #endif
      if !items.isEmpty {
        return TopShelfSnapshot.Folder(title: folder.title, items: items.prefix(TopShelfSnapshot.maxItems).map(\.topShelfItem))
      }
    }
    return TopShelfSnapshot.Folder(title: "", items: [])
  }

  private static func changed() {
#if canImport(TVServices)
    TVTopShelfContentProvider.topShelfContentDidChange()
#endif
  }
}

extension ContinueItem {
  var topShelfItem: TopShelfSnapshot.Item {
    let posters = entry.item.posters
    let image = [posters?.wide, posters?.big].compactMap { $0 }.first { !$0.isEmpty }
    return TopShelfSnapshot.Item(id: id, title: displayTitle, subtitle: episodeLabel,
                                 imageURL: image.flatMap(URL.init(string:)), progress: progress,
                                 season: episode?.season, episode: episode?.episode)
  }
}

extension NewEpisodesEntry {
  /// A poster; Play starts the next episode to watch.
  var topShelfItem: TopShelfSnapshot.Item {
    let next = summary.next
    return TopShelfSnapshot.Item(id: id, title: item.localizedTitle,
                                 subtitle: EpisodeLabel.short(season: next.season, episode: next.episode),
                                 imageURL: item.topShelfPoster, season: next.season, episode: next.episode)
  }
}

extension MediaItem {
  var topShelfItem: TopShelfSnapshot.Item {
    TopShelfSnapshot.Item(id: id, title: localizedTitle, imageURL: topShelfPoster)
  }

  /// The tallest poster the API has.
  var topShelfPoster: URL? {
    [posters.big, posters.medium, posters.small].first { !$0.isEmpty }.flatMap(URL.init(string:))
  }
}
