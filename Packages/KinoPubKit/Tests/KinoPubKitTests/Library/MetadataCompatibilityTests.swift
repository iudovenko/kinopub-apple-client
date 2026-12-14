//
//  MetadataCompatibilityTests.swift
//
//  Entries written before optional metadata fields were added must still decode (plist database + manifest JSON).
//

import XCTest
@testable import KinoPubKit

final class MetadataCompatibilityTests: XCTestCase {

  private struct MetaV1: Codable, Equatable {
    var id: Int
    var localizedTitle: String
  }

  private struct MetaV2: Codable, Equatable {
    var id: Int
    var localizedTitle: String
    var showTitle: String?
    var episodeTitle: String?
  }

  private let old = DownloadedFileInfo(originalURL: URL(string: "https://example.com/master.m3u8")!,
                                       localFilename: "Downloads/1_2_s1_e6/master.m3u8",
                                       downloadDate: Date(timeIntervalSince1970: 1_000),
                                       metadata: MetaV1(id: 1, localizedTitle: "Show S1E6"),
                                       sizeOnDisk: 42)

  func testOldDatabaseEntriesDecodeWithNewOptionalFields() throws {
    let data = try PropertyListEncoder().encode([old])
    let decoded = try PropertyListDecoder().decode([DownloadedFileInfo<MetaV2>].self, from: data)
    XCTAssertEqual(decoded.first?.metadata, MetaV2(id: 1, localizedTitle: "Show S1E6"))
    XCTAssertEqual(decoded.first?.sizeOnDisk, 42)
  }

  func testOldManifestDecodesWithNewOptionalFields() throws {
    let manifest = HLSDownloadManifest(id: "1_2_s1_e6", masterURL: URL(string: "https://example.com/m.m3u8")!,
                                       selection: HLSDownloadSelection(quality: 1080, audioNames: [], subtitleNames: []),
                                       metadata: MetaV1(id: 1, localizedTitle: "Show S1E6"),
                                       createdAt: Date(timeIntervalSince1970: 1_000), isPaused: false)
    let data = try JSONEncoder().encode(manifest)
    let decoded = try JSONDecoder().decode(HLSDownloadManifest<MetaV2>.self, from: data)
    XCTAssertEqual(decoded.metadata.localizedTitle, "Show S1E6")
    XCTAssertNil(decoded.metadata.episodeTitle)
  }
}
