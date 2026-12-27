//
//  PosterGrid.swift
//
//  One poster grid for the catalog and Bookmarks: five posters across an iPad in landscape, four in portrait, two
//  on a phone.
//

import SwiftUI
import KinoPubUI

enum PosterGrid {
  /// Phone: two across. iPad: columns at least 180 pt (five in landscape, four in portrait), so the poster carries
  /// both scores on one line (the ratings mockup).
  static func columns(_ sizeClass: UserInterfaceSizeClass?, metrics: ChromeMetrics) -> [GridItem] {
    // A TV: posters of the shelves' size, with room for the focus lift.
    if let minimum = metrics.posterGridMinimum {
      return [GridItem(.adaptive(minimum: minimum), spacing: metrics.posterGridSpacing ?? 14, alignment: .top)]
    }
    if sizeClass == .compact {
      // Two big ones, so the covers are what the page is about.
      return Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: metrics.posterGridColumns)
    }
    return [GridItem(.adaptive(minimum: 180), spacing: 14, alignment: .top)]
  }
  static func rowSpacing(_ sizeClass: UserInterfaceSizeClass?, metrics: ChromeMetrics) -> CGFloat {
    metrics.posterGridRowSpacing ?? (sizeClass == .compact ? 20 : 22)
  }
}
