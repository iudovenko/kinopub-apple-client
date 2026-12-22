//
//  ScreenSnapshot.swift
//  Shared by KinoPubAppleClientUITests, KinoPubTVUITests and KinoPubMacUITests (docs/specs/snapshot-testing.md,
//  layer B): a settled screenshot of the running app compared with a reference in
//  SnapshotReferences/<Suite>/<device>/ at the repo root (not next to the tests: those folders are synchronized,
//  so PNGs there would become bundle resources). Record with TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
//

import SnapshotTesting
import XCTest
#if canImport(UIKit)
import UIKit
typealias SnapshotImage = UIImage
#else
import AppKit
typealias SnapshotImage = NSImage
#endif

enum ScreenSnapshot {

  /// Repo root, from this file's own path (…/SnapshotSupport/ScreenSnapshot.swift).
  private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

  /// Device + OS, e.g. `iPhone-17-Pro_1206x2622@3x_iOS-26.0`: references differ per screen and per runtime.
  static func deviceFolder(for image: SnapshotImage) -> String {
    #if canImport(UIKit)
    let env = ProcessInfo.processInfo.environment
    let name = env["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.model
    let size = image.cgImage.map { "\($0.width)x\($0.height)" } ?? "\(Int(image.size.width))x\(Int(image.size.height))"
    let os = "\(UIDevice.current.systemName)-\(UIDevice.current.systemVersion)"
    #else
    let name = "Mac"
    let rep = image.representations.first
    let size = "\(rep?.pixelsWide ?? 0)x\(rep?.pixelsHigh ?? 0)"
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let os = "macOS-\(version.majorVersion).\(version.minorVersion)"
    #endif
    return [name, size, os].map { $0.replacingOccurrences(of: " ", with: "-").filter { !"()".contains($0) } }
      .joined(separator: "_")
  }

  /// Takes screenshots until two in a row, 0.3 s apart, are byte-equal (timeout 8 s), so fades and image loads
  /// have finished. Returns the last one either way.
  static func settled(_ capture: () -> XCUIScreenshot, timeout: TimeInterval = 8) -> SnapshotImage {
    var previous = capture().pngRepresentation
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      Thread.sleep(forTimeInterval: 0.3)
      let next = capture().pngRepresentation
      if next == previous { break }
      previous = next
    }
    #if os(iOS)
    return upright(UIImage(data: previous)!)
    #else
    return SnapshotImage(data: previous)!
    #endif
  }

  #if os(iOS)
  /// XCUIScreen hands back the portrait framebuffer even when the app is on its side: turned upright here so a
  /// reference reads like the screen. On an iPad the status bar shows today's date (simctl overrides only the
  /// time), so its strip is painted black.
  static func upright(_ raw: UIImage) -> UIImage {
    guard let cgImage = raw.cgImage else { return raw }
    let orientation = XCUIDevice.shared.orientation
    let sideways = (orientation == .landscapeLeft || orientation == .landscapeRight) && cgImage.width < cgImage.height
    let width = sideways ? cgImage.height : cgImage.width
    let height = sideways ? cgImage.width : cgImage.height
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    let scale = CGFloat(width) / XCUIApplication().frame.width
    return renderer.image { context in
      let cg = context.cgContext
      cg.saveGState()
      if sideways {
        // Rotate around the canvas centre so the framebuffer's top ends up on the side the device was turned to.
        cg.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        cg.rotate(by: orientation == .landscapeLeft ? -.pi / 2 : .pi / 2)
        cg.translateBy(x: -CGFloat(height) / 2, y: -CGFloat(width) / 2)
      }
      UIImage(cgImage: cgImage).draw(in: CGRect(x: 0, y: 0, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
      cg.restoreGState()
      if UIDevice.current.userInterfaceIdiom == .pad, scale.isFinite, scale > 0 {
        UIColor.black.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: CGFloat(width), height: 24 * scale))
      }
    }
  }
  #endif
}

extension XCTestCase {

  /// Compares a settled screenshot of the app (the main screen on iOS / tvOS, the front window on the Mac) with its
  /// reference. Screens: precision 0.995, perceptual 0.98 (docs/specs/snapshot-testing.md).
  func assertScreen(_ app: XCUIApplication, named name: String, precision: Float = 0.995,
                    perceptualPrecision: Float = 0.98, file: StaticString = #filePath,
                    testName: String = #function, line: UInt = #line) {
    #if os(macOS)
    let image = ScreenSnapshot.settled { app.windows.firstMatch.screenshot() }
    #else
    let image = ScreenSnapshot.settled { XCUIScreen.main.screenshot() }
    #endif
    let suite = URL(fileURLWithPath: "\(file)").deletingPathExtension().lastPathComponent
    let device = ScreenSnapshot.deviceFolder(for: image)
    let directory = ScreenSnapshot.referenceDirectory(suite: suite, device: device)
    let started = Date()
    let message = verifySnapshot(of: image, as: .image(precision: precision, perceptualPrecision: perceptualPrecision),
                                 named: name, snapshotDirectory: directory, file: file, testName: testName, line: line)
    // Before XCTFail: with continueAfterFailure = false it stops the test without running a defer.
    ScreenSnapshot.attachRecorded(in: directory, since: started, suite: suite, device: device, to: self)
    if let message { XCTFail(message, file: file, line: line) }
  }
}

extension ScreenSnapshot {

  /// Where verifySnapshot reads and records. iOS / tvOS: the repo itself (the simulator's runner may write there).
  /// Mac: the runner is sandboxed (read-only outside its container), so the repo's references are copied into the
  /// container first and recorded ones stay there; `scripts/snapshots-pull-mac.sh` copies them into the repo.
  static func referenceDirectory(suite: String, device: String) -> String {
    let repo = repoRoot.appendingPathComponent("SnapshotReferences").appendingPathComponent(suite)
      .appendingPathComponent(device)
    #if os(macOS)
    let fileManager = FileManager.default
    let local = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("SnapshotReferences")
      .appendingPathComponent(suite).appendingPathComponent(device)
    try? fileManager.createDirectory(at: local, withIntermediateDirectories: true)
    for name in (try? fileManager.contentsOfDirectory(atPath: repo.path)) ?? [] where name.hasSuffix(".png") {
      let target = local.appendingPathComponent(name)
      try? fileManager.removeItem(at: target)
      try? fileManager.copyItem(at: repo.appendingPathComponent(name), to: target)
    }
    return local.path
    #else
    return repo.path
    #endif
  }

  /// Mac only: a reference recorded in the runner's container goes into the result bundle as an attachment named
  /// `snapref__<Suite>__<device>__<file>`; `scripts/snapshots-pull-mac.sh <xcresult>` puts it into the repo.
  static func attachRecorded(in directory: String, since start: Date, suite: String, device: String,
                             to testCase: XCTestCase) {
    #if os(macOS)
    let fileManager = FileManager.default
    for name in (try? fileManager.contentsOfDirectory(atPath: directory)) ?? [] where name.hasSuffix(".png") {
      let url = URL(fileURLWithPath: directory).appendingPathComponent(name)
      guard let modified = (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
            modified >= start, let attachment = Optional(XCTAttachment(contentsOfFile: url)) else { continue }
      attachment.name = "snapref__\(suite)__\(device)__\(name)"
      attachment.lifetime = .keepAlways
      testCase.add(attachment)
    }
    #endif
  }
}
