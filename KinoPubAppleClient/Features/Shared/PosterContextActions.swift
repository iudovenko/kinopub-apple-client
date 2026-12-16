//
//  PosterContextActions.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Server folder names ("Movies", "Series") come in English; known ones are localized, custom ones stay as typed.
enum BookmarkFolderTitle {
  static func localized(_ serverTitle: String) -> String {
    let key = "Bookmark_Folder_\(serverTitle)"
    let localized = NSLocalizedString(key, comment: "")
    return localized == key ? serverTitle : localized
  }
}

// MARK: - Poster context menu

extension View {
  /// Installs the standard poster menu (Открыть страницу, В закладки…, Поделиться) for the posters below this view.
  /// Installed once at the root; a screen installs it again only to react to bookmark changes.
  /// "Add to Bookmarks…" opens a folder picker that only needs the item id, not the full title page.
  /// - Parameters:
  ///   - additional: Extra entries a screen wants to add (e.g. "Mark as watched").
  ///   - onBookmarksChanged: Called when the folder picker closes after a change (e.g. to refetch a folder).
  func standardPosterContextActions(contentService: VideoContentService,
                                    additional: ((MediaItem) -> [PosterContextAction])? = nil,
                                    onBookmarksChanged: (() -> Void)? = nil) -> some View {
    modifier(StandardPosterContextActions(contentService: contentService, additional: additional,
                                          onBookmarksChanged: onBookmarksChanged))
  }
}

private struct StandardPosterContextActions: ViewModifier {
  let contentService: VideoContentService
  let additional: ((MediaItem) -> [PosterContextAction])?
  let onBookmarksChanged: (() -> Void)?

  @State private var bookmarkTarget: MediaItem?
  @State private var didToggle = false

  func body(content: Content) -> some View {
    content
      .posterContextActions(addToBookmarks: { bookmarkTarget = $0 }, additional: additional)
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
