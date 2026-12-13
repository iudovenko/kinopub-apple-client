//
//  DownloadedFilesDatabaseTests.swift
//

import Foundation
import XCTest
@testable import KinoPubKit

final class DownloadedFilesDatabaseTests: XCTestCase {

  private var saver: TempFileSaver!
  private var database: DownloadedFilesDatabase<String>!

  override func setUp() {
    super.setUp()
    saver = TempFileSaver()
    database = DownloadedFilesDatabase<String>(fileSaver: saver)
  }

  private func info(_ name: String, date: Date = Date()) -> DownloadedFileInfo<String> {
    DownloadedFileInfo(originalURL: URL(string: "https://example.com/\(name)")!, localFilename: name,
                       downloadDate: date, metadata: name)
  }

  func testSavedEntriesAreReadBackNewestFirst() {
    database.save(fileInfo: info("old.mp4", date: Date(timeIntervalSince1970: 100)))
    database.save(fileInfo: info("new.mp4", date: Date(timeIntervalSince1970: 200)))
    XCTAssertEqual(database.readData()?.map(\.localFilename), ["new.mp4", "old.mp4"])
  }

  func testReadingWithoutDataGivesNil() {
    XCTAssertNil(database.readData())
  }

  func testCorruptedDataGivesNil() throws {
    try Data("not a plist".utf8).write(to: saver.getDocumentsDirectoryURL(forFilename: "downloadedFiles.plist"))
    XCTAssertNil(database.readData())
  }

  func testRemoveDeletesTheEntryAndTheFileOnDisk() throws {
    let entry = info("clip.mp4")
    let file = saver.getDocumentsDirectoryURL(forFilename: "clip.mp4")
    try Data("video".utf8).write(to: file)
    database.save(fileInfo: entry)

    database.remove(fileInfo: entry)

    XCTAssertEqual(database.readData()?.count, 0)
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
  }

  func testRemovingAnHLSEntryDeletesTheWholeDirectory() throws {
    let directory = saver.getDocumentsDirectoryURL(forFilename: "Downloads/12_s1_e2")
    try FileManager.default.createDirectory(at: directory.appendingPathComponent("video"), withIntermediateDirectories: true)
    try Data("#EXTM3U".utf8).write(to: directory.appendingPathComponent("master.m3u8"))
    try Data("ts".utf8).write(to: directory.appendingPathComponent("video/00000.ts"))
    let entry = DownloadedFileInfo(originalURL: URL(string: "https://example.com/master.m3u8")!,
                                   localFilename: "Downloads/12_s1_e2/master.m3u8", downloadDate: Date(), metadata: "m",
                                   sizeOnDisk: 9)
    database.save(fileInfo: entry)
    XCTAssertTrue(entry.isPackage)
    XCTAssertEqual(entry.storagePath, "Downloads/12_s1_e2")

    database.remove(fileInfo: entry)

    XCTAssertEqual(database.readData()?.count, 0)
    XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: saver.getDocumentsDirectoryURL(forFilename: "Downloads").path))
  }

  func testPathsAreResolvedAgainstTheCurrentDocuments() {
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    let hls = info("Downloads/7_s0_e0/master.m3u8")
    XCTAssertEqual(hls.localFileURL.path, documents.appending(path: "Downloads/7_s0_e0/master.m3u8").path)

    let legacyName = info("movie.mp4")
    XCTAssertFalse(legacyName.isPackage)
    XCTAssertEqual(legacyName.localFileURL.path, documents.appending(path: "movie.mp4").path)

    let legacyAbsolute = info("/var/mobile/Containers/Data/Application/OLD-UUID/Documents/movie.mp4")
    XCTAssertEqual(legacyAbsolute.relativePath, "movie.mp4")
    XCTAssertEqual(legacyAbsolute.localFileURL.path, documents.appending(path: "movie.mp4").path)
  }

  func testOldEntriesWithoutSizeStillDecode() throws {
    struct OldEntry: Codable { let originalURL: URL; let localFilename: String; let downloadDate: Date; let metadata: String }
    let data = try PropertyListEncoder().encode([OldEntry(originalURL: URL(string: "https://e.com/a.mp4")!,
                                                          localFilename: "a.mp4", downloadDate: Date(), metadata: "m")])
    try data.write(to: saver.getDocumentsDirectoryURL(forFilename: "downloadedFiles.plist"))
    XCTAssertEqual(database.readData()?.first?.localFilename, "a.mp4")
    XCTAssertNil(database.readData()?.first?.sizeOnDisk)
  }
}
