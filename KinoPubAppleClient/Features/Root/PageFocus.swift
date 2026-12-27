//
//  PageFocus.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI

/// Where the focus is on a page of shelves (a TV). Down must lead to the next shelf's cards, but its «Все ›» is
/// closer: a header offers it only while the focus is on that shelf (see `ShelfHeader`). In an object: only the
/// headers follow it, not the page.
@MainActor
@Observable
final class PageFocus {
  var isOnHero = false
  /// The shelf whose card had the focus last.
  var shelf: UUID?

  func allowsSeeAll(of id: UUID?) -> Bool {
    if isOnHero { return false }
    guard let shelf, let id else { return true }
    return shelf == id
  }
}

extension EnvironmentValues {
  /// nil on a page that does not follow the focus.
  @Entry var pageFocus: PageFocus?
  /// The shelf a card or a header belongs to.
  @Entry var shelfID: UUID?
}

extension View {
  /// One shelf: its header and its cards.
  func shelfArea() -> some View { modifier(ShelfArea()) }

  /// Inside a card button's label: tells the page which shelf has the focus.
  func reportsShelfFocus() -> some View { modifier(ShelfFocusReporter()) }
}

private struct ShelfArea: ViewModifier {
  @State private var id = UUID()

  func body(content: Content) -> some View {
    content.environment(\.shelfID, id)
  }
}

private struct ShelfFocusReporter: ViewModifier {
  @Environment(\.pageFocus) private var pageFocus
  @Environment(\.shelfID) private var shelfID

  func body(content: Content) -> some View {
    content.onButtonFocus { pageFocus?.shelf = shelfID }
  }
}
