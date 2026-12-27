//
//  LibraryShelves.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Home of a TV: the bookmark folders as shelves, to start something of one's own without opening «Библиотека».
/// A press opens the title's page; the remote's Play button starts it at once.
struct LibraryShelves: View {
  let continueModel: ContinueWatchingModel
  let content: VideoContentService
  let reloadToken: Int

  @Environment(NavigationState.self) private var navigationState
  @State private var loader = ShelfLoader<[Folder]>(snapshot: .init(name: "main.library", maxAge: 7 * 24 * 3600))
  /// Bumped on every return to Home: a title may have been added meanwhile.
  @State private var visits = 0
  @State private var isStarting = false

  private static let folderLimit = 4
  private static let titleLimit = 20

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) { await load() }
      if let folders = loader.value {
        ForEach(folders) { folder in
          PosterShelf(title: "\(BookmarkFolderTitle.localized(folder.title))", items: folder.items, onPlay: start) {
            AppRoute.details($0)
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("main.library.shelf")
        }
      } else if !loader.failed {
        PosterShelf(title: "Tab_Library", items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true) {
          AppRoute.details($0)
        }
        .loadingPlaceholder(title: "Tab_Library", identifier: "main.library.loading")
      }
    }
    .animation(.easeOut(duration: 0.25), value: loader.value == nil)
    .onChange(of: navigationState.selectedTab) { _, tab in
      if tab == .main { visits += 1 }
    }
    .onReceive(NotificationCenter.default.publisher(for: .bookmarksChanged).receive(on: DispatchQueue.main)) { _ in visits += 1 }
  }

  private struct Folder: Codable, Identifiable {
    let id: Int
    let title: String
    let items: [MediaItem]
  }

  private var token: Int { reloadToken &+ visits &* 1000 }

  private func load() async {
    await loader.load(label: "library", token: token) {
      // «Смотреть позже» is always among them, however many folders there are.
      let folders = try await content.fetchBookmarks().items.filter { $0.count != "0" }.enumerated()
        .filter { $0.offset < Self.folderLimit || WatchLaterFolder.isWatchLater($0.element.title) }.map(\.element)
      var loaded: [Folder] = []
      for folder in folders {
        let items = try await content.fetchBookmarkItems(id: "\(folder.id)", page: 1).items
        if !items.isEmpty {
          loaded.append(Folder(id: folder.id, title: folder.title, items: Array(items.prefix(Self.titleLimit))))
        }
      }
      return loaded
    }
  }

  /// Where it stopped when it is being watched; a new movie from the start; a new series opens its page.
  private func start(_ item: MediaItem) {
    guard !isStarting else { return }
    isStarting = true
    Task {
      defer { isStarting = false }
      if let watched = continueModel.items.first(where: { $0.id == item.id }) {
        await navigationState.play(watched, content: content)
      } else if MediaType(rawValue: item.type)?.kind == .movies {
        await navigationState.play(id: item.id, episode: nil, content: content)
      } else {
        navigationState.mainRoutes.append(.details(item))
      }
    }
  }
}
