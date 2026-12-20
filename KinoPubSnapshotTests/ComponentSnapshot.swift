//
//  ComponentSnapshot.swift
//  KinoPubSnapshotTests
//
//  Layer A of docs/specs/snapshot-testing.md: KinoPubUI components rendered inside the app (strings from the
//  app's catalog, glass drawn in the key window), compared with SnapshotReferences/<Suite>/<device>/ at the repo
//  root. Record with TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all.
//

import KinoPubBackend
import KinoPubUI
import SnapshotTesting
import SwiftUI
import UIKit
import XCTest

enum ComponentSnapshot {

  private static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

  /// `iPhone-17-Pro_iOS-26.0`: the component's size is in the image, the runtime decides how glass and text look.
  static var deviceFolder: String {
    let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.model
    return "\(name)_\(UIDevice.current.systemName)-\(UIDevice.current.systemVersion)"
      .replacingOccurrences(of: " ", with: "-").filter { !"()".contains($0) }
  }

  /// The chrome of the device the tests run on: `.pad` on an iPad, `.phone` on an iPhone, `.tv` on Apple TV.
  static var chrome: PlatformChrome {
    #if os(tvOS)
    .tv
    #else
    UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
    #endif
  }

  /// Puts posters into the image pipeline's memory, so `CachedImage` draws them on the first frame (the host runs
  /// with `-fixtureImages YES`: generated, no network).
  static func prefetch(_ items: [MediaItem]) async {
    for item in items {
      for poster in [item.posters.small, item.posters.medium, item.posters.big, item.posters.wide].compactMap({ $0 }) {
        if let url = URL(string: poster) { await ImagePipeline.shared.prefetch(url) }
      }
    }
  }

  static func directory(suite: String) -> String {
    repoRoot.appendingPathComponent("SnapshotReferences").appendingPathComponent(suite)
      .appendingPathComponent(deviceFolder).path
  }
}

extension View {
  /// Every environment value a component reads, in one place (round 1 step B changes only this helper): the
  /// device's chrome and size class, dark, Russian, Dynamic Type `.large`, and the poster marks.
  func snapshotEnvironment(chrome: PlatformChrome = ComponentSnapshot.chrome,
                           watchStatus: [Int: WatchStatus] = [:]) -> some View {
    environment(\.platformChrome, chrome)
      .environment(\.horizontalSizeClass, chrome == .phone ? .compact : .regular)
      .environment(\.colorScheme, .dark)
      .environment(\.locale, Locale(identifier: "ru_RU"))
      .environment(\.dynamicTypeSize, .large)
      .environment(\.watchStatus, watchStatus.isEmpty ? .none : WatchStatusMarks(SnapshotWatchStatus(watchStatus)))
  }
}

extension XCTestCase {

  /// Snapshots a SwiftUI view in a hosting controller of the given size, drawn in the app's key window so glass
  /// and materials render. Components: precision 1.0, perceptual 0.98.
  @MainActor
  func assertComponent<V: View>(_ view: V, size: CGSize, named name: String, precision: Float = 1,
                                perceptualPrecision: Float = 0.98, file: StaticString = #filePath,
                                testName: String = #function, line: UInt = #line) {
    UIView.setAnimationsEnabled(false)
    defer { UIView.setAnimationsEnabled(true) }
    let host = UIHostingController(rootView: view.environment(\.colorScheme, .dark))
    host.overrideUserInterfaceStyle = .dark
    let suite = URL(fileURLWithPath: "\(file)").deletingPathExtension().lastPathComponent
    if let message = verifySnapshot(
      of: host,
      as: .image(drawHierarchyInKeyWindow: true, precision: precision, perceptualPrecision: perceptualPrecision,
                 size: size),
      named: name, snapshotDirectory: ComponentSnapshot.directory(suite: suite), file: file, testName: testName,
      line: line) {
      XCTFail(message, file: file, line: line)
    }
  }
}

/// Fixed poster marks for a snapshot.
@MainActor
final class SnapshotWatchStatus: WatchStatusSource {
  private let statuses: [Int: WatchStatus]
  init(_ statuses: [Int: WatchStatus]) { self.statuses = statuses }
  func status(for id: Int) -> WatchStatus? { statuses[id] }
}
