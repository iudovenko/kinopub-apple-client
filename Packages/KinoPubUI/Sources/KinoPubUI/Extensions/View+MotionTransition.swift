//
//  View+MotionTransition.swift
//  KinoPubUI
//

import SwiftUI

public extension View {
  /// `transition(_:)` that becomes a plain fade when Reduce Motion is on: banners and bars that slide or zoom in
  /// only fade then (HIG, Motion).
  func motionTransition(_ transition: AnyTransition) -> some View {
    modifier(MotionTransition(transition: transition))
  }

  /// DEBUG `-forceReduceMotion YES`: the reduced variant for the whole window, so UI tests see it (the system value
  /// cannot be set from inside the app).
  func forcedReduceMotion(_ on: Bool) -> some View {
    environment(\.forcesReduceMotion, on)
  }
}

public extension EnvironmentValues {
  /// Treat Reduce Motion as on (`forcedReduceMotion`). Read `reducesMotion` with the system value instead of either.
  @Entry var forcesReduceMotion = false
}

/// Reduce Motion as the app sees it: the system setting or the DEBUG switch.
@propertyWrapper
public struct ReducesMotion: DynamicProperty {
  @Environment(\.accessibilityReduceMotion) private var system
  @Environment(\.forcesReduceMotion) private var forced
  public init() {}
  public var wrappedValue: Bool { system || forced }
}

private struct MotionTransition: ViewModifier {
  let transition: AnyTransition
  @ReducesMotion private var reduceMotion: Bool

  func body(content: Content) -> some View {
    content.transition(reduceMotion ? .opacity : transition)
  }
}
