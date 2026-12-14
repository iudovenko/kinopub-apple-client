//
//  BookmarkFolderMembership.swift
//  KinoPubBackend
//

import Foundation

/// A folder reference from `/v1/bookmarks/get-item-folders`. Only `id` is required: the payload is not documented
/// precisely, so a missing / differently typed `title` or `count` must not drop the row.
public struct BookmarkFolderRef: Decodable, Hashable {
  public let id: Int
  public let title: String?

  private enum CodingKeys: String, CodingKey { case id, title }

  public init(id: Int, title: String? = nil) {
    self.id = id
    self.title = title
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let id = Lossy.int(c, .id) else {
      throw DecodingError.keyNotFound(CodingKeys.id, .init(codingPath: c.codingPath, debugDescription: "Missing folder id."))
    }
    self.id = id
    title = Lossy.string(c, .title)
  }
}

/// Response of `/v1/bookmarks/get-item-folders`: `{"folders":[...]}` (also accepts `items` or a bare array).
public struct ItemBookmarkFoldersResponse: Decodable {
  public let folders: [BookmarkFolderRef]

  public init(folders: [BookmarkFolderRef]) {
    self.folders = folders
  }

  public init(from decoder: Decoder) throws {
    if var bare = try? decoder.unkeyedContainer() {
      folders = Lossy.elements(BookmarkFolderRef.self, from: &bare)
      return
    }
    let c = try decoder.container(keyedBy: AnyKey.self)
    try Lossy.rejectErrorStatus(c)
    var found: [BookmarkFolderRef] = []
    for name in ["folders", "items"] {
      let candidate = Lossy.array(BookmarkFolderRef.self, in: c, forKey: AnyKey(name))
      if !candidate.isEmpty { found = candidate; break }
    }
    folders = found
  }
}

/// Response of `/v1/bookmarks/toggle-item`. `status` defaults to 200; `isMember` is the new membership when the
/// server reports it (field name unverified: `exists`, `added` or `in_folder`), `nil` otherwise.
public struct ToggleBookmarkResponse: Decodable {
  public let status: Int
  public let isMember: Bool?

  public init(status: Int = 200, isMember: Bool? = nil) {
    self.status = status
    self.isMember = isMember
  }

  public init(from decoder: Decoder) throws {
    guard let c = try? decoder.container(keyedBy: AnyKey.self) else {
      status = 200
      isMember = nil
      return
    }
    try Lossy.rejectErrorStatus(c)
    status = Lossy.int(c, AnyKey("status")) ?? 200
    var member: Bool?
    for name in ["exists", "added", "in_folder"] {
      let key = AnyKey(name)
      if let value = try? c.decodeIfPresent(Bool.self, forKey: key) {
        member = value
      } else if let value = Lossy.int(c, key) {
        member = value != 0
      }
      if member != nil { break }
    }
    isMember = member
  }
}

extension Lossy {
  /// Same check straight from a decoder (an array body has no keyed container and passes).
  static func rejectErrorStatus(in decoder: Decoder) throws {
    if let c = try? decoder.container(keyedBy: AnyKey.self) { try rejectErrorStatus(c) }
  }

  /// Lenient decoders accept almost any object, so an error payload (`{"status":404,...}`) would pass as success.
  /// Fail instead: the API client then surfaces it as a backend / decoding error.
  static func rejectErrorStatus(_ c: KeyedDecodingContainer<AnyKey>) throws {
    if let status = int(c, AnyKey("status")), status >= 400 {
      throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "Error status \(status)."))
    }
  }
}

/// A bookmark folder and whether a given item is in it.
public struct BookmarkFolderMembership: Identifiable, Hashable {
  public let id: Int
  public let title: String
  public var isMember: Bool

  public init(id: Int, title: String, isMember: Bool) {
    self.id = id
    self.title = title
    self.isMember = isMember
  }

  /// Joins every folder with the ids of the folders that contain the item. A containing folder missing from the
  /// full list (e.g. created meanwhile) is appended when it has a title, so membership is never hidden.
  public static func merge(folders: [Bookmark], containing: [BookmarkFolderRef]) -> [BookmarkFolderMembership] {
    let memberIds = Set(containing.map(\.id))
    var result = folders.map { BookmarkFolderMembership(id: $0.id, title: $0.title, isMember: memberIds.contains($0.id)) }
    let known = Set(folders.map(\.id))
    for ref in containing where !known.contains(ref.id) {
      guard let title = ref.title, !title.isEmpty else { continue }
      result.append(BookmarkFolderMembership(id: ref.id, title: title, isMember: true))
    }
    return result
  }
}
