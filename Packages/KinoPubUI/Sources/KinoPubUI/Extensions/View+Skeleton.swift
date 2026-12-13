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
}
