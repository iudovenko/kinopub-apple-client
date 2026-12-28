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

  /// A TV: the content runs under the overscan margin to the screen's edges and keeps only its own `screenInset`;
  /// inside the margin it had both (80 + 80), and the tabs did not line up with Home. Nothing changes elsewhere.
  func fullBleedContent(_ isEnabled: Bool = true) -> some View {
    modifier(FullBleedContent(isEnabled: isEnabled))
  }
}

private struct FullBleedContent: ViewModifier {
  let isEnabled: Bool
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    content.ignoresSafeArea(.container, edges: isEnabled && metrics.fullBleedFeed ? .horizontal : [])
  }
}
