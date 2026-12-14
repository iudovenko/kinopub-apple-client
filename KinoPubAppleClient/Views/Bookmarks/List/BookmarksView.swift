//
//  BookmarksView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct BookmarksView: View {
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var authState: AuthState
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  @Environment(\.appContext) var appContext
  @StateObject private var catalog: BookmarksCatalog
  
  init(catalog: @autoclosure @escaping () -> BookmarksCatalog) {
    _catalog = StateObject(wrappedValue: catalog())
  }
  
  var body: some View {
    NavigationStack(path: $navigationState.bookmarksRoutes) {
      Group {
        if catalog.loadFailed {
          ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { Task { await catalog.refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in Task { await catalog.refresh() } }
        } else if catalog.isLoaded && catalog.items.isEmpty {
          emptyView
        } else {
          bookmarksList
        }
      }
      .navigationTitle("Bookmarks")
      .background(Color.KinoPub.background)
      .refreshable(action: catalog.refresh)
      .task {
        await catalog.fetchItems()
      }
      .navigationDestination(for: BookmarksRoutes.self) { route in
        switch route {
        case .details(let item):
          MediaItemView(model: MediaItemModel(mediaItemId: item.id,
                                              itemsService: appContext.contentService,
                                              downloadManager: appContext.downloadManager,
                                              linkProvider: BookmarksRoutesLinkProvider(),
                                              errorHandler: errorHandler,
                                              downloadedFilesDatabase: appContext.downloadedFilesDatabase))
        case .bookmark(let bookmark):
          BookmarkView(model: BookmarkModel(bookmark: bookmark,
                                            itemsService: appContext.contentService,
                                            errorHandler: errorHandler))
        case .player(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .media,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .trailerPlayer(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .trailer,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .seasons(let seasons):
          SeasonsView(model: SeasonsModel(seasons: seasons, linkProvider: BookmarksRoutesLinkProvider()))
        case .season(let season):
          SeasonView(model: SeasonModel(season: season, linkProvider: BookmarksRoutesLinkProvider()))
        }
      }
      .handleError(state: $errorHandler.state)
    }
    
  }
  
  var emptyView: some View {
    ContentUnavailableView {
      Label("No bookmarks yet", systemImage: "bookmark")
    } description: {
      Text("Bookmarks_Empty_Hint")
    }
  }

  var bookmarksList: some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16)], spacing: 16) {
        ForEach(catalog.items) { bookmark in
          NavigationLink(value: BookmarksRoutes.bookmark(bookmark)) {
            BookmarkFolderCard(bookmark: bookmark)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(16)
    }
  }
}

/// A bookmark folder as a card: icon, localized name and the number of titles inside.
/// Server folder names ("Movies", "Series") come in English; known ones are localized, custom ones stay as typed.
enum BookmarkFolderTitle {
  static func localized(_ serverTitle: String) -> String {
    let key = "Bookmark_Folder_\(serverTitle)"
    let localized = NSLocalizedString(key, comment: "")
    return localized == key ? serverTitle : localized
  }
}

private struct BookmarkFolderCard: View {
  let bookmark: Bookmark

  private var icon: String {
    switch bookmark.title.lowercased() {
    case "movies": return "film"
    case "series": return "tv"
    default: return "folder"
    }
  }

  private var title: String { BookmarkFolderTitle.localized(bookmark.title) }

  /// "12 titles" with proper plural forms; falls back to the raw server string if it is not a number.
  private var countText: Text {
    if let count = Int(bookmark.count) { return Text("Bookmark_ItemsCount \(count)") }
    return Text(bookmark.count)
  }

  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: icon)
        .font(.title2)
        .foregroundStyle(Color.KinoPub.accent)
        .frame(width: 48, height: 48)
        .accessibilityHidden(true)
        .background(Color.KinoPub.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
        countText
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
      }
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.tertiary)
    }
    .padding(14)
    .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}

struct BookmarksView_Previews: PreviewProvider {
  static var previews: some View {
    BookmarksView(catalog: BookmarksCatalog(itemsService: VideoContentServiceMock(),
                                            authState: AuthState(authService: AuthorizationServiceMock(), accessTokenService: AccessTokenServiceMock()),
                                            errorHandler: ErrorHandler()))
  }
}
