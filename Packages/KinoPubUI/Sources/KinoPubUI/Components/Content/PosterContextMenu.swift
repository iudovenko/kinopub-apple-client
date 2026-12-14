//
//  PosterContextMenu.swift
//  KinoPubUI
//
//  Long-press menu of a poster card: Open, Add to Bookmarks…, Share and any actions a screen adds.
//  Screens provide the callbacks through the environment (`posterContextActions`), so every `ContentItemView`
//  below gets the same menu without changing the grids that build the cards.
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
}

/// Callbacks of the poster menu. A `nil` callback hides its entry; Share is always available.
public struct PosterContextActions {
  public var open: ((MediaItem) -> Void)?
  public var addToBookmarks: ((MediaItem) -> Void)?
  public var additional: ((MediaItem) -> [PosterContextAction])?

  public init(open: ((MediaItem) -> Void)? = nil,
              addToBookmarks: ((MediaItem) -> Void)? = nil,
              additional: ((MediaItem) -> [PosterContextAction])? = nil) {
    self.open = open
    self.addToBookmarks = addToBookmarks
    self.additional = additional
  }

  /// Public web page of a title, used for sharing.
  public static func shareURL(forItemID id: Int) -> URL {
    URL(string: "https://kino.pub/item/view/\(id)")!
  }
}

private struct PosterContextActionsKey: EnvironmentKey {
  static let defaultValue = PosterContextActions()
}

public extension EnvironmentValues {
  var posterContextActions: PosterContextActions {
    get { self[PosterContextActionsKey.self] }
    set { self[PosterContextActionsKey.self] = newValue }
  }
}

public extension View {
  /// Installs the poster menu callbacks for every poster card below this view.
  func posterContextActions(open: ((MediaItem) -> Void)? = nil,
                            addToBookmarks: ((MediaItem) -> Void)? = nil,
                            additional: ((MediaItem) -> [PosterContextAction])? = nil) -> some View {
    environment(\.posterContextActions, PosterContextActions(open: open, addToBookmarks: addToBookmarks,
                                                             additional: additional))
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
    if isEnabled {
      content.contextMenu { menu }
    } else {
      content
    }
  }

  @ViewBuilder
  private var menu: some View {
    if let open = actions.open {
      Button { open(item) } label: {
        Label("Poster_Open", systemImage: "arrow.up.right.square")
      }
    }
    if let addToBookmarks = actions.addToBookmarks {
      Button { addToBookmarks(item) } label: {
        Label("Poster_AddToBookmarks", systemImage: "bookmark")
      }
    }
    ShareLink(item: PosterContextActions.shareURL(forItemID: item.id),
              subject: Text(verbatim: item.localizedTitle)) {
      Label("MediaItem_Share", systemImage: "square.and.arrow.up")
    }
    if let extra = actions.additional?(item), !extra.isEmpty {
      Divider()
      ForEach(extra) { action in
        Button(role: action.role, action: action.handler) {
          Label(action.title, systemImage: action.systemImage)
        }
      }
    }
  }
}
