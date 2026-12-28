//
//  ChipFlow.swift
//  KinoPubAppleClient
//

import SwiftUI

/// Wraps its children onto as many rows as needed.
struct ChipFlow: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let frames = arrange(subviews, width: bounds.width).frames
    for (view, frame) in zip(subviews, frames) {
      view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                 proposal: ProposedViewSize(frame.size))
    }
  }

  /// Rounding slack. The flow reports the width of its widest row and is then placed in exactly that width: without
  /// the slack that row could wrap once more than was measured, and the flow would run over the view below it.
  private let tolerance: CGFloat = 0.5

  private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
    var frames: [CGRect] = []
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x + size.width > width + tolerance, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
      frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
      maxX = max(maxX, x + size.width)
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (CGSize(width: min(maxX, width), height: y + rowHeight), frames)
  }
}
