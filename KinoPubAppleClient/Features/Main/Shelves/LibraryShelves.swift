//
//  LibraryShelves.swift
//  KinoPubAppleClient
//
//  Home of a TV (`ChromeMetrics.homeShowsLibraryShelves`, docs/specs/tvos-1.3.md §5): up to four bookmark folders as
//  shelves under the personal ones, to start something of one's own without opening «Библиотека». Only the first
//  page of each folder (20 titles), so Home costs one request per folder. A press opens the title's page, the remote's
//  Play button starts it; «Все ›» opens the folder in «Библиотека». Kept in the `main.library` snapshot and loaded
//  again on every return to Home.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct LibraryShelves: View {
  let continueModel: ContinueWatchingModel
  let content: VideoContentService
  let reloadToken: Int

  @Environment(NavigationState.self) private var navigationState
  @Environment(AuthState.self) private var authState
  @Environment(\.chromeMetrics) private var metrics
  @State private var loader = ShelfLoader<[Folder]>(snapshot: .init(name: "main.library", maxAge: 7 * 24 * 3600))
  /// Bumped on every return to Home: a title may have been added meanwhile.
  @State private var visits = 0
  @State private var isStarting = false

  private static let folderLimit = 4
  private static let titleLimit = 20
  private static let movieTypes: Set<String> = ["movie", "documovie", "3D", "concert"]

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) { await load() }
      if let folders = loader.value {
        VStack(alignment: .leading, spacing: metrics.shelfSpacing) {
          ForEach(folders) { folder in
            PosterShelf(title: "\(BookmarkFolderTitle.localized(folder.title))", items: folder.items,
                        seeAllAction: { navigationState.openBookmarkFolder(folder.id) },
                        seeAllIdentifier: "main.library.shelf.all", onPlay: start) {
              AppRoute.details($0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("main.library.shelf")
          }
        }
      }
    }
    .animation(.easeOut(duration: 0.25), value: loader.value == nil)
    .onChange(of: navigationState.selectedTab) { _, tab in
      if tab == .main { visits += 1 }
    }
  }

  private struct Folder: Codable, Identifiable {
    let id: Int
    let title: String
    let items: [MediaItem]
  }

  private var token: Int { reloadToken &+ visits &* 1000 }

  private func load() async {
    guard authState.userState == .authorized else { return }
    await loader.load(label: "library", token: token) {
      var loaded: [Folder] = []
      for folder in try await folders().filter({ $0.count != "0" }).prefix(Self.folderLimit) {
        let items = try await firstPage(of: folder.id)
        if !items.isEmpty {
          loaded.append(Folder(id: folder.id, title: folder.title, items: Array(items.prefix(Self.titleLimit))))
        }
      }
      return loaded
    }
  }

  private func folders() async throws -> [Bookmark] {
#if DEBUG
    if let fixture = DesignFixtures.bookmarks() { return fixture }
#endif
    return try await content.fetchBookmarks().items
  }

  private func firstPage(of folder: Int) async throws -> [MediaItem] {
#if DEBUG
    if let fixture = DesignFixtures.bookmarkItems(folderId: folder) { return fixture }
#endif
    return try await content.fetchBookmarkItems(id: "\(folder)", page: 1).items
  }

  /// Where it stopped when it is being watched; a new movie from the start; a new series opens its page.
  private func start(_ item: MediaItem) {
    guard !isStarting else { return }
    isStarting = true
    Task {
      defer { isStarting = false }
      if let watched = continueModel.items.first(where: { $0.id == item.id }) {
        await navigationState.play(watched, content: content)
      } else if Self.movieTypes.contains(item.type) {
        await navigationState.play(id: item.id, episode: nil, content: content)
      } else {
        navigationState.mainRoutes.append(.details(item))
      }
    }
  }
}
