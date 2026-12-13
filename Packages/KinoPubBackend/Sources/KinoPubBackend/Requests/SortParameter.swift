//
//  SortParameter.swift
//  KinoPubBackend
//

import Foundation

/// How the API marks a descending sort. UNVERIFIED against the live API: the docs say "descending is a minus
/// sign" without showing where. `defaultStyle` is the single place to change; services retry with the other
/// style when the first one is rejected.
public enum SortStyle: Sendable {
  /// `-updated`
  case minusPrefix
  /// `updated-`
  case minusSuffix

  public static let defaultStyle: SortStyle = .minusPrefix
  public var alternative: SortStyle { self == .minusPrefix ? .minusSuffix : .minusPrefix }
}

public enum SortParameter {
  public static func encode(_ field: String, descending: Bool, style: SortStyle = SortStyle.defaultStyle) -> String {
    guard descending else { return field }
    switch style {
    case .minusPrefix: return "-" + field
    case .minusSuffix: return field + "-"
    }
  }
}

/// Sort fields of `/v1/collections`.
public enum CollectionSort: String, CaseIterable, Identifiable, Sendable {
  case updated, watchers, views, created, title
  public var id: String { rawValue }
}

/// Sort fields of `/v1/items`.
public enum ItemsSort: String, CaseIterable, Identifiable, Sendable {
  case updated, created, year, rating, views, watchers, title
  public var id: String { rawValue }
}
