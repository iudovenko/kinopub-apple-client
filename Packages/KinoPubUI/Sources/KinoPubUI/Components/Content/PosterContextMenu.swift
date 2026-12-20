//
//  PosterContextMenu.swift
//  KinoPubUI
//
//  Long-press menu of a poster card: the shared title actions (`TitleActions`: «Открыть страницу», «Выбрать
//  серию»), then «В закладки…», «Поделиться» and any entries a screen adds. Screens provide the callbacks through
//  the environment (`posterContextActions`), so every `ContentItemView` below gets the same menu without changing
//  the grids that build the cards. Opening a title needs nothing from the screen: it is the root's `titleNavigation`.
//

import SwiftUI
import KinoPubBackend

/// What «В закладки…» calls (the app's folder picker).
@MainActor
public protocol PosterBookmarking: AnyObject {
  func addToBookmarks(_ item: MediaItem)
}

/// What the poster menu needs from the screen. No handler hides «В закладки…». Equal when it is the same handler.
public struct PosterContextActions: Equatable {
  private let bookmarking: PosterBookmarking?
  private let bookmarkingID: ObjectIdentifier?

  public init(bookmarking: PosterBookmarking? = nil) {
    self.bookmarking = bookmarking
    self.bookmarkingID = bookmarking.map(ObjectIdentifier.init)
  }

  /// Public web page of a title, used for sharing.
  public static func shareURL(forItemID id: Int) -> URL {
    URL(string: "https://kino.pub/item/view/\(id)")!
  }

  /// The whole menu of a poster.
  @MainActor
  public func menu(for item: MediaItem) -> TitleMenu {
    TitleMenu(subject: TitleSubject(item), idPrefix: "poster",
              addToBookmarks: bookmarking.map { handler in { handler.addToBookmarks(item) } },
              shareURL: Self.shareURL(forItemID: item.id),
              extras: [])
  }

  public static func == (lhs: PosterContextActions, rhs: PosterContextActions) -> Bool {
    lhs.bookmarkingID == rhs.bookmarkingID
  }
}

public extension EnvironmentValues {
  @Entry var posterContextActions = PosterContextActions()
}

public extension View {
  /// Installs the poster menu for every poster card below this view.
  func posterContextActions(bookmarking: PosterBookmarking?) -> some View {
    environment(\.posterContextActions, PosterContextActions(bookmarking: bookmarking))
  }

  /// Attaches the poster menu for `item` (disabled for skeleton placeholders).
  func posterContextMenu(for item: MediaItem, isEnabled: Bool = true) -> some View {
    modifier(PosterContextMenuModifier(item: item, isEnabled: isEnabled))
  }
}

private struct PosterContextMenuModifier: ViewModifier {
  let item: MediaItem
  let isEnabled: Bool
  @Environment(\.posterContextActions) private var actions

  func body(content: Content) -> some View {
    content.titleActions(actions.menu(for: item), isEnabled: isEnabled)
  }
}
