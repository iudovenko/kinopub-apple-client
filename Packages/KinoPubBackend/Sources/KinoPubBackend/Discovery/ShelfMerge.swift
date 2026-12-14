//
//  ShelfMerge.swift
//  KinoPubBackend
//

import Foundation

/// `/v1/items/hot|fresh|popular` insist on a `type` (a request without one is answered with 400), so a shelf with
/// movies and series together is built from one request per type.
public enum ShelfMerge {
  /// Takes one item from each list in turn, skipping titles already taken, up to `limit`.
  public static func interleave<T>(_ lists: [[T]], id: (T) -> Int, limit: Int) -> [T] {
    var result: [T] = []
    var seen = Set<Int>()
    var index = 0
    while result.count < limit, lists.contains(where: { index < $0.count }) {
      for list in lists where index < list.count {
        let item = list[index]
        if seen.insert(id(item)).inserted { result.append(item) }
        if result.count == limit { break }
      }
      index += 1
    }
    return result
  }
}
