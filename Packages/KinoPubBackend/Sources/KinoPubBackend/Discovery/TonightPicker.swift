import Foundation

/// "What to watch tonight": a shuffled bag, so a title comes up once until all of them have been shown.
public struct TonightPicker {
  private var all: [MediaItem]
  private var bag: [MediaItem] = []
  private var last: Int?

  public init(items: [MediaItem], excluding watchedIds: Set<Int> = []) {
    var seen = Set<Int>()
    all = items.filter { !watchedIds.contains($0.id) && seen.insert($0.id).inserted }
  }

  public var isEmpty: Bool { all.isEmpty }
  public var count: Int { all.count }

  public mutating func next<G: RandomNumberGenerator>(using rng: inout G) -> MediaItem? {
    guard !all.isEmpty else { return nil }
    if bag.isEmpty {
      bag = all.shuffled(using: &rng)
      // The first of a fresh bag must not repeat the last shown title.
      if all.count > 1, bag.last?.id == last { bag.swapAt(0, bag.count - 1) }
    }
    let item = bag.removeLast()
    last = item.id
    return item
  }

  public mutating func next() -> MediaItem? {
    var rng = SystemRandomNumberGenerator()
    return next(using: &rng)
  }
}

public enum WatchLaterFolder {
  private static let names: Set<String> = ["буду смотреть", "смотреть позже", "watch later"]

  public static func isWatchLater(_ title: String) -> Bool {
    names.contains(title.trimmingCharacters(in: .whitespaces).lowercased())
  }

  /// The folder named like a watch-later list (case ignored), otherwise the first one.
  public static func defaultFolder(in folders: [Bookmark]) -> Bookmark? {
    folders.first { isWatchLater($0.title) } ?? folders.first
  }
}
