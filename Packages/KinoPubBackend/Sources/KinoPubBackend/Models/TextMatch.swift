//
//  TextMatch.swift
//  KinoPubBackend
//

import Foundation

/// Local filters (recent searches, genre / country suggestions, the collections list, a filter sheet's options)
/// treat «ё» as «е» both ways: the server writes «режиссёр», people type «режиссер». Only ё is folded: й stays apart
/// from и (a diacritic-insensitive compare would merge them). Case is ignored.
public enum TextMatch {
  /// Lowercased, ё → е.
  public static func fold(_ text: String) -> String {
    text.lowercased().replacingOccurrences(of: "ё", with: "е")
  }

  /// Whether `text` contains `query` under `fold`. An empty query matches everything.
  public static func contains(_ text: String, _ query: String) -> Bool {
    query.isEmpty || fold(text).contains(fold(query))
  }

  /// Equal under `fold`.
  public static func equals(_ a: String, _ b: String) -> Bool { fold(a) == fold(b) }
}
