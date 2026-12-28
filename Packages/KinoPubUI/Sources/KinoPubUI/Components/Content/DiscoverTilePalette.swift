//
//  DiscoverTilePalette.swift
//  KinoPubUI
//
//  Colours of a TV's genre and kind tiles (docs/specs/tvos-1.3.md §7): muted gradients, neighbours apart, and no hue
//  in the green band, where the tiles would argue with the green accent (✓, progress).
//

import SwiftUI

public enum DiscoverTilePalette {
  /// Hue, saturation, brightness.
  public struct HSB: Equatable, Sendable {
    public let hue: Double
    public let saturation: Double
    public let brightness: Double
  }

  /// Hues left out: the accent's green.
  public static let excludedHues: ClosedRange<Double> = 0.22...0.45
  /// In this order along a row: blue, rose, orange, violet, teal, red, azure, magenta, amber.
  public static let hues: [Double] = [0.60, 0.96, 0.08, 0.75, 0.50, 0.02, 0.55, 0.85, 0.13]

  /// The tile's gradient from the top leading corner to the bottom trailing one.
  public static func colors(at index: Int) -> (top: HSB, bottom: HSB) {
    let hue = hues[((index % hues.count) + hues.count) % hues.count]
    return (HSB(hue: hue, saturation: 0.35, brightness: 0.42), HSB(hue: hue, saturation: 0.45, brightness: 0.20))
  }

  public static func gradient(at index: Int) -> LinearGradient {
    let (top, bottom) = colors(at: index)
    return LinearGradient(colors: [Color(hue: top.hue, saturation: top.saturation, brightness: top.brightness),
                                   Color(hue: bottom.hue, saturation: bottom.saturation, brightness: bottom.brightness)],
                          startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}
