//
//  PosterGrid.swift
//
//  One poster grid for the catalog and Bookmarks: about eight posters across an iPad in landscape, three on a phone.
//

import SwiftUI

enum PosterGrid {
  static let columns = [GridItem(.adaptive(minimum: 96), spacing: 14, alignment: .top)]
  static let rowSpacing: CGFloat = 18
}
