//
//  DownloadLibrary.swift
//
//  Groups finished downloads for the Downloads screen: the episodes of a show become one entry, movies stay single.
//

import Foundation

/// What the grouping needs to know about the metadata of a download.
public protocol DownloadGroupingMeta {
  /// Id of the show / movie (all episodes of a show share it).
  var groupID: Int { get }
  /// `nil` for a movie.
  var seasonNumber: Int? { get }
  /// `nil` for a movie.
  var episodeNumber: Int? { get }
  /// Title of the show (without the episode part).
  var groupTitle: String { get }
}

/// Downloaded episodes of one show.
public struct DownloadShowGroup<Meta: Codable & Equatable & DownloadGroupingMeta>: Identifiable {
  public let groupID: Int
  public let title: String
  /// Sorted by season, then episode.
  public let episodes: [DownloadedFileInfo<Meta>]

  public var id: String { DownloadLibraryEntry<Meta>.groupIDPrefix + String(groupID) }

  /// Sum of the known sizes (old entries without a size count as 0).
  public var totalBytes: Int64 { episodes.reduce(0) { $0 + ($1.sizeOnDisk ?? 0) } }

  /// More than one season is present: episode numbers alone are ambiguous.
  public var spansSeveralSeasons: Bool { Set(episodes.map(\.metadata.seasonNumber)).count > 1 }
}

public enum DownloadLibraryEntry<Meta: Codable & Equatable & DownloadGroupingMeta>: Identifiable {
  case single(DownloadedFileInfo<Meta>)
  case show(DownloadShowGroup<Meta>)

  static var groupIDPrefix: String { "show:" }

  /// Unique within the library: the file of a single entry, "show:<id>" for a group.
  public var id: String {
    switch self {
    case .single(let info): return info.localFilename
    case .show(let group): return group.id
    }
  }

  /// Every download behind the entry.
  public var items: [DownloadedFileInfo<Meta>] {
    switch self {
    case .single(let info): return [info]
    case .show(let group): return group.episodes
    }
  }
}

public enum DownloadLibrary {

  /// Groups the episodes of each show; movies (no season) stay single. A show with fewer than
  /// `minimumEpisodes` downloaded episodes stays a single row too. Entries keep the order of `items`
  /// (a group takes the place of its first episode in `items`, i.e. the newest one when sorted by date).
  public static func group<Meta>(_ items: [DownloadedFileInfo<Meta>],
                                 minimumEpisodes: Int = 2) -> [DownloadLibraryEntry<Meta>] {
    var episodesByShow: [Int: [DownloadedFileInfo<Meta>]] = [:]
    for item in items where item.metadata.seasonNumber != nil {
      episodesByShow[item.metadata.groupID, default: []].append(item)
    }
    var emitted = Set<Int>()
    var result: [DownloadLibraryEntry<Meta>] = []
    for item in items {
      let showID = item.metadata.groupID
      guard item.metadata.seasonNumber != nil, let episodes = episodesByShow[showID],
            episodes.count >= max(minimumEpisodes, 1) else {
        result.append(.single(item))
        continue
      }
      guard emitted.insert(showID).inserted else { continue }
      let sorted = episodes.sorted {
        ($0.metadata.seasonNumber ?? 0, $0.metadata.episodeNumber ?? 0)
          < ($1.metadata.seasonNumber ?? 0, $1.metadata.episodeNumber ?? 0)
      }
      result.append(.show(DownloadShowGroup(groupID: showID, title: item.metadata.groupTitle, episodes: sorted)))
    }
    return result
  }

  /// The downloads behind a set of entry ids (as produced by `DownloadLibraryEntry.id`); a group id expands to
  /// all of its episodes. Unknown ids are ignored.
  public static func items<Meta>(for ids: Set<String>,
                                 in entries: [DownloadLibraryEntry<Meta>]) -> [DownloadedFileInfo<Meta>] {
    var seen = Set<String>()
    var result: [DownloadedFileInfo<Meta>] = []
    for entry in entries {
      let selectedAll = ids.contains(entry.id)
      for item in entry.items where selectedAll || ids.contains(item.localFilename) {
        if seen.insert(item.localFilename).inserted { result.append(item) }
      }
    }
    return result
  }

  /// Strips a trailing episode code ("Parks and Recreation S1E6" -> "Parks and Recreation"). Older downloads
  /// stored only this combined title.
  public static func showTitle(fromCombinedTitle title: String) -> String {
    guard let range = title.range(of: #"\s+S\d+E\d+$"#, options: .regularExpression) else { return title }
    let stripped = String(title[..<range.lowerBound])
    return stripped.isEmpty ? title : stripped
  }
}
