//
//  Journal.swift
//
//  A small diagnostic journal that survives relaunches: one line per event («12:04:31.512 [player] rate 0 …»),
//  kept in two rotating files of 1 MB in Caches/Logs. The user exports it from the app (with the OS log of the
//  current run) when something went wrong; nothing is sent anywhere by itself.
//

import Foundation
import OSLog

public enum Journal {

  /// Where the files live; overridable in tests.
  nonisolated(unsafe) static var directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Logs", isDirectory: true)
  static let maxFileSize = 1_000_000
  static var current: URL { directory.appendingPathComponent("journal.log") }
  static var previous: URL { directory.appendingPathComponent("journal.1.log") }

  private static let queue = DispatchQueue(label: "kinopub.journal", qos: .utility)
  private static let timeFormat: Date.ISO8601FormatStyle = .iso8601
    .year().month().day().dateTimeSeparator(.space).time(includingFractionalSeconds: true)

  /// Appends «<time> [<category>] <message>»; tokens in URLs are masked before anything is written.
  public static func log(_ category: String, _ message: String, date: Date = Date()) {
    let line = "\(date.formatted(timeFormat)) [\(category)] \(redact(message))\n"
    queue.async { append(line) }
  }

  /// Waits for the lines logged so far to reach the file (export, tests).
  public static func flush() {
    queue.sync {}
  }

  /// Both files, oldest line first.
  public static func contents() -> String {
    queue.sync {
      [previous, current].compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
    }
  }

  /// Bytes on disk.
  public static func size() -> Int {
    queue.sync {
      [previous, current].reduce(0) { total, url in
        total + ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0)
      }
    }
  }

  /// Time of the oldest line kept (the start of the period the journal covers).
  public static func oldestDate() -> Date? {
    let first = contents().prefix { $0 != "\n" }
    guard first.count > 23 else { return nil }
    return try? timeFormat.parse(String(first.prefix(23)))
  }

  public static func clear() {
    queue.sync {
      try? FileManager.default.removeItem(at: current)
      try? FileManager.default.removeItem(at: previous)
    }
  }

  // MARK: - Export

  /// One text file for the share sheet: `header` (device, versions), the journal, then this run's OS log entries of
  /// the app (debug level left out: requests with headers are logged there).
  public static func export(header: String, fileName: String) throws -> URL {
    flush()
    var text = header + "\n\n== Журнал ==\n"
    let journal = contents()
    text += journal.isEmpty ? "(пусто)\n" : journal
    text += "\n== Системный лог этого запуска ==\n" + osLogOfThisRun()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    try text.write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  static func osLogOfThisRun(limit: Int = 4000) -> String {
    guard let store = try? OSLogStore(scope: .currentProcessIdentifier) else { return "(недоступен)\n" }
    let subsystem = Bundle.main.bundleIdentifier ?? ""
    let entries = (try? store.getEntries()) ?? AnySequence([])
    var lines: [String] = []
    for case let entry as OSLogEntryLog in entries
    where entry.subsystem == subsystem && entry.level != .debug && entry.level != .undefined {
      lines.append("\(entry.date.formatted(timeFormat)) [\(entry.category)] \(redact(entry.composedMessage))")
    }
    return lines.suffix(limit).joined(separator: "\n") + "\n"
  }

  // MARK: - Internals

  /// Masks access tokens and passwords in URLs and headers («access_token=***», «Bearer ***»).
  static func redact(_ text: String) -> String {
    var result = text
    for pattern in [#"((?:access_|refresh_)?token|password|code)=[^&\s"']+"#, #"(Bearer) [A-Za-z0-9._\-]+"#] {
      guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
      let range = NSRange(result.startIndex..., in: result)
      let template = pattern.hasPrefix("(Bearer") ? "$1 ***" : "$1=***"
      result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: template)
    }
    return result
  }

  private static func append(_ line: String) {
    let fileManager = FileManager.default
    try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    let data = Data(line.utf8)
    if let size = try? fileManager.attributesOfItem(atPath: current.path)[.size] as? Int, size + data.count > maxFileSize {
      try? fileManager.removeItem(at: previous)
      try? fileManager.moveItem(at: current, to: previous)
    }
    if let handle = try? FileHandle(forWritingTo: current) {
      handle.seekToEndOfFile()
      handle.write(data)
      try? handle.close()
    } else {
      try? data.write(to: current)
    }
  }
}
