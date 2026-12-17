//
//  EpisodesSheetLayout.swift
//  KinoPubPlayer
//
//  The upright phone's episodes sheet (docs/specs/foldable.md §6): while it is open the video moves to the top
//  edge and the sheet takes the rest, so a short screen (a foldable folded, 678 pt) still shows the whole video.
//

import CoreGraphics

public enum EpisodesSheetLayout {
  public static let minimumHeight: CGFloat = 300
  public static let maximumShare: CGFloat = 0.57
  public static let gapUnderVideo: CGFloat = 12

  /// The video's height at this width (16:9).
  public static func videoHeight(width: CGFloat) -> CGFloat { width * 9 / 16 }

  /// The sheet's height in `height` (from under the status bar to the bottom edge), with the video on top.
  public static func sheetHeight(height: CGFloat, width: CGFloat) -> CGFloat {
    let underVideo = height - videoHeight(width: width) - gapUnderVideo
    return max(minimumHeight, min(maximumShare * height, underVideo))
  }
}
