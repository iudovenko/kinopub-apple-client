//
//  DownloadedFileInfo.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation

/// A finished download stored in `DownloadedFilesDatabase`.
///
/// - originalURL: where it was downloaded from (the HLS master or, for old entries, the mp4 file).
/// - localFilename: path RELATIVE to Documents, e.g. "Downloads/<id>/master.m3u8". Old entries hold a bare
///   "<name>.mp4" or an absolute path from an earlier app container; `localFileURL` resolves all of them.
/// - downloadDate: when the download finished.
/// - metadata: generic metadata of the item.
/// - sizeOnDisk: bytes used on disk (`nil` for old entries).
public struct DownloadedFileInfo<Meta: Codable & Equatable>: Codable {
  public let originalURL: URL
  public let localFilename: String
  public let downloadDate: Date
  public let metadata: Meta
  public let sizeOnDisk: Int64?

  public init(originalURL: URL, localFilename: String, downloadDate: Date, metadata: Meta, sizeOnDisk: Int64? = nil) {
    self.originalURL = originalURL
    self.localFilename = localFilename
    self.downloadDate = downloadDate
    self.metadata = metadata
    self.sizeOnDisk = sizeOnDisk
  }
}

public extension DownloadedFileInfo {
  /// The file to play, resolved against the current Documents directory (it changes between installs).
  var localFileURL: URL {
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    return documents.appending(path: relativePath)
  }

  /// What the player should open: HLS packages are served by `LocalHLSServer` (AVFoundation does not play HLS
  /// from file URLs), legacy mp4 files are opened directly.
  var playbackURL: URL? {
    guard isPackage else { return localFileURL }
    let served = relativePath.split(separator: "/").dropFirst().joined(separator: "/")   // drop "Downloads/"
    return LocalHLSServer.shared.url(forRelativePath: served)
  }

  /// `localFilename` relative to Documents.
  var relativePath: String {
    guard localFilename.hasPrefix("/") else { return localFilename }
    // Legacy absolute path: keep what follows ".../Documents/", or just the file name.
    if let range = localFilename.range(of: "/Documents/", options: .backwards) {
      return String(localFilename[range.upperBound...])
    }
    return (localFilename as NSString).lastPathComponent
  }

  /// `true` for an HLS download (a directory with a local master playlist); `false` for a legacy mp4 file.
  var isPackage: Bool { storagePath != relativePath }

  /// What has to be deleted together with the entry: the "Downloads/<id>" directory or the legacy file.
  var storagePath: String {
    let parts = relativePath.split(separator: "/")
    if parts.count >= 3, parts[0] == "Downloads" { return "Downloads/\(parts[1])" }
    return relativePath
  }
}

extension DownloadedFileInfo: Equatable {}
