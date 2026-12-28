//
//  TitleActions.swift
//  KinoPubUI
//
//  One definition of what can be done with a title from any card: «Открыть страницу», «Выбрать серию» (series),
//  then whatever the screen adds (Убрать, Удалить…). The long press, the «⋯» menu and the VoiceOver actions all
//  render the same list, so a screen cannot have an entry in one of them and forget it in another.
//  Navigation comes from the environment (`titleNavigation`, installed once at the root), not from each screen.
//

import SwiftUI
import KinoPubBackend

/// The title a card stands for.
public struct TitleSubject: Hashable {
  public let id: Int
  public let isSeries: Bool
  public let title: String
  /// Something of it was watched (Continue): «Выбрать другую серию» instead of «Выбрать серию».
  public var isStarted: Bool
  /// The loaded title when the card has it (posters): its page opens at once instead of loading by id.
  public var item: MediaItem?

  public init(id: Int, isSeries: Bool, title: String, isStarted: Bool = false) {
    self.id = id
    self.isSeries = isSeries
    self.title = title
    self.isStarted = isStarted
  }

  public init(_ item: MediaItem) {
    self.init(id: item.id, isSeries: Self.isSeries(type: item.type), title: item.localizedTitle)
    self.item = item
  }

  /// By type, not `MediaItem.isSeries` (that one is true for catalog items that carry no seasons at all).
  public static func isSeries(type: String?) -> Bool {
    ["serial", "docuserial", "tvshow"].contains(type ?? "")
  }
}

/// One menu entry.
public struct TitleAction: Identifiable {
  public enum Kind {
    case button(() -> Void)
    case share(URL)
  }

  /// Also the tail of the accessibility identifier: «<prefix>.<id>».
  public let id: String
  public let title: LocalizedStringKey
  public let systemImage: String
  public let role: ButtonRole?
  public let kind: Kind

  public init(id: String, title: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, kind: Kind) {
    self.id = id
    self.title = title
    self.systemImage = systemImage
    self.role = role
    self.kind = kind
  }

  /// A screen-specific entry (Убрать, Удалить…).
  public static func custom(_ id: String, _ title: LocalizedStringKey, _ systemImage: String,
                            role: ButtonRole? = nil, _ run: @escaping () -> Void) -> TitleAction {
    TitleAction(id: id, title: title, systemImage: systemImage, role: role, kind: .button(run))
  }
}

/// What performs «Открыть страницу» and «Выбрать серию» (the app's navigation state).
@MainActor
public protocol TitleNavigator: AnyObject {
  func openPage(_ subject: TitleSubject)
  func chooseEpisode(_ subject: TitleSubject)
}

/// How «Открыть страницу» and «Выбрать серию» navigate; installed once above every tab's stack. Equal when it is
/// the same navigator, so re-rendering the root does not invalidate every card.
public struct TitleNavigation: Equatable {
  private weak var navigator: TitleNavigator?
  private let navigatorID: ObjectIdentifier?

  public init(_ navigator: TitleNavigator) {
    self.navigator = navigator
    self.navigatorID = ObjectIdentifier(navigator)
  }

  private init() {
    navigator = nil
    navigatorID = nil
  }

  /// Not installed (previews): the entries do nothing. UI tests catch a screen left outside the root.
  public static let unset = TitleNavigation()

  @MainActor public func openPage(_ subject: TitleSubject) { navigator?.openPage(subject) }
  @MainActor public func chooseEpisode(_ subject: TitleSubject) { navigator?.chooseEpisode(subject) }

  public static func == (lhs: TitleNavigation, rhs: TitleNavigation) -> Bool { lhs.navigatorID == rhs.navigatorID }
}

public extension EnvironmentValues {
  @Entry var titleNavigation: TitleNavigation = .unset
}

/// What a card declares; every surface renders from this one value.
public struct TitleMenu {
  public let subject: TitleSubject
  /// First part of the entries' accessibility identifiers ("continueWatching", "newEpisodes", "poster", …).
  public let idPrefix: String
  /// Posters only: «В закладки…».
  public var addToBookmarks: (() -> Void)?
  /// Posters only: «Поделиться».
  public var shareURL: URL?
  /// Screen-specific entries, always after the common ones.
  public var extras: [TitleAction]

  public init(subject: TitleSubject, idPrefix: String, addToBookmarks: (() -> Void)? = nil, shareURL: URL? = nil,
              extras: [TitleAction] = []) {
    self.subject = subject
    self.idPrefix = idPrefix
    self.addToBookmarks = addToBookmarks
    self.shareURL = shareURL
    self.extras = extras
  }
}

public enum TitleActions {
  /// The single list. The common entries come first and cannot be left out; extras come last.
  @MainActor
  public static func make(_ menu: TitleMenu, navigation: TitleNavigation) -> [TitleAction] {
    let subject = menu.subject
    var list: [TitleAction] = [
      .custom("openPage", "Continue_OpenPage", "info.circle") { navigation.openPage(subject) }
    ]
    if subject.isSeries {
      list.append(.custom("chooseEpisode", subject.isStarted ? "Continue_ChooseEpisode" : "Title_ChooseEpisode",
                          "list.bullet") { navigation.chooseEpisode(subject) })
    }
    if let add = menu.addToBookmarks {
      list.append(.custom("addToBookmarks", "Poster_AddToBookmarks", "bookmark", add))
    }
    if let url = menu.shareURL {
      list.append(TitleAction(id: "share", title: "MediaItem_Share", systemImage: "square.and.arrow.up",
                              kind: .share(url)))
    }
    return list + menu.extras
  }

  public static func identifier(_ menu: TitleMenu, _ action: TitleAction) -> String {
    "\(menu.idPrefix).\(action.id)"
  }
}

/// The rows, shared by the long press and «⋯».
private struct TitleActionItems: View {
  let menu: TitleMenu
  let actions: [TitleAction]

  var body: some View {
    ForEach(actions) { action in
      switch action.kind {
      case .button(let run):
        Button(role: action.role, action: run) { Label(action.title, systemImage: action.systemImage) }
          .destructiveTint(action.role)
          .accessibilityIdentifier(TitleActions.identifier(menu, action))
      case .share(let url):
#if os(tvOS)
        // No sharing on a TV.
        let _ = url
#else
        ShareLink(item: url, subject: Text(verbatim: menu.subject.title)) {
          Label(action.title, systemImage: action.systemImage)
        }
        .accessibilityIdentifier(TitleActions.identifier(menu, action))
#endif
      }
    }
  }
}

public extension View {
  /// The long press and the VoiceOver actions of a card, from one list. One per element: a nested
  /// `contextMenu` wins over an outer one.
  func titleActions(_ menu: TitleMenu, isEnabled: Bool = true) -> some View {
    modifier(TitleActionsModifier(menu: menu, isEnabled: isEnabled))
  }
}

private struct TitleActionsModifier: ViewModifier {
  let menu: TitleMenu
  let isEnabled: Bool
  @Environment(\.titleNavigation) private var navigation

  func body(content: Content) -> some View {
    if isEnabled {
      let actions = TitleActions.make(menu, navigation: navigation)
      content
        .contextMenu { TitleActionItems(menu: menu, actions: actions) }
        .accessibilityActions {
          ForEach(actions) { action in
            if case .button(let run) = action.kind {
              Button(action.title, action: run)
            }
          }
        }
    } else {
      content
    }
  }
}

/// «⋯»: the same list as the long press. Screens give only the label (and their identifier on the result).
public struct TitleActionsMenu<MenuLabel: View>: View {
  let menu: TitleMenu
  let label: MenuLabel
  @Environment(\.titleNavigation) private var navigation

  public init(_ menu: TitleMenu, @ViewBuilder label: () -> MenuLabel) {
    self.menu = menu
    self.label = label()
  }

  public var body: some View {
    Menu {
      TitleActionItems(menu: menu, actions: TitleActions.make(menu, navigation: navigation))
    } label: {
      label
    }
  }
}
