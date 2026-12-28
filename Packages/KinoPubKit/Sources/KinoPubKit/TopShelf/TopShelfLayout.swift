//
//  TopShelfLayout.swift
//  KinoPubKit
//
//  The Top Shelf rows from a snapshot, without TVServices (tested with `swift test`): «Продолжить» first as 16:9
//  frames with progress, then «Новые серии» and the bookmark folder as posters. A title shows once, in the first row
//  that has it; empty rows are left out. The extension only turns these into TVTopShelf items.
//

import Foundation

public struct TopShelfRow: Equatable, Sendable {
  public enum Kind: Equatable, Sendable { case continueWatching, newEpisodes, bookmarks }
  public enum Shape: Equatable, Sendable { case wide, poster }

  public struct Entry: Equatable, Sendable {
    public let id: Int
    /// «Пацаны · С2 · Э4».
    public let label: String
    public let imageURL: URL?
    public let progress: Double?
    public let displayURL: URL
    public let playURL: URL
  }

  public let kind: Kind
  public let title: String
  public let shape: Shape
  public let entries: [Entry]
}

public enum TopShelfLayout {
  /// `language`: the first preferred language (the extension has no string catalog).
  public static func rows(for snapshot: TopShelfSnapshot, language: String?) -> [TopShelfRow] {
    let code = language.map { String($0.prefix(2)).lowercased() }
    var seen = Set<Int>()
    func entries(_ items: [TopShelfSnapshot.Item], progress: Bool) -> [TopShelfRow.Entry] {
      items.filter { seen.insert($0.id).inserted }.prefix(TopShelfSnapshot.maxItems).map { item in
        TopShelfRow.Entry(id: item.id, label: [item.title, item.subtitle].compactMap { $0 }.joined(separator: " · "),
                          imageURL: item.imageURL, progress: progress ? item.progress : nil,
                          displayURL: item.displayURL, playURL: item.playURL)
      }
    }
    var rows: [TopShelfRow] = []
    let resume = entries(snapshot.continueItems, progress: true)
    if !resume.isEmpty {
      rows.append(TopShelfRow(kind: .continueWatching, title: title(.continueWatching, code), shape: .wide, entries: resume))
    }
    let fresh = entries(snapshot.newEpisodes, progress: false)
    if !fresh.isEmpty {
      rows.append(TopShelfRow(kind: .newEpisodes, title: title(.newEpisodes, code), shape: .poster, entries: fresh))
    }
    if let folder = snapshot.bookmarks {
      let saved = entries(folder.items, progress: false)
      let name = folder.title.trimmingCharacters(in: .whitespacesAndNewlines)
      if !saved.isEmpty {
        rows.append(TopShelfRow(kind: .bookmarks, title: name.isEmpty ? title(.bookmarks, code) : name, shape: .poster,
                                entries: saved))
      }
    }
    return rows
  }

  static func title(_ kind: TopShelfRow.Kind, _ language: String?) -> String {
    switch (kind, language) {
    case (.continueWatching, "ru"): "Продолжить"
    case (.continueWatching, "lt"): "Tęsti"
    case (.continueWatching, _): "Continue"
    case (.newEpisodes, "ru"): "Новые серии"
    case (.newEpisodes, "lt"): "Naujos serijos"
    case (.newEpisodes, _): "New episodes"
    case (.bookmarks, "ru"): "Закладки"
    case (.bookmarks, "lt"): "Žymės"
    case (.bookmarks, _): "Bookmarks"
    }
  }
}
