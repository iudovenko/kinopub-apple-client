//
//  ScreenInset.swift
//
//  The left and right margin of every screen's content: 20 pt on an iPad, where the system's large titles stand,
//  16 pt on a phone. Set once at the root so titles, chips, shelves and grids line up.
//

import SwiftUI
import KinoPubUI

extension EnvironmentValues {
  @Entry var screenInset: CGFloat = 16
}

extension View {
  /// Sets the kind of screen for everything below, with its margin (docs/specs/tvos.md §3).
  func platformChrome(_ chrome: PlatformChrome) -> some View {
    environment(\.platformChrome, chrome)
      .environment(\.screenInset, chrome.metrics.screenInset)
  }
}
