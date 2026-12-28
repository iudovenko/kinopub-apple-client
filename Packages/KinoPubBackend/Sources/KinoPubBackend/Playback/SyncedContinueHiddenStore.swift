//
//  SyncedContinueHiddenStore.swift
//  KinoPubBackend
//

import Foundation

/// The user's cloud as a flat dictionary (iCloud's key-value store; a dictionary in tests).
public protocol KeyValueCloud: AnyObject {
  func cloudData(forKey key: String) -> Data?
  func setCloudData(_ data: Data?, forKey key: String)
  func cloudKeys() -> [String]
}

extension NSUbiquitousKeyValueStore: KeyValueCloud {
  public func cloudData(forKey key: String) -> Data? { data(forKey: key) }
  public func setCloudData(_ data: Data?, forKey key: String) {
    if let data { set(data, forKey: key) } else { removeObject(forKey: key) }
  }
  public func cloudKeys() -> [String] { Array(dictionaryRepresentation.keys) }
}

/// Hidden marks shared by the user's devices. The local store stays what the app reads, so hiding works offline and
/// without iCloud; every title has a cloud record of its own, so two devices hiding different titles do not overwrite
/// each other. A title that is back leaves a record without a mark: a missing one only means «not heard of yet».
public final class SyncedContinueHiddenStore: ContinueHiddenStore {
  struct Record: Codable, Equatable {
    var mark: ContinueHiddenMark?
    var changedAt: Date
  }

  /// iCloud allows 1024 keys for the whole app.
  static let maxRecords = 400

  private let local: ContinueHiddenStore
  private let cloud: KeyValueCloud
  private let prefix: String
  private let now: () -> Date

  public init(local: ContinueHiddenStore, cloud: KeyValueCloud, prefix: String = "continueHidden.v1.",
              now: @escaping () -> Date = { .now }) {
    self.local = local
    self.cloud = cloud
    self.prefix = prefix
    self.now = now
  }

  public func marks() -> [Int: ContinueHiddenMark] { local.marks() }

  public func hide(_ id: Int, _ mark: ContinueHiddenMark) {
    local.hide(id, mark)
    write(Record(mark: mark, changedAt: mark.hiddenAt), for: id)
    prune()
  }

  public func unhide(_ ids: Set<Int>) {
    guard !ids.isEmpty else { return }
    local.unhide(ids)
    ids.forEach { write(Record(mark: nil, changedAt: now()), for: $0) }
    prune()
  }

  public func reset() {
    let ids = Set(local.marks().keys).union(records().filter { $0.value.mark != nil }.keys)
    local.reset()
    ids.forEach { write(Record(mark: nil, changedAt: now()), for: $0) }
    prune()
  }

  /// Takes what the other devices did and gives them what they do not know; for each title the later change wins.
  /// True when the marks on this device changed.
  @discardableResult
  public func merge() -> Bool {
    let before = local.marks()
    let records = records()
    var returned = Set<Int>()
    for (id, record) in records {
      if let mine = before[id], mine.hiddenAt >= record.changedAt { continue }
      if let mark = record.mark { local.hide(id, mark) } else if before[id] != nil { returned.insert(id) }
    }
    local.unhide(returned)
    for (id, mine) in before {
      if let record = records[id], record.changedAt >= mine.hiddenAt { continue }
      write(Record(mark: mine, changedAt: mine.hiddenAt), for: id)
    }
    return local.marks() != before
  }

  private func records() -> [Int: Record] {
    var result: [Int: Record] = [:]
    for key in cloud.cloudKeys() where key.hasPrefix(prefix) {
      guard let id = Int(key.dropFirst(prefix.count)), let data = cloud.cloudData(forKey: key),
            let record = try? JSONDecoder().decode(Record.self, from: data) else { continue }
      result[id] = record
    }
    return result
  }

  private func write(_ record: Record, for id: Int) {
    guard let data = try? JSONEncoder().encode(record) else { return }
    cloud.setCloudData(data, forKey: prefix + String(id))
  }

  private func prune() {
    let all = records()
    guard all.count > Self.maxRecords else { return }
    for (id, _) in all.sorted(by: { $0.value.changedAt < $1.value.changedAt }).prefix(all.count - Self.maxRecords) {
      cloud.setCloudData(nil, forKey: prefix + String(id))
    }
  }
}
