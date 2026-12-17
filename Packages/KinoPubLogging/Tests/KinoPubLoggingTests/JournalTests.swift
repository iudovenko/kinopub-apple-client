import XCTest
@testable import KinoPubLogging

final class JournalTests: XCTestCase {
  override func setUp() {
    Journal.directory = FileManager.default.temporaryDirectory.appendingPathComponent("journal-\(UUID().uuidString)")
  }

  override func tearDown() {
    Journal.clear()
    try? FileManager.default.removeItem(at: Journal.directory)
  }

  func testWritesLinesInOrderAndSurvivesRereading() {
    Journal.log("player", "rate 0 reason appBackgrounded")
    Journal.log("app", "background")
    Journal.flush()
    let lines = Journal.contents().split(separator: "\n")
    XCTAssertEqual(lines.count, 2)
    XCTAssertTrue(lines[0].hasSuffix("[player] rate 0 reason appBackgrounded"))
    XCTAssertTrue(lines[1].hasSuffix("[app] background"))
  }

  func testMasksTokens() {
    XCTAssertEqual(Journal.redact("https://cdn.example/v.m3u8?access_token=abc123&x=1"), "https://cdn.example/v.m3u8?access_token=***&x=1")
    XCTAssertEqual(Journal.redact("Authorization: Bearer eyJ.abc-1"), "Authorization: Bearer ***")
    XCTAssertEqual(Journal.redact("refresh_token=zzz"), "refresh_token=***")
  }

  func testRotatesAndKeepsTwoFiles() {
    let line = String(repeating: "x", count: 1000)
    for _ in 0..<2500 { Journal.log("t", line) }
    Journal.flush()
    XCTAssertTrue(FileManager.default.fileExists(atPath: Journal.previous.path))
    XCTAssertLessThanOrEqual(Journal.size(), 2 * Journal.maxFileSize + 2000)
  }

  func testExportHasHeaderAndJournal() throws {
    Journal.log("net", "offline")
    let url = try Journal.export(header: "KinoPub 1.0 (5)", fileName: "test-log.txt")
    let text = try String(contentsOf: url, encoding: .utf8)
    XCTAssertTrue(text.hasPrefix("KinoPub 1.0 (5)"))
    XCTAssertTrue(text.contains("[net] offline"))
    XCTAssertTrue(text.contains("== Системный лог этого запуска =="))
  }

  func testOldestDateIsTheFirstLine() throws {
    let then = Date(timeIntervalSince1970: 1_765_000_000)
    Journal.log("t", "old", date: then)
    Journal.log("t", "new")
    let oldest = try XCTUnwrap(Journal.oldestDate())
    XCTAssertEqual(oldest.timeIntervalSince1970, then.timeIntervalSince1970, accuracy: 0.01)
  }

  func testClearEmptiesTheJournal() {
    Journal.log("t", "a")
    Journal.flush()
    Journal.clear()
    XCTAssertEqual(Journal.contents(), "")
    XCTAssertEqual(Journal.size(), 0)
  }
}

final class RedactorTests: XCTestCase {
  func testMasksJSONAndFormSecrets() {
    let body = #"{"grant_type":"refresh_token","refresh_token":"r3fr","client_id":"x","client_secret":"s3cr"}"#
    let masked = Redactor.redact(body)
    XCTAssertFalse(masked.contains("r3fr")); XCTAssertFalse(masked.contains("s3cr"))
    XCTAssertTrue(masked.contains(#""client_id":"x""#))
    XCTAssertTrue(masked.contains(#""grant_type":"refresh_token""#))
    let form = Redactor.redact("grant_type=x&client_secret=abc&code=123&refresh_token=zz")
    XCTAssertEqual(form, "grant_type=x&client_secret=***&code=***&refresh_token=***")
    XCTAssertEqual(Redactor.redact(#"{"access_token" : "a1", "expires_in":3600}"#), #"{"access_token":"***", "expires_in":3600}"#)
  }
}
