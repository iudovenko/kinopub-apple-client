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

/// An extra menu entry a screen can add (e.g. "Mark as watched").
public struct PosterContextAction: Identifiable {
  public let id: String
  public let title: LocalizedStringKey
  public let systemImage: String
  public let role: ButtonRole?
  public let handler: () -> Void

  public init(id: String, title: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil,
              handler: @escaping () -> Void) {
    self.id = id
    self.title = title
    self.systemImage = systemImage
    self.role = role
    self.handler = handler
  }

  var titleAction: TitleAction {
    .custom(id, title, systemImage, role: role, handler)
  }
}

/// Callbacks of the poster menu. A `nil` callback hides its entry.
public struct PosterContextActions {
  public var addToBookmarks: ((MediaItem) -> Void)?
  public var additional: ((MediaItem) -> [PosterContextAction])?

  public init(addToBookmarks: ((MediaItem) -> Void)? = nil,
              additional: ((MediaItem) -> [PosterContextAction])? = nil) {
    self.addToBookmarks = addToBookmarks
    self.additional = additional
  }

  /// Public web page of a title, used for sharing.
  public static func shareURL(forItemID id: Int) -> URL {
    URL(string: "https://kino.pub/item/view/\(id)")!
  }

  /// The whole menu of a poster.
  public func menu(for item: MediaItem) -> TitleMenu {
    TitleMenu(subject: TitleSubject(item), idPrefix: "poster",
              addToBookmarks: addToBookmarks.map { add in { add(item) } },
              shareURL: Self.shareURL(forItemID: item.id),
              extras: (additional?(item) ?? []).map(\.titleAction))
  }
}

public extension EnvironmentValues {
  @Entry var posterContextActions = PosterContextActions()
}

public extension View {
  /// Installs the poster menu callbacks for every poster card below this view.
  func posterContextActions(addToBookmarks: ((MediaItem) -> Void)? = nil,
                            additional: ((MediaItem) -> [PosterContextAction])? = nil) -> some View {
    environment(\.posterContextActions, PosterContextActions(addToBookmarks: addToBookmarks, additional: additional))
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
