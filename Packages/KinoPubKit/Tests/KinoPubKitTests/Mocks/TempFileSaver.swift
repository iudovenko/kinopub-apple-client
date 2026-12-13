//
//  TempFileSaver.swift
//

import Foundation
@testable import KinoPubKit

/// File saver that keeps its "Documents" in a throwaway temp folder.
final class TempFileSaver: FileSaving {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

  init() { try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
  deinit { try? FileManager.default.removeItem(at: root) }

  func saveFile(from sourceURL: URL, to destinationURL: URL) throws {
    try? FileManager.default.removeItem(at: destinationURL)
    try FileManager.default.moveItem(at: sourceURL, to: destinationURL)
  }
  func removeFile(at sourceURL: URL) throws { try FileManager.default.removeItem(at: sourceURL) }
  func getDocumentsDirectoryURL(forFilename filename: String) -> URL { root.appendingPathComponent(filename) }
}
