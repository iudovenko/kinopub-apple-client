//
//  PageFocus.swift
//  KinoPubUI
//
//  Where the focus is on a page of shelves (a TV, `ChromeMetrics.seeAllFollowsFocus`). Down from a shelf must lead to
//  the next shelf's cards, but its «Все ›» is closer: a shelf header offers «Все ›» only while the focus is in that
//  shelf's cards, and none while it is on Home's banner (docs/specs/tvos-1.3.md §4).
//

import SwiftUI

/// Whether a shelf shows its «Все ›». Pure, so `swift test` covers it.
public enum ShelfSeeAllPolicy {
  /// `isOnHero`: the focus is on the page's banner. `focused`: the shelf whose card has the focus; nil before any
  /// card had it and once it moved on to the page's controls (Обзор's chips), so no shelf shows it then.
  /// `shelf`: the shelf asking; nil for a header outside any shelf area, which always shows it.
  public static func allowsSeeAll(isOnHero: Bool, focused: UUID?, shelf: UUID?) -> Bool {
    if isOnHero { return false }
    guard let shelf else { return true }
    return focused == shelf
  }
}

/// The page's focus, in an object: only the headers follow it, not the page.
@MainActor
@Observable
public final class PageFocus {
  public var isOnHero = false
  /// Home's banner took the focus at launch. Kept here, with the page: the banner sits in a lazy stack and loses its
  /// own state once scrolled away, and it would pull the focus up to itself again on the way back from a pushed page.
  @ObservationIgnored public var heroTookFocus = false
  /// A page is pushed over this one: the focus left for it, not for the tab bar, so the shelf keeps its «Все ›» and
  /// Back can return the focus to it (a hidden, disabled «Все ›» could not take it, and the system put it elsewhere).
  @ObservationIgnored public var isCovered = false
  /// The shelf whose card (or «Все ›») has the focus.
  public var shelf: UUID?
  /// The reporters (cards, «Все ›») that have the focus now: the system tells the old one it lost the focus and the
  /// new one it got it in either order.
  @ObservationIgnored private var holders: Set<UUID> = []
  @ObservationIgnored private let settle: Duration

  /// `settle`: how long the page waits, once no card holds the focus, for something on it to take it again.
  public init(settle: Duration = .milliseconds(150)) {
    self.settle = settle
  }

  /// The reporter `holder`, a card or «Все ›» of `shelf`, took the focus.
  public func enter(_ shelf: UUID?, holder: UUID) {
    holders.insert(holder)
    if self.shelf != shelf { self.shelf = shelf }
  }

  /// A control of the page above the shelves (Обзор's chips) took the focus: no shelf has it.
  public func leaveShelves() {
    holders.removeAll()
    if shelf != nil { shelf = nil }
  }

  /// The reporter `holder` lost the focus. When no card has taken it meanwhile, the focus went off the page (up to
  /// the tab bar): no shelf has it then.
  public func leave(holder: UUID) {
    holders.remove(holder)
    guard holders.isEmpty else { return }
    let settle = settle
    Task { [weak self] in
      try? await Task.sleep(for: settle)
      guard let self, self.holders.isEmpty, self.shelf != nil, !self.isCovered else { return }
      self.shelf = nil
    }
  }

  public func allowsSeeAll(of id: UUID?) -> Bool {
    ShelfSeeAllPolicy.allowsSeeAll(isOnHero: isOnHero, focused: shelf, shelf: id)
  }
}

public extension EnvironmentValues {
  /// nil on a page that does not follow the focus (iPhone, iPad, Mac).
  @Entry var pageFocus: PageFocus?
  /// The shelf a card or a header belongs to.
  @Entry var shelfID: UUID?
}

public extension View {
  /// One shelf: its header and its cards. `isEnabled: false` leaves the cards in the caller's area.
  func shelfArea(_ isEnabled: Bool = true) -> some View { modifier(ShelfArea(isEnabled: isEnabled)) }

  /// Inside a card button's label (and «Все ›»): tells the page which shelf has the focus, and when it left the page.
  func reportsShelfFocus() -> some View { modifier(ShelfFocusReporter()) }

  /// Inside the label of a page control above the shelves (Обзор's chips): in focus, no shelf has it any more.
  func leavesShelves() -> some View { modifier(ShelfLeaver()) }
}

private struct ShelfArea: ViewModifier {
  let isEnabled: Bool
  @State private var id = UUID()
  @Environment(\.shelfID) private var outer

  func body(content: Content) -> some View {
    content.environment(\.shelfID, isEnabled ? id : outer)
  }
}

private struct ShelfFocusReporter: ViewModifier {
  @Environment(\.pageFocus) private var pageFocus
  @Environment(\.shelfID) private var shelfID
  @State private var id = UUID()

  func body(content: Content) -> some View {
    content.onButtonFocusChange { focused in
      if focused { pageFocus?.enter(shelfID, holder: id) } else { pageFocus?.leave(holder: id) }
    }
  }
}

private struct ShelfLeaver: ViewModifier {
  @Environment(\.pageFocus) private var pageFocus

  func body(content: Content) -> some View {
    content.onButtonFocus { pageFocus?.leaveShelves() }
  }
}
