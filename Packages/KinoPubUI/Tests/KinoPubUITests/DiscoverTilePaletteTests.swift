import XCTest
@testable import KinoPubUI

/// The genre tiles' colours (docs/specs/tvos-1.3.md §7).
final class DiscoverTilePaletteTests: XCTestCase {
  func testNoHueInTheGreenBand() {
    for index in 0..<40 {
      let (top, bottom) = DiscoverTilePalette.colors(at: index)
      XCTAssertFalse(DiscoverTilePalette.excludedHues.contains(top.hue), "Tile \(index): \(top.hue)")
      XCTAssertFalse(DiscoverTilePalette.excludedHues.contains(bottom.hue), "Tile \(index): \(bottom.hue)")
    }
  }

  func testNeighboursDiffer() {
    for index in 0..<40 {
      XCTAssertNotEqual(DiscoverTilePalette.colors(at: index).top.hue, DiscoverTilePalette.colors(at: index + 1).top.hue,
                        "Tiles \(index) and \(index + 1)")
    }
  }

  func testMutedGradient() {
    let (top, bottom) = DiscoverTilePalette.colors(at: 3)
    XCTAssertEqual(top.saturation, 0.35); XCTAssertEqual(bottom.saturation, 0.45)
    XCTAssertEqual(top.brightness, 0.42); XCTAssertEqual(bottom.brightness, 0.20)
  }
}
