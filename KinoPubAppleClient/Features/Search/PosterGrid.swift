//
//  PosterGrid.swift
//
//  One poster grid for the catalog and Bookmarks: five posters across an iPad in landscape, four in portrait, three
//  on a phone.
//

import SwiftUI

enum PosterGrid {
  /// Phone: three across. iPad: columns at least 180 pt (five in landscape, four in portrait), so the poster carries
  /// both scores on one line (the ratings mockup).
  static func columns(_ sizeClass: UserInterfaceSizeClass?) -> [GridItem] {
    [GridItem(.adaptive(minimum: sizeClass == .compact ? 96 : 180), spacing: 14, alignment: .top)]
  }
  static let rowSpacing: CGFloat = 18
}
