//
//  ImagePipeline.swift
//  KinoPubUI
//
//  Memory + disk image cache used by `CachedImage`. Unlike URLCache it does not depend on the server's cache
//  headers, so every poster seen once is available offline afterwards.
//

import Foundation
import CryptoKit
import ImageIO
import CoreGraphics
#if canImport(UIKit)
import UIKit
#endif

public final class ImagePipeline: @unchecked Sendable {

  /// Folder name of `shared`'s caches. A DEBUG launch with generated fixture images points it elsewhere before the
  /// first image is asked for, so real posters cached on the device are neither shown nor touched.
  nonisolated(unsafe) public static var sharedDirectoryName = "KinoPubImages"

  public static let shared = ImagePipeline(directoryName: sharedDirectoryName)

  /// Decoded images, evicted by the system under memory pressure.
  private let memory = NSCache<NSString, ImageBox>()
  /// Browsing cache (Library/Caches): trimmed by size, may be purged by the system.
  private let cacheDirectory: URL
  /// Images that must survive (posters of downloaded titles): Application Support, never trimmed.
  private let pinnedDirectory: URL
  private let session: URLSession
  private let inFlight = InFlightRequests()
  private let fileManager = FileManager.default

  /// The browsing cache is trimmed to `trimTargetBytes` once it grows past `maxDiskBytes`.
  private let maxDiskBytes: Int
  private let trimTargetBytes: Int
  /// The browsing cache is also trimmed after every `trimEveryWrites` new files (and when the app goes to the background).
  private let trimEveryWrites: Int
  private let writesLock = NSLock()
  private var writesSinceTrim = 0
  private var backgroundObserver: NSObjectProtocol?

  public init(directoryName: String = "KinoPubImages",
              session: URLSession = .shared,
              maxDiskBytes: Int = 300 * 1024 * 1024,
              memoryCostLimit: Int = 120 * 1024 * 1024,
              trimEveryWrites: Int = 100) {
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    cacheDirectory = caches.appendingPathComponent(directoryName, isDirectory: true)
    pinnedDirectory = support.appendingPathComponent(directoryName, isDirectory: true)
    self.session = session
    self.maxDiskBytes = maxDiskBytes
    self.trimTargetBytes = maxDiskBytes * 2 / 3
    self.trimEveryWrites = max(1, trimEveryWrites)
    memory.totalCostLimit = memoryCostLimit
    try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    if !fileManager.fileExists(atPath: pinnedDirectory.path) {
      try? fileManager.createDirectory(at: pinnedDirectory, withIntermediateDirectories: true)
      var pinned = pinnedDirectory
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? pinned.setResourceValues(values)
    }
    trimDiskCache()
#if canImport(UIKit) && !os(watchOS)
    backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                                                object: nil, queue: nil) { [weak self] _ in
      self?.trimDiskCache()
    }
#endif
  }

  deinit {
    if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
  }

  /// Trims the browsing cache in the background (oldest files first, by last use).
  public func trimDiskCache() {
    let directory = cacheDirectory
    let maxBytes = maxDiskBytes
    let target = trimTargetBytes
    Task.detached(priority: .background) {
      Self.trim(directory: directory, maxBytes: maxBytes, targetBytes: target)
    }
  }

  // MARK: - Public API

  /// Decoded image already in memory (synchronous, used to render without a placeholder flash).
  public func memoryImage(for url: URL) -> CGImage? {
    memory.object(forKey: url.absoluteString as NSString)?.image
  }

  /// Memory → disk → network. `pinned` also keeps the file in permanent storage.
  public func image(for url: URL, pinned: Bool = false) async throws -> CGImage {
    if let image = memoryImage(for: url) {
      if pinned { pinIfPossible(url) }
      return image
    }
    if let data = diskData(for: url, pinned: pinned), let image = Self.decode(data) {
      store(image, for: url)
      return image
    }
    let data = try await inFlight.data(for: url, session: session)
    guard let image = Self.decode(data) else { throw URLError(.cannotDecodeContentData) }
    write(data, for: url, pinned: pinned)
    store(image, for: url)
    return image
  }

  /// Loads and stores an image without displaying it (e.g. a poster when a download starts).
  public func prefetch(_ url: URL, pinned: Bool = false) async {
    _ = try? await image(for: url, pinned: pinned)
  }

  /// Removes a pinned image (e.g. when its download is deleted); the browsing cache copy is kept.
  public func unpin(_ url: URL) {
    try? fileManager.removeItem(at: pinnedFile(for: url))
  }

  /// Unpins a poster in every size: offline, the Downloads tab may have pinned a medium / big copy instead.
  public func unpinPoster(_ url: URL) {
    unpin(url)
    PosterURLVariants.variants(of: url).forEach(unpin)
  }

  /// `true` when the image is in permanent storage.
  public func isPinned(_ url: URL) -> Bool {
    fileManager.fileExists(atPath: pinnedFile(for: url).path)
  }

  /// `true` when the image is on disk (either store), i.e. it can be shown offline.
  public func isOnDisk(_ url: URL) -> Bool {
    fileManager.fileExists(atPath: pinnedFile(for: url).path) || fileManager.fileExists(atPath: cacheFile(for: url).path)
  }

  // MARK: - Disk

  /// File name for a URL (SHA-256 of the absolute string): stable and file system safe.
  static func fileName(for url: URL) -> String {
    SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private func cacheFile(for url: URL) -> URL {
    cacheDirectory.appendingPathComponent(Self.fileName(for: url))
  }

  private func pinnedFile(for url: URL) -> URL {
    pinnedDirectory.appendingPathComponent(Self.fileName(for: url))
  }

  private func diskData(for url: URL, pinned: Bool) -> Data? {
    if let data = try? Data(contentsOf: pinnedFile(for: url)) { return data }
    let cached = cacheFile(for: url)
    guard let data = try? Data(contentsOf: cached) else { return nil }
    // Trimming removes the least recently used files: a read counts as a use.
    try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: cached.path)
    if pinned { try? data.write(to: pinnedFile(for: url), options: .atomic) }
    return data
  }

  private func pinIfPossible(_ url: URL) {
    let pinned = pinnedFile(for: url)
    guard !fileManager.fileExists(atPath: pinned.path) else { return }
    let cached = cacheFile(for: url)
    if fileManager.fileExists(atPath: cached.path) {
      try? fileManager.copyItem(at: cached, to: pinned)
    } else {
      // Only in memory (the disk cache was purged): fetch the bytes again in the background.
      Task.detached(priority: .utility) { [self] in
        if let data = try? await inFlight.data(for: url, session: session) {
          write(data, for: url, pinned: true)
        }
      }
    }
  }

  private func write(_ data: Data, for url: URL, pinned: Bool) {
    try? data.write(to: cacheFile(for: url), options: .atomic)
    if pinned { try? data.write(to: pinnedFile(for: url), options: .atomic) }
    if countWriteAndCheckTrim() { trimDiskCache() }
  }

  /// Counts a new file in the browsing cache; `true` every `trimEveryWrites` writes.
  private func countWriteAndCheckTrim() -> Bool {
    writesLock.lock()
    defer { writesLock.unlock() }
    writesSinceTrim += 1
    guard writesSinceTrim >= trimEveryWrites else { return false }
    writesSinceTrim = 0
    return true
  }

  private func store(_ image: CGImage, for url: URL) {
    memory.setObject(ImageBox(image), forKey: url.absoluteString as NSString, cost: image.bytesPerRow * image.height)
  }

  /// Deletes the oldest files once the directory is larger than `maxBytes`, down to `targetBytes`.
  static func trim(directory: URL, maxBytes: Int, targetBytes: Int) {
    let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
    guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
    else { return }
    var entries: [(url: URL, size: Int, date: Date)] = files.compactMap { file in
      guard let values = try? file.resourceValues(forKeys: Set(keys)) else { return nil }
      return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
    }
    var total = entries.reduce(0) { $0 + $1.size }
    guard total > maxBytes else { return }
    entries.sort { $0.date < $1.date }
    for entry in entries where total > targetBytes {
      try? FileManager.default.removeItem(at: entry.url)
      total -= entry.size
    }
  }

  // MARK: - Decoding

  /// Decodes eagerly (off the main thread) so scrolling does not pay for it on first draw.
  static func decode(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    if let limit = maxPixelSize, let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
       let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
       max(width, height) > limit {
      let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                     kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: limit] as CFDictionary
      if let reduced = CGImageSourceCreateThumbnailAtIndex(source, 0, options) { return reduced }
    }
    let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
    return CGImageSourceCreateImageAtIndex(source, 0, options)
  }

  /// The wide frames are 3840 × 2160, 33 MB each once decoded: a phone or an iPad with several banners would run out
  /// of memory. This still covers their sharpest screens. nil: as they come.
#if os(iOS)
  private static let maxPixelSize: Int? = 2752
#else
  private static let maxPixelSize: Int? = nil
#endif
}

/// The same poster in other sizes: kino.pub poster URLs differ only by a `small` / `medium` / `big` path segment.
public enum PosterURLVariants {
  static let sizes = ["small", "medium", "big"]

  /// Other size variants of `url` (empty when the URL has no size segment).
  public static func variants(of url: URL) -> [URL] {
    let components = url.pathComponents
    guard let index = components.lastIndex(where: { sizes.contains($0) }) else { return [] }
    return sizes.filter { $0 != components[index] }.compactMap { size in
      var parts = components
      parts[index] = size
      guard var builder = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
      builder.path = parts.dropFirst().reduce("") { $0 + "/" + $1 }
      return builder.url
    }
  }

  /// The «big» variant of `url`, or `url` itself when it has no size segment.
  public static func biggest(of url: URL) -> URL {
    variants(of: url).first { $0.pathComponents.contains("big") } ?? url
  }

  /// Poster URLs of `removed` (non-empty) that no entry of `remaining` uses, e.g. the posters to unpin after
  /// deleting downloads while other episodes of the same show stay.
  public static func orphaned(removed: [String], remaining: [String]) -> Set<String> {
    Set(removed.filter { !$0.isEmpty }).subtracting(remaining)
  }
}

public extension ImagePipeline {
  /// `url` when it is on disk or none of its size variants is; otherwise the variant that can be shown offline.
  func bestOfflineURL(for url: URL) -> URL {
    if isOnDisk(url) { return url }
    return PosterURLVariants.variants(of: url).first(where: isOnDisk) ?? url
  }
}

private final class ImageBox {
  let image: CGImage
  init(_ image: CGImage) { self.image = image }
}

/// Coalesces simultaneous requests for the same URL (a poster shown in two places at once).
private actor InFlightRequests {
  private var tasks: [URL: Task<Data, Error>] = [:]

  func data(for url: URL, session: URLSession) async throws -> Data {
    if let task = tasks[url] { return try await task.value }
    let task = Task<Data, Error> {
      let (data, response) = try await session.data(from: url)
      if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
        throw URLError(http.statusCode == 404 ? .fileDoesNotExist : .badServerResponse)
      }
      return data
    }
    tasks[url] = task
    defer { tasks[url] = nil }
    return try await task.value
  }
}
