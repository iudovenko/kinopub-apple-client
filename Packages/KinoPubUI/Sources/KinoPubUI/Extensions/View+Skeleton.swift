//
//  View+Skeleton.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import SwiftUI

/// Loading placeholder built on the system `redacted` API: the real layout stays in place (no jumping, no
/// misaligned bars) and nothing animates, so there is no flicker. Interaction is disabled while loading.
struct SkeletonModifier: ViewModifier {
  let enabled: Bool

  func body(content: Content) -> some View {
    content
      .redacted(reason: enabled ? .placeholder : [])
      .allowsHitTesting(!enabled)
      .accessibilityHidden(enabled)
  }
}

public extension View {
  /// - Parameter size: kept for source compatibility, the placeholder uses the view's own layout.
  func skeleton(enabled: Bool, size: CGSize? = nil) -> some View {
    modifier(SkeletonModifier(enabled: enabled))
  }

  func multilineSkeleton(enabled: Bool, size: CGSize? = nil) -> some View {
    modifier(SkeletonModifier(enabled: enabled))
  }

  /// A section's loading skeleton: no taps, no focus on a TV, and one accessibility element instead of the blank
  /// shapes: «<title>, Загрузка…» under `identifier` (VoiceOver hears what is coming, UI tests find it).
  func loadingPlaceholder(title: LocalizedStringKey, identifier: String) -> some View {
    allowsHitTesting(false)
      .inertPlaceholder(true)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(title))
      .accessibilityValue(Text("Loading_Value"))
      .accessibilityIdentifier(identifier)
  }
}

/// A blank rounded bar where a line of text will be (skeletons). Static, like the rest of the skeletons.
public struct SkeletonBar: View {
  let width: CGFloat?
  let height: CGFloat

  public init(width: CGFloat? = nil, height: CGFloat) {
    self.width = width
    self.height = height
  }

  public var body: some View {
    Capsule()
      .fill(Color.white.opacity(0.12))
      .frame(width: width, height: height)
  }
}
