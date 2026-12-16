//
//  ShelfScrollClip.swift
//

import SwiftUI

public extension View {
  /// For a horizontal shelf or chip row: shadows, glass and lifted cards may spill above and below the scroll view,
  /// but nothing is drawn past its leading and trailing edges. With the iPad's sidebar open the content starts at
  /// the sidebar's edge; plain `.scrollClipDisabled()` let the cards slide under the sidebar.
  /// A clip rectangle, not a mask: no off-screen pass, and glass inside keeps its look.
  func shelfScrollClip(verticalOverflow: CGFloat = 60) -> some View {
    scrollClipDisabled()
      .clipShape(VerticalOverflowRect(overflow: verticalOverflow))
  }
}

/// The view's bounds, grown by `overflow` above and below.
struct VerticalOverflowRect: Shape {
  var overflow: CGFloat

  func path(in rect: CGRect) -> Path {
    Path(rect.insetBy(dx: 0, dy: -overflow))
  }
}
