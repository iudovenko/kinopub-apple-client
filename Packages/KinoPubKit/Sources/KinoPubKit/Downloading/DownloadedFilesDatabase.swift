//
//  DownloadedFilesDatabase.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import KinoPubLogging
import OSLog

public protocol DownloadedFilesDataReading {
  associatedtype Meta: Codable & Equatable
  func readData() -> [DownloadedFileInfo<Meta>]?
}

public protocol DownloadedFilesDataWriting {
  associatedtype Meta: Codable & Equatable
  func writeData(_ files: [DownloadedFileInfo<Meta>])
  func save(fileInfo: DownloadedFileInfo<Meta>)
}

public class DownloadedFilesDatabase<Meta: Codable & Equatable>: DownloadedFilesDataReading, DownloadedFilesDataWriting {
  private let fileSaver: FileSaving
  private let dataFileURL: URL

  public init(fileSaver: FileSaving) {
    self.fileSaver = fileSaver
    self.dataFileURL = fileSaver.getDocumentsDirectoryURL(forFilename: "downloadedFiles.plist")
  }

  public func save(fileInfo: DownloadedFileInfo<Meta>) {
    var currentData = readData() ?? []
    currentData.append(fileInfo)
    writeData(currentData)
    Logger.kit.info("[DOWNLOAD] saved file info: \(fileInfo.localFilename), entries now: \(currentData.count)")
  }

  public func readData() -> [DownloadedFileInfo<Meta>]? {
    guard let data = try? Data(contentsOf: dataFileURL),
          let decodedData = try? PropertyListDecoder().decode([DownloadedFileInfo<Meta>].self, from: data) else {
      return nil
    }
    return decodedData.sorted(by: { $0.downloadDate > $1.downloadDate })
  }

  public func writeData(_ files: [DownloadedFileInfo<Meta>]) {
    if let data = try? PropertyListEncoder().encode(files) {
      try? data.write(to: dataFileURL)
    }
  }
  
  /// Removes the entry and its data: the whole download directory (HLS) or the legacy mp4 file.
  public func remove(fileInfo: DownloadedFileInfo<Meta>) {
    var currentData = readData() ?? []
    currentData.removeAll(where: { $0.localFilename == fileInfo.localFilename })
    writeData(currentData)
    try? fileSaver.removeFile(at: fileSaver.getDocumentsDirectoryURL(forFilename: fileInfo.storagePath))
    Logger.kit.info("[DOWNLOAD] file data removed: \(fileInfo.localFilename)")
  }
}
