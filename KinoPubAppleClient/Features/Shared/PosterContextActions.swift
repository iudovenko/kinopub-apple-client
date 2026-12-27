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

extension Notification.Name {
  /// A title was put into a folder or taken out; `object` is the page that did it, if one did.
  static let bookmarksChanged = Notification.Name("bookmarksChanged")
}

// MARK: - Poster context menu

extension View {
  /// Installs the standard poster menu (Открыть страницу, В закладки…, Поделиться) for the posters below this view.
  /// Installed once at the root; a screen installs it again only to react to bookmark changes.
  /// "Add to Bookmarks…" opens a folder picker that only needs the item id, not the full title page.
  /// - Parameter onBookmarksChanged: Called when the folder picker closes after a change (e.g. to refetch a folder).
  func standardPosterContextActions(contentService: VideoContentService,
                                    onBookmarksChanged: (() -> Void)? = nil) -> some View {
    modifier(StandardPosterContextActions(contentService: contentService, onBookmarksChanged: onBookmarksChanged))
  }
}

/// «В закладки…» of the posters below: remembers the title the folder sheet is for. One per install (`@State`), so
/// the environment value stays equal across re-renders.
@MainActor
@Observable
private final class PosterBookmarkPicker: PosterBookmarking {
  var target: MediaItem?
  func addToBookmarks(_ item: MediaItem) { target = item }
}

private struct StandardPosterContextActions: ViewModifier {
  let contentService: VideoContentService
  let onBookmarksChanged: (() -> Void)?

  @State private var picker = PosterBookmarkPicker()
  @State private var didToggle = false

  func body(content: Content) -> some View {
    @Bindable var picker = picker
    content
      .posterContextActions(bookmarking: picker)
      .sheet(item: $picker.target, onDismiss: {
        if didToggle {
          NotificationCenter.default.post(name: .bookmarksChanged, object: nil)
          onBookmarksChanged?()
        }
        didToggle = false
      }) { item in
        BookmarkFoldersSheet(itemTitle: item.localizedTitle,
                             folderTitle: BookmarkFolderTitle.localized,
                             load: { try await contentService.fetchBookmarkFolders(forItem: item.id) },
                             toggle: { folderId, isMember in
                               didToggle = true
                               return try await contentService.setBookmark(item: item.id, folder: folderId, isMember: isMember)
                             })
          .presentationDetents([.medium, .large])
      }
  }
}
