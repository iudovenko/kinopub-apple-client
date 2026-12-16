//
//  ScreenInset.swift
//
//  The left and right margin of every screen's content: 20 pt on an iPad, where the system's large titles stand,
//  16 pt on a phone. Set once at the root so titles, chips, shelves and grids line up.
//

import SwiftUI

extension EnvironmentValues {
  @Entry var screenInset: CGFloat = 16
}
