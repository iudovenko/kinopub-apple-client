//
//  PlatformAdapters.swift
//  KinoPubUI
//
//  One screen, the difference lives here (docs/specs/mac-architecture.md §3): screens call these instead of
//  `#if os` in their bodies.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
public typealias PlatformFont = UIFont
public typealias PlatformColor = UIColor
#else
import AppKit
public typealias PlatformFont = NSFont
public typealias PlatformColor = NSColor
#endif

public extension ToolbarItemPlacement {
  /// The navigation bar's trailing edge on iOS, the window toolbar's main slot on a Mac.
  static var primaryTrailing: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#else
    .primaryAction
#endif
  }

  /// The navigation bar's leading edge on iOS, the toolbar's navigation slot on a Mac.
  static var secondaryLeading: ToolbarItemPlacement {
#if os(iOS)
    .topBarLeading
#else
    .navigation
#endif
  }
}

public extension View {
  /// A small title in the navigation bar on iOS; a Mac always shows the title in the window toolbar.
  func inlineNavigationTitle() -> some View {
#if os(iOS)
    navigationBarTitleDisplayMode(.inline)
#else
    self
#endif
  }

  /// A large title that turns inline on scroll (iOS); nothing on a Mac.
  func largeNavigationTitle() -> some View {
#if os(iOS)
    navigationBarTitleDisplayMode(.large)
#else
    self
#endif
  }

  /// Hides the navigation bar on iOS. A Mac keeps its window toolbar: back and search live there.
  func hidesNavigationBar(_ hidden: Bool) -> some View {
#if os(iOS)
    toolbar(hidden ? .hidden : .automatic, for: .navigationBar)
#else
    self
#endif
  }

  /// The navigation bar's background visibility on iOS; nothing on a Mac.
  func navigationBarBackground(_ visibility: Visibility) -> some View {
#if os(iOS)
    toolbarBackgroundVisibility(visibility, for: .navigationBar)
#else
    self
#endif
  }
}

public extension View {
  /// A list in selection mode (`editMode` on iOS); a Mac list selects without one.
  func listEditing(_ isEditing: Bool) -> some View {
#if os(iOS)
    environment(\.editMode, .constant(isEditing ? .active : .inactive))
#else
    self
#endif
  }

  /// A menu stays open after a pick on iOS (toggling several folders); a Mac closes it, as its menus do.
  func keepsMenuOpenOnAction() -> some View {
#if os(iOS)
    menuActionDismissBehavior(.disabled)
#else
    self
#endif
  }

  /// The gap between list rows on iOS; a Mac keeps its own.
  func rowSpacing(_ spacing: CGFloat) -> some View {
#if os(iOS)
    listRowSpacing(spacing)
#else
    self
#endif
  }
}

public extension Color {
  /// A platform color (`UIColor` / `NSColor`) as a SwiftUI color.
  init(platform color: PlatformColor) {
#if canImport(UIKit)
    self.init(uiColor: color)
#else
    self.init(nsColor: color)
#endif
  }
}
