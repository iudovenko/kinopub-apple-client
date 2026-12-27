//
//  HLSDownloadEngineTests.swift
//
//  Runs the whole engine against a URLProtocol stub (no network): playlists -> segments -> validation -> entry.
//

import XCTest
@testable import KinoPubKit

/// Serves canned responses by URL path and counts requests.
final class StubURLProtocol: URLProtocol {
  struct Response { var status: Int; var body: Data }

  private static let lock = NSLock()
  nonisolated(unsafe) private static var responses: [String: Response] = [:]
  /// Path -> statuses to answer before the real response (e.g. [500] = fail once).
  nonisolated(unsafe) private static var failures: [String: [Int]] = [:]
  nonisolated(unsafe) private static var counts: [String: Int] = [:]

  static func reset() {
    lock.lock(); defer { lock.unlock() }
    responses = [:]; failures = [:]; counts = [:]
  }
  static func set(_ path: String, status: Int = 200, body: String) {
    lock.lock(); defer { lock.unlock() }
    responses[path] = Response(status: status, body: Data(body.utf8))
  }
  static func fail(_ path: String, with statuses: [Int]) {
    lock.lock(); defer { lock.unlock() }
    failures[path] = statuses
  }
  static func count(_ path: String) -> Int {
    lock.lock(); defer { lock.unlock() }
    return counts[path] ?? 0
  }
  static func totalCount(prefix: String) -> Int {
    lock.lock(); defer { lock.unlock() }
    return counts.filter { $0.key.hasPrefix(prefix) }.values.reduce(0, +)
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    let path = request.url?.path ?? ""
    Self.lock.lock()
    Self.counts[path, default: 0] += 1
    var response = Self.responses[path] ?? Response(status: 404, body: Data("<html>404</html>".utf8))
    if var pending = Self.failures[path], !pending.isEmpty {
      response = Response(status: pending.removeFirst(), body: Data("<html>error page</html>".utf8))
      Self.failures[path] = pending
    }
    Self.lock.unlock()

    let http = HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: nil)!
    client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: response.body)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

final class HLSDownloadEngineTests: XCTestCase {

  private var saver: TempFileSaver!
  private var database: DownloadedFilesDatabase<String>!
  private var managers: [DownloadManager<String>] = []

  private let masterURL = URL(string: "https://api.example.com/manifest/hls4/ep1/master.m3u8?token=t")!

  override func setUp() {
    super.setUp()
    StubURLProtocol.reset()
    saver = TempFileSaver()
    database = DownloadedFilesDatabase<String>(fileSaver: saver)
    serveFakeStream(segments: 5)
  }

  override func tearDown() {
    managers.forEach { manager in manager.activeDownloads.keys.forEach(manager.removeDownload) }
    managers = []
    StubURLProtocol.reset()
    super.tearDown()
  }

  private func makeManager() -> DownloadManager<String> {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let manager = DownloadManager<String>(fileSaver: saver, database: database, configuration: config,
                                          playlistSession: URLSession(configuration: config))
    manager.retryBaseDelay = 0.01
    managers.append(manager)
    return manager
  }

  /// Master with two audio tracks and one subtitle track; 5 video, 5 + 5 audio and 1 subtitle segment.
  private func serveFakeStream(segments: Int) {
    StubURLProtocol.set("/manifest/hls4/ep1/master.m3u8", body: """
    #EXTM3U
    #EXT-X-VERSION:4
    #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio480",NAME="01. Дубляж (RUS)",LANGUAGE="rus",DEFAULT=YES,URI="https://cdn.example.net/a/rus.m3u8"
    #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio480",NAME="02. Оригинал (ENG)",LANGUAGE="eng",DEFAULT=NO,URI="https://cdn.example.net/a/eng.m3u8"
    #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",LANGUAGE="eng",URI="https://cdn.example.net/s/eng.m3u8"
    #EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=720x402,AUDIO="audio480",SUBTITLES="sub"
    https://cdn.example.net/v/index.m3u8
    """)
    StubURLProtocol.set("/v/index.m3u8", body: HLSFixtures.media(count: segments, base: "https://cdn.example.net/v/"))
    StubURLProtocol.set("/a/rus.m3u8", body: HLSFixtures.media(count: segments, base: "https://cdn.example.net/a/rus/", ext: "aac"))
    StubURLProtocol.set("/a/eng.m3u8", body: HLSFixtures.media(count: segments, base: "https://cdn.example.net/a/eng/", ext: "aac"))
    StubURLProtocol.set("/s/eng.m3u8", body: HLSFixtures.media(count: 1, base: "https://cdn.example.net/s/", ext: "vtt"))
    for index in 0..<segments {
      StubURLProtocol.set("/v/seg-\(index).ts", body: "video-\(index)")
      StubURLProtocol.set("/a/rus/seg-\(index).aac", body: "rus-\(index)")
      StubURLProtocol.set("/a/eng/seg-\(index).aac", body: "eng-\(index)")
    }
    StubURLProtocol.set("/s/seg-0.vtt", body: "WEBVTT\n")
  }

  private func waitUntil(_ timeout: TimeInterval = 10, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  private var downloadDirectory: URL { saver.getDocumentsDirectoryURL(forFilename: "Downloads/ep1") }

  private let selection = HLSDownloadSelection(quality: 480, audioNames: ["01. Дубляж (RUS)", "02. Оригинал (ENG)"],
                                               subtitleNames: ["English"])

  // MARK: Tests

  func testInspectListsTheChoices() async throws {
    let info = try await makeManager().inspect(masterURL: masterURL)
    XCTAssertEqual(info.qualities.map(\.label), ["480p"])
    XCTAssertEqual(info.audioTracks.map(\.name), ["01. Дубляж (RUS)", "02. Оригинал (ENG)"])
    XCTAssertEqual(info.subtitleTracks.map(\.name), ["English"])
  }

  func testDownloadProducesLocalStreamAndEntry() throws {
    let manager = makeManager()
    let download = try XCTUnwrap(manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
    XCTAssertEqual(download.state, .queued)

    waitUntil { self.database.readData()?.isEmpty == false }

    let entry = try XCTUnwrap(database.readData()?.first)
    XCTAssertEqual(entry.localFilename, "Downloads/ep1/master.m3u8")
    XCTAssertEqual(entry.metadata, "meta")
    XCTAssertGreaterThan(entry.sizeOnDisk ?? 0, 0)
    XCTAssertTrue(manager.activeDownloads.isEmpty)

    let fm = FileManager.default
    let master = try String(contentsOf: downloadDirectory.appendingPathComponent("master.m3u8"), encoding: .utf8)
    XCTAssertTrue(master.contains("URI=\"audio_0/index.m3u8\""))
    XCTAssertTrue(master.contains("URI=\"audio_1/index.m3u8\""))
    XCTAssertTrue(master.contains("URI=\"sub_0/index.m3u8\""))
    XCTAssertTrue(master.hasSuffix("video/index.m3u8\n"))
    for index in 0..<5 {
      let segment = downloadDirectory.appendingPathComponent(String(format: "video/%05d.ts", index))
      XCTAssertEqual(try String(contentsOf: segment, encoding: .utf8), "video-\(index)")
      XCTAssertTrue(fm.fileExists(atPath: downloadDirectory.appendingPathComponent(String(format: "audio_1/%05d.aac", index)).path))
    }
    XCTAssertTrue(fm.fileExists(atPath: downloadDirectory.appendingPathComponent("sub_0/00000.vtt").path))
    XCTAssertFalse(fm.fileExists(atPath: downloadDirectory.appendingPathComponent("manifest.json").path),
                   "the manifest is dropped once the entry is saved")
    let videoPlaylist = try String(contentsOf: downloadDirectory.appendingPathComponent("video/index.m3u8"), encoding: .utf8)
    XCTAssertFalse(videoPlaylist.contains("http"))
    XCTAssertTrue(videoPlaylist.hasSuffix("#EXT-X-ENDLIST\n"))
  }

  func testErrorAnswersAreRetriedAndNeverStored() throws {
    StubURLProtocol.fail("/v/seg-2.ts", with: [500, 504])
    let manager = makeManager()
    manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta")

    waitUntil { self.database.readData()?.isEmpty == false }

    XCTAssertEqual(StubURLProtocol.count("/v/seg-2.ts"), 3)
    let segment = downloadDirectory.appendingPathComponent("video/00002.ts")
    XCTAssertEqual(try String(contentsOf: segment, encoding: .utf8), "video-2")
  }

  func testPermanentFailureEndsInFailedStateAndResumeRecovers() throws {
    StubURLProtocol.fail("/v/seg-1.ts", with: [404, 404, 404])
    let manager = makeManager()
    manager.maxAttempts = 3
    let download = try XCTUnwrap(manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))

    waitUntil { download.state == .failed }
    XCTAssertEqual(download.state, .failed)
    XCTAssertEqual(download.failureReason, .server(status: 404))
    XCTAssertNil(download.bytesPerSecond)
    XCTAssertNil(database.readData())
    XCTAssertFalse(FileManager.default.fileExists(atPath: downloadDirectory.appendingPathComponent("video/00001.ts").path))

    download.resume()
    XCTAssertNil(download.failureReason)
    waitUntil { self.database.readData()?.isEmpty == false }
    XCTAssertEqual(database.readData()?.count, 1)
  }

  /// Simulates a relaunch: part of the segments is on disk, the manifest says so; a new manager must fetch only
  /// the missing ones.
  func testResumeAfterRelaunchFetchesOnlyMissingSegments() throws {
    // First run: prepare and pause right away, then put 3 video segments on disk "from an earlier run".
    let first = makeManager()
    let download = try XCTUnwrap(first.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
    download.pause()
    waitUntil { download.manifest.files != nil }
    XCTAssertEqual(download.state, .paused)
    let manifestURL = downloadDirectory.appendingPathComponent("manifest.json")
    XCTAssertTrue(FileManager.default.fileExists(atPath: manifestURL.path))
    XCTAssertEqual(HLSDownloadManifest<String>.load(from: downloadDirectory)?.isPaused, true, "pause is persisted")

    // Wipe whatever the first run fetched and plant a partial state.
    let videoDir = downloadDirectory.appendingPathComponent("video")
    for item in try FileManager.default.contentsOfDirectory(atPath: videoDir.path) where item.hasSuffix(".ts") {
      try FileManager.default.removeItem(at: videoDir.appendingPathComponent(item))
    }
    for index in 0..<3 {
      try Data("old-\(index)".utf8).write(to: videoDir.appendingPathComponent(String(format: "%05d.ts", index)))
    }
    var manifest = try XCTUnwrap(HLSDownloadManifest<String>.load(from: downloadDirectory))
    manifest.isPaused = false
    try manifest.save(to: downloadDirectory)
    first.activeDownloads.values.forEach { $0.manager = nil }   // the "terminated" app

    StubURLProtocol.reset()
    serveFakeStream(segments: 5)

    // Relaunch.
    let second = makeManager()
    let restored = try XCTUnwrap(second.activeDownloads["ep1"])
    XCTAssertEqual(restored.manifest.completedSizes.count, 3, "disk state is reconciled on launch")
    XCTAssertGreaterThan(restored.progress, 0)

    waitUntil { self.database.readData()?.isEmpty == false }
    XCTAssertEqual(database.readData()?.count, 1)
    XCTAssertEqual(StubURLProtocol.count("/v/seg-0.ts"), 0)
    XCTAssertEqual(StubURLProtocol.count("/v/seg-2.ts"), 0)
    XCTAssertEqual(StubURLProtocol.count("/v/seg-3.ts"), 1)
    XCTAssertEqual(StubURLProtocol.count("/v/seg-4.ts"), 1)
    XCTAssertEqual(try String(contentsOf: videoDir.appendingPathComponent("00000.ts"), encoding: .utf8), "old-0")
  }

  func testPausedDownloadStaysPausedAfterRelaunch() throws {
    let first = makeManager()
    let download = try XCTUnwrap(first.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
    download.pause()
    waitUntil { download.manifest.files != nil }
    first.activeDownloads.values.forEach { $0.manager = nil }

    StubURLProtocol.reset()
    serveFakeStream(segments: 5)
    let second = makeManager()
    XCTAssertEqual(second.activeDownloads["ep1"]?.state, .paused)
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    XCTAssertEqual(StubURLProtocol.totalCount(prefix: "/v/seg"), 0)
  }

  func testPauseAllAndResumeAll() throws {
    let manager = makeManager()
    let download = try XCTUnwrap(manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
    manager.pauseAll()
    XCTAssertEqual(download.state, .paused)
    manager.resumeAll()
    XCTAssertNotEqual(download.state, .paused)
    waitUntil { self.database.readData()?.isEmpty == false }
    XCTAssertEqual(database.readData()?.count, 1)
  }

  func testSegmentRequestsHonourTheWiFiOnlySetting() {
    let url = URL(string: "https://cdn.example.net/v/seg-0.ts")!
    let restricted = DownloadManager<String>.request(for: url, wifiOnly: true)
    XCTAssertFalse(restricted.allowsCellularAccess)
    XCTAssertFalse(restricted.allowsExpensiveNetworkAccess)
    let open = DownloadManager<String>.request(for: url, wifiOnly: false)
    XCTAssertTrue(open.allowsCellularAccess)
    XCTAssertTrue(open.allowsExpensiveNetworkAccess)
  }

  /// «Скачать сейчас»: with Wi-Fi only on, one download is let over cellular; the setting itself stays on.
  func testDownloadNowLetsOneDownloadUseCellular() throws {
    let key = DownloadManager<String>.wifiOnlyDefaultsKey
    let previous = UserDefaults.standard.object(forKey: key)
    defer { UserDefaults.standard.set(previous, forKey: key) }
    UserDefaults.standard.set(true, forKey: key)
    let manager = makeManager()
    let download = try XCTUnwrap(manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
    manager.downloadNow(id: "ep1")
    XCTAssertTrue(manager.cellularAllowed.contains("ep1"))
    XCTAssertTrue(manager.isWiFiOnly, "Настройка «только по Wi‑Fi» не должна выключаться")
    for task in download.inFlight.values {
      XCTAssertEqual(task.originalRequest?.allowsCellularAccess, true)
    }
    manager.downloadNow(id: "missing")
    XCTAssertFalse(manager.cellularAllowed.contains("missing"))
    waitUntil { self.database.readData()?.isEmpty == false }
  }

  func testOutOfSpaceErrorsAreRecognised() {
    XCTAssertTrue(DownloadManager<String>.isOutOfSpace(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)))
    let wrapped = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                          userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))])
    XCTAssertTrue(DownloadManager<String>.isOutOfSpace(wrapped))
    XCTAssertFalse(DownloadManager<String>.isOutOfSpace(NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError)))
  }

  /// Relaunched in the background: the system must not suspend the app while a download is being prepared or checked.
  func testBackgroundHandlerWaitsForTheWorkInHand() throws {
    let manager = makeManager()
    var isReleased = false
    manager.backgroundCompletionHandler = { isReleased = true }
    let download = try XCTUnwrap(manager.startDownload(id: "ep1", masterURL: masterURL,
                                                       selection: HLSDownloadSelection(quality: 402), metadata: "Episode 1"))
    XCTAssertTrue(download.isPreparing)
    manager.urlSessionDidFinishEvents(forBackgroundURLSession: manager.session)
    waitUntil { isReleased || !download.isPreparing }
    XCTAssertFalse(download.isPreparing)
    waitUntil { isReleased }
    XCTAssertTrue(isReleased)
    XCTAssertNil(manager.backgroundCompletionHandler)
    waitUntil { manager.activeDownloads.isEmpty }
  }

  func testCancelDeletesTheDirectory() throws {
    let manager = makeManager()
    manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta")
    manager.removeDownload(id: "ep1")
    XCTAssertTrue(manager.activeDownloads.isEmpty)
    XCTAssertFalse(FileManager.default.fileExists(atPath: downloadDirectory.path))
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    XCTAssertNil(database.readData())
  }

  func testStartingTwiceReturnsTheSameDownloadAndFinishedOnesAreSkipped() throws {
    let manager = makeManager()
    let a = manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta")
    let b = manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta")
    XCTAssertTrue(a === b)
    waitUntil { self.database.readData()?.isEmpty == false }
    XCTAssertNil(manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta"))
  }

  func testLeftoverManifestOfAFinishedDownloadIsDropped() throws {
    let manager = makeManager()
    manager.startDownload(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta")
    waitUntil { self.database.readData()?.isEmpty == false }
    // Simulate a crash between saving the entry and removing the manifest.
    let manifest = HLSDownloadManifest<String>(id: "ep1", masterURL: masterURL, selection: selection, metadata: "meta",
                                               createdAt: Date(), isPaused: false)
    try manifest.save(to: downloadDirectory)
    manager.activeDownloads.values.forEach { $0.manager = nil }

    let relaunched = makeManager()
    XCTAssertNil(relaunched.activeDownloads["ep1"])
    XCTAssertFalse(FileManager.default.fileExists(atPath: downloadDirectory.appendingPathComponent("manifest.json").path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: downloadDirectory.appendingPathComponent("master.m3u8").path))
  }

  func testIdentifiersAreSanitized() {
    XCTAssertEqual(DownloadManager<String>.sanitize("12_s1_e2"), "12_s1_e2")
    XCTAssertEqual(DownloadManager<String>.sanitize("a/b c"), "a_b_c")
    XCTAssertEqual(DownloadManager<String>.parse("ep1/video/00001.ts")?.1, "video/00001.ts")
  }
}
