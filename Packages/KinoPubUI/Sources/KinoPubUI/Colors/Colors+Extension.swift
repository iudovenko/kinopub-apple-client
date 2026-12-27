//
//  Color+Extension.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
  /// App palette. Surfaces and text follow the system semantic colors (light/dark, increased contrast),
  /// only the accent colors are brand-specific (defined in code: no dependency on the package's asset bundle).
  public struct KinoPub {
    public static let accent = Color(red: 0x6B / 255, green: 0xC7 / 255, blue: 0x88 / 255)
    /// How far a title or an episode is watched: the lines on cards and pages.
    public static let watchProgress = Color.white
    public static let accentRed = Color(red: 0xD9 / 255, green: 0x53 / 255, blue: 0x4F / 255)
    public static let accentBlue = Color(red: 0x04 / 255, green: 0x73 / 255, blue: 0xD8 / 255)
    public static let text = Color.primary
    public static let subtitle = Color.secondary

#if os(tvOS)
    // tvOS has no system background / fill colors; the app is dark only, so the dark values are spelled out.
    public static let background = Color.black
    public static let selectionBackground = Color(white: 0.11)
    public static let skeleton = Color(white: 1, opacity: 0.16)
    public static let fill = Color(white: 1, opacity: 0.12)
#elseif canImport(UIKit)
    public static let background = Color(uiColor: .systemBackground)
    public static let selectionBackground = Color(uiColor: .secondarySystemBackground)
    public static let skeleton = Color(uiColor: .secondarySystemFill)
    /// Background of an inactive chip / control.
    public static let fill = Color(uiColor: .tertiarySystemFill)
#else
    public static let background = Color(nsColor: .windowBackgroundColor)
    public static let selectionBackground = Color(nsColor: .controlBackgroundColor)
    public static let skeleton = Color(nsColor: .quaternaryLabelColor)
    public static let fill = Color(nsColor: .quaternaryLabelColor)
#endif
  }
}
