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
    if sizeClass == .compact {
      // Exactly three (about 116 pt on a 402 pt phone), as on kino.watch.
      return Array(repeating: GridItem(.flexible(), spacing: 11, alignment: .top), count: 3)
    }
    return [GridItem(.adaptive(minimum: 180), spacing: 14, alignment: .top)]
  }
  static func rowSpacing(_ sizeClass: UserInterfaceSizeClass?) -> CGFloat { sizeClass == .compact ? 16 : 18 }
}
