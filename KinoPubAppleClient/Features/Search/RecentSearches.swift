//
//  RecentSearches.swift
//  KinoPubAppleClient
//

import Foundation

/// Last search queries, newest first, persisted in `UserDefaults`.
struct RecentSearches {

  static let limit = 10
  private let key = "recentSearches"
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var values: [String] {
    defaults.stringArray(forKey: key) ?? []
  }

  @discardableResult
  func add(_ query: String) -> [String] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return values }
    var list = values.filter { $0.caseInsensitiveCompare(text) != .orderedSame }
    list.insert(text, at: 0)
    list = Array(list.prefix(Self.limit))
    defaults.set(list, forKey: key)
    return list
  }

  @discardableResult
  func remove(_ query: String) -> [String] {
    let list = values.filter { $0 != query }
    defaults.set(list, forKey: key)
    return list
  }

  func clear() {
    defaults.removeObject(forKey: key)
  }
}
