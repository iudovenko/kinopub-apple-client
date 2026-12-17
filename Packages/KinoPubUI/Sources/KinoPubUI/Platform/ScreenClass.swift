//
//  ScreenClass.swift
//  KinoPubUI
//
//  «A phone screen» (docs/specs/foldable.md §2): portrait lock and the rotate button belong to small screens, not
//  to the phone idiom. The foldable's inner display is a phone idiom with an iPad-sized screen.
//

import CoreGraphics

public enum ScreenClass {
  /// Short side below this is a phone screen: iPhones (402–440 pt) and a foldable's outer display (466 pt); its
  /// inner display (669 pt) and iPads are not.
  public static let phoneShortSideLimit: CGFloat = 600

  public static func isPhoneScreen(isPhoneIdiom: Bool, screenSize: CGSize) -> Bool {
    isPhoneIdiom && min(screenSize.width, screenSize.height) < phoneShortSideLimit
  }
}
