//
//  RingProgressStyle.swift
//  KinoPubUI
//

import SwiftUI

/// A thin arc with a fading tail that runs along a faint ring.
public struct LoadingRing: View {
  private let lineWidth: CGFloat
  /// Seconds for one turn.
  private let period: Double

  public init(lineWidth: CGFloat, period: Double = 1.1) {
    self.lineWidth = lineWidth
    self.period = period
  }

  public var body: some View {
    // By the clock, not a repeating animation: that one also animates every move of the view's container.
    TimelineView(.animation) { context in
      let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
      ZStack {
        Circle().strokeBorder(.tint.opacity(0.14), lineWidth: lineWidth)
        Circle()
          .inset(by: lineWidth / 2)
          .trim(from: 0.06, to: 0.72)
          .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
          .mask {
            AngularGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .white.opacity(0.35), location: 0.4),
                                    .init(color: .white, location: 0.72), .init(color: .white, location: 0.8),
                                    .init(color: .clear, location: 0.82)],
                            center: .center)
          }
          .rotationEffect(.degrees(turn * 360))
      }
    }
    .accessibilityHidden(true)
  }
}

/// A TV's «loading»: the ring instead of the system's petals; known progress keeps the system bar.
struct RingProgressStyle: ProgressViewStyle {
  @Environment(\.controlSize) private var controlSize

  func makeBody(configuration: Configuration) -> some View {
    if configuration.fractionCompleted != nil {
      ProgressView(configuration).progressViewStyle(.linear)
    } else {
      LoadingRing(lineWidth: diameter / 11)
        .frame(width: diameter, height: diameter)
    }
  }

  private var diameter: CGFloat {
    switch controlSize {
    case .mini, .small: 28
    case .large, .extraLarge: 88
    default: 64
    }
  }
}
