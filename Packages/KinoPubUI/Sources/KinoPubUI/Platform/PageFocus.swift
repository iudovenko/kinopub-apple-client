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
  /// The shelf whose card had the focus last.
  public var shelf: UUID?

  public init() {}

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

  /// Inside a card button's label: tells the page which shelf has the focus.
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

  func body(content: Content) -> some View {
    content.onButtonFocus { if pageFocus?.shelf != shelfID { pageFocus?.shelf = shelfID } }
  }
}

private struct ShelfLeaver: ViewModifier {
  @Environment(\.pageFocus) private var pageFocus

  func body(content: Content) -> some View {
    content.onButtonFocus { if pageFocus?.shelf != nil { pageFocus?.shelf = nil } }
  }
}
