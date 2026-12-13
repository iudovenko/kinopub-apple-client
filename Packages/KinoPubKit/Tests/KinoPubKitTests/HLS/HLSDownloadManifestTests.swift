//
//  HLSDownloadManifestTests.swift
//

import XCTest
@testable import KinoPubKit

final class HLSDownloadManifestTests: XCTestCase {

  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory.appendingPathComponent("video"), withIntermediateDirectories: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
    super.tearDown()
  }

  private func manifest() -> HLSDownloadManifest<String> {
    var manifest = HLSDownloadManifest<String>(id: "x", masterURL: HLSFixtures.masterURL,
                                               selection: HLSDownloadSelection(quality: 720, audioNames: ["A"]),
                                               metadata: "meta", createdAt: Date(timeIntervalSince1970: 1), isPaused: true)
    manifest.files = (0..<4).map { HLSRemoteFile(id: String(format: "video/%05d.ts", $0), url: URL(string: "https://h/\($0).ts")!) }
    manifest.estimatedBytes = 1000
    return manifest
  }

  func testRoundTrip() throws {
    let original = manifest()
    try original.save(to: directory)
    XCTAssertEqual(HLSDownloadManifest<String>.load(from: directory), original)
  }

  func testMissingOrCorruptManifestGivesNil() throws {
    XCTAssertNil(HLSDownloadManifest<String>.load(from: directory))
    try Data("{".utf8).write(to: directory.appendingPathComponent("manifest.json"))
    XCTAssertNil(HLSDownloadManifest<String>.load(from: directory))
  }

  func testReconcileTrustsTheDisk() throws {
    var manifest = manifest()
    manifest.completedSizes = ["video/00003.ts": 10]   // claims a file that is not there
    try Data("abc".utf8).write(to: directory.appendingPathComponent("video/00000.ts"))
    try Data().write(to: directory.appendingPathComponent("video/00001.ts"))          // empty = not done
    manifest.reconcile(withDiskAt: directory)
    XCTAssertEqual(manifest.completedSizes, ["video/00000.ts": 3])
  }

  func testSegmentValidation() throws {
    let files = manifest().files!
    try Data("a".utf8).write(to: directory.appendingPathComponent("video/00000.ts"))
    try Data("b".utf8).write(to: directory.appendingPathComponent("video/00002.ts"))
    try Data().write(to: directory.appendingPathComponent("video/00003.ts"))
    XCTAssertEqual(HLSDownloadManifest<String>.missingFiles(files, in: directory), ["video/00001.ts", "video/00003.ts"])
    XCTAssertEqual(HLSDownloadManifest<String>.directorySize(directory), 2)
  }
}
