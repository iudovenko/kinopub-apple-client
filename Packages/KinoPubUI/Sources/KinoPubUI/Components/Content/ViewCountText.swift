//
//  ViewCountText.swift
//  KinoPubUI
//
//  «12 тыс.» under a collection on a TV's Обзор (docs/specs/tvos-1.3.md §8): its views in the short form of the
//  locale. No strings of its own: the number format comes from Foundation.
//

import Foundation

public enum ViewCountText {
  /// nil without views: then no line at all.
  public static func text(_ views: Int?, locale: Locale = .current) -> String? {
    guard let views, views > 0 else { return nil }
    return views.formatted(.number.notation(.compactName).locale(locale))
  }
}
