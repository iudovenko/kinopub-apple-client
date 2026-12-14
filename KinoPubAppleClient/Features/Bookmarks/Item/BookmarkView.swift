//
//  BookmarkView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct BookmarkView: View {
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  
  @State private var modelHolder: LazyModel<BookmarkModel>
  private var model: BookmarkModel { modelHolder.value }
  @Environment(\.appContext) var appContext

  init(model: @autoclosure @escaping () -> BookmarkModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }

  var body: some View {
    @Bindable var errorHandler = errorHandler
    Group {
      if model.loadFailed {
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { model.refresh() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.refresh() }
      } else if model.isLoaded && model.items.isEmpty {
        emptyView
      } else {
        listView
      }
    }
    .navigationTitle(model.bookmark.title)
    .background(Color.KinoPub.background)
    .task {
      await model.fetchItems()
    }
    .handleError(state: $errorHandler.state)
  }

  var emptyView: some View {
    ContentUnavailableView("This folder is empty", systemImage: "folder")
  }

  var listView: some View {
    @Bindable var model = model
    return ContentItemsListView(items: $model.items, onLoadMoreContent: { _ in
    }, onRefresh: {
      await model.refresh()
    }, navigationLinkProvider: { item in
      AppRoute.details(item)
    })
    .standardPosterContextActions(contentService: appContext.contentService,
                                  onBookmarksChanged: { Task { await model.fetchItems() } }) { item in
      navigationState.bookmarksRoutes.append(.details(item))
    }
  }
}

// MARK: - Poster context menu

extension View {
  /// Installs the standard poster menu (Open, Add to Bookmarks…, Share) for the posters below this view.
  /// "Add to Bookmarks…" opens a folder picker that only needs the item id, not the full title page.
  /// - Parameters:
  ///   - open: Pushes the title page (e.g. `navigationState.mainRoutes.append(.details(item))`).
  ///   - additional: Extra entries a screen wants to add (e.g. "Mark as watched").
  ///   - onBookmarksChanged: Called when the folder picker closes after a change (e.g. to refetch a folder).
  func standardPosterContextActions(contentService: VideoContentService,
                                    additional: ((MediaItem) -> [PosterContextAction])? = nil,
                                    onBookmarksChanged: (() -> Void)? = nil,
                                    open: @escaping (MediaItem) -> Void) -> some View {
    modifier(StandardPosterContextActions(contentService: contentService, additional: additional,
                                          onBookmarksChanged: onBookmarksChanged, open: open))
  }
}

private struct StandardPosterContextActions: ViewModifier {
  let contentService: VideoContentService
  let additional: ((MediaItem) -> [PosterContextAction])?
  let onBookmarksChanged: (() -> Void)?
  let open: (MediaItem) -> Void

  @State private var bookmarkTarget: MediaItem?
  @State private var didToggle = false

  func body(content: Content) -> some View {
    content
      .posterContextActions(open: open, addToBookmarks: { bookmarkTarget = $0 }, additional: additional)
      .sheet(item: $bookmarkTarget, onDismiss: {
        if didToggle { onBookmarksChanged?() }
        didToggle = false
      }) { item in
        BookmarkFoldersSheet(itemTitle: item.localizedTitle,
                             folderTitle: BookmarkFolderTitle.localized,
                             load: { try await contentService.fetchBookmarkFolders(forItem: item.id) },
                             toggle: { folderId in
                               didToggle = true
                               return try await contentService.toggleBookmark(item: item.id, folder: folderId)
                             })
          .presentationDetents([.medium, .large])
      }
  }
}
