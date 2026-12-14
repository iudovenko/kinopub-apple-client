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
  /// only the accent colors are brand-specific.
  public struct KinoPub {
    public static let accent = Color("accent_color", bundle: .module)
    public static let accentRed = Color("accent_red_color", bundle: .module)
    public static let accentBlue = Color("accent_blue_color", bundle: .module)
    public static let text = Color.primary
    public static let subtitle = Color.secondary

#if canImport(UIKit)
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
