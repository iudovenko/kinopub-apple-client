import Foundation
import XCTest
import KinoPubBackend
@testable import KinoPubUI

final class UserFacingErrorTests: XCTestCase {

  private func backendError(_ json: String) throws -> BackendError {
    try JSONDecoder().decode(BackendError.self, from: Data(json.utf8))
  }

  func testBridgedBadServerResponseIsServerError() {
    // "NSURLErrorDomain, error -1011" from the review screenshots.
    let error = NSError(domain: NSURLErrorDomain, code: -1011)
    XCTAssertEqual(UserFacingError(error)?.kind, .server)
    XCTAssertEqual(UserFacingError(URLError(.badServerResponse))?.kind, .server)
  }

  func testTransportErrors() {
    XCTAssertEqual(UserFacingError(URLError(.notConnectedToInternet))?.kind, .offline)
    XCTAssertEqual(UserFacingError(URLError(.networkConnectionLost))?.kind, .offline)
    XCTAssertEqual(UserFacingError(URLError(.timedOut))?.kind, .timeout)
    XCTAssertEqual(UserFacingError(URLError(.cannotConnectToHost))?.kind, .server)
    XCTAssertEqual(UserFacingError(APIClientError.networkError(URLError(.timedOut)))?.kind, .timeout)
  }

  func testCancellationIsNotShown() {
    XCTAssertNil(UserFacingError(CancellationError()))
    XCTAssertNil(UserFacingError(URLError(.cancelled)))
    XCTAssertNil(UserFacingError(APIClientError.networkError(URLError(.cancelled))))
  }

  func testWrappedUnderlyingError() {
    // AVFoundation style wrapping.
    let underlying = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
    let wrapper = NSError(domain: "AVFoundationErrorDomain", code: -11800, userInfo: [NSUnderlyingErrorKey: underlying])
    XCTAssertEqual(UserFacingError(wrapper)?.kind, .offline)
  }

  func testBackendErrors() throws {
    let unauthorized = try backendError(#"{"status":401,"error":"unauthorized","error_description":null}"#)
    XCTAssertEqual(UserFacingError(APIClientError.networkError(unauthorized))?.kind, .unauthorized)

    let server = try backendError(#"{"status":502,"error":"invalid_client","error_description":"<html>"}"#)
    let mappedServer = UserFacingError(APIClientError.networkError(server))
    XCTAssertEqual(mappedServer?.kind, .server)
    XCTAssertNil(mappedServer?.serverMessage, "5xx must not leak raw server text")

    let notFound = try backendError(#"{"status":404,"error":"invalid_client"}"#)
    XCTAssertEqual(UserFacingError(notFound)?.kind, .notFound)

    let described = try backendError(#"{"status":400,"error":"invalid_client","error_description":"Code expired"}"#)
    XCTAssertEqual(UserFacingError(described)?.serverMessage, "Code expired")
  }

  func testDecodingErrors() {
    let context = DecodingError.Context(codingPath: [], debugDescription: "bad")
    XCTAssertEqual(UserFacingError(APIClientError.decodingError(DecodingError.dataCorrupted(context)))?.kind, .decoding)

    let status = DecodingError.Context(codingPath: [], debugDescription: "Error status 404.")
    XCTAssertEqual(UserFacingError(APIClientError.decodingError(DecodingError.dataCorrupted(status)))?.kind, .notFound)
    let serverStatus = DecodingError.Context(codingPath: [], debugDescription: "Error status 503.")
    XCTAssertEqual(UserFacingError(DecodingError.dataCorrupted(serverStatus))?.kind, .server)
  }

  func testHTMLErrorPageIsServerError() {
    struct Payload: Decodable { let a: Int }
    do {
      _ = try JSONDecoder().decode(Payload.self, from: Data("<html>502 Bad Gateway</html>".utf8))
      XCTFail("must not decode")
    } catch {
      XCTAssertEqual(UserFacingError(APIClientError.decodingError(error))?.kind, .server)
    }
    do {
      _ = try JSONDecoder().decode(Payload.self, from: Data(#"{"b":1}"#.utf8))
      XCTFail("must not decode")
    } catch {
      XCTAssertEqual(UserFacingError(APIClientError.decodingError(error))?.kind, .decoding)
    }
  }

  func testNoStreamAndUnknown() {
    XCTAssertEqual(UserFacingError(APIClientError.urlError)?.kind, .noStream)
    struct Custom: Error {}
    XCTAssertEqual(UserFacingError(Custom())?.kind, .unknown)
  }

  func testPresentation() {
    XCTAssertTrue(UserFacingError(kind: .offline).isRetryable)
    XCTAssertFalse(UserFacingError(kind: .unauthorized).isRetryable)
    XCTAssertEqual(UserFacingError(kind: .server).messageKey, "Error_Toast_Server")
    XCTAssertEqual(UserFacingError(kind: .server, serverMessage: "  ").serverMessage, nil)
    XCTAssertEqual(UserFacingError(kind: .server, serverMessage: "Text").message, "Text")
  }
}

final class ProfileSettingsTests: XCTestCase {

  func testSubscriptionPeriodRoundsDown() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let period = try XCTUnwrap(SubscriptionPeriod(days: 62.7, now: now))
    XCTAssertEqual(period.daysLeft, 62)
    XCTAssertEqual(period.endDate.timeIntervalSince(now), 62.7 * 86_400, accuracy: 0.001)
  }

  func testInactiveOrExpiredSubscription() {
    XCTAssertNil(SubscriptionPeriod(days: 0))
    XCTAssertNil(SubscriptionPeriod(days: -3))
    XCTAssertNil(SubscriptionPeriod(days: 10, isActive: false))
    XCTAssertNil(SubscriptionPeriod(days: .nan))
    XCTAssertEqual(SubscriptionPeriod(days: 0.4)?.daysLeft, 0)
  }

  func testFormattedEndDate() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let date = calendar.date(from: DateComponents(year: 2027, month: 2, day: 15, hour: 12))!
    let period = SubscriptionPeriod(daysLeft: 62, endDate: date)
    XCTAssertTrue(period.formattedEndDate(locale: Locale(identifier: "ru_RU"), calendar: calendar)
      .hasPrefix("15 февраля 2027"))
    XCTAssertEqual(period.formattedEndDate(locale: Locale(identifier: "en_GB"), calendar: calendar), "15 February 2027")
  }

  func testDownloadQualityPreference() {
    let defaults = UserDefaults(suiteName: "ProfileSettingsTests")!
    defaults.removePersistentDomain(forName: "ProfileSettingsTests")
    XCTAssertEqual(DownloadQualityPreference.storedHeight(in: defaults), 720)
    defaults.set(1080, forKey: DownloadQualityPreference.defaultsKey)
    XCTAssertEqual(DownloadQualityPreference.storedHeight(in: defaults), 1080)
    defaults.set(999, forKey: DownloadQualityPreference.defaultsKey)
    XCTAssertEqual(DownloadQualityPreference.storedHeight(in: defaults), 720)

    XCTAssertEqual(DownloadQualityPreference.closest(to: 1080, in: [480, 720, 2160]), 720)
    XCTAssertEqual(DownloadQualityPreference.closest(to: 600, in: [480, 720]), 480)
    XCTAssertNil(DownloadQualityPreference.closest(to: 720, in: []))
    XCTAssertEqual(DownloadQualityPreference.label(for: 2160), "4K")
    XCTAssertEqual(DownloadQualityPreference.label(for: 720), "720p")
  }

  func testShareURL() {
    XCTAssertEqual(PosterContextActions.shareURL(forItemID: 123).absoluteString, "https://kino.pub/item/view/123")
  }
}

final class ImagePipelineTests: XCTestCase {

  func testFileNameIsStableAndSafe() {
    let url = URL(string: "https://cdn.example.com/poster/123.jpg?x=1")!
    let name = ImagePipeline.fileName(for: url)
    XCTAssertEqual(name, ImagePipeline.fileName(for: url))
    XCTAssertEqual(name.count, 64)
    XCTAssertFalse(name.contains("/"))
    XCTAssertNotEqual(name, ImagePipeline.fileName(for: URL(string: "https://cdn.example.com/poster/124.jpg")!))
  }

  func testTrimRemovesOldestFiles() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    for index in 0..<4 {
      let file = directory.appendingPathComponent("\(index)")
      try Data(repeating: 0, count: 100).write(to: file)
      try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(index) * 100)],
                                            ofItemAtPath: file.path)
    }
    ImagePipeline.trim(directory: directory, maxBytes: 350, targetBytes: 200)
    let left = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    XCTAssertEqual(left, ["2", "3"])
  }

  func testPosterURLVariants() {
    let small = URL(string: "https://cdn.example.com/poster/item/small/123.jpg?v=2")!
    XCTAssertEqual(PosterURLVariants.variants(of: small).map(\.absoluteString),
                   ["https://cdn.example.com/poster/item/medium/123.jpg?v=2",
                    "https://cdn.example.com/poster/item/big/123.jpg?v=2"])
    XCTAssertTrue(PosterURLVariants.variants(of: URL(string: "https://cdn.example.com/a/123.jpg")!).isEmpty)
    let big = PosterURLVariants.biggest(of: small)
    XCTAssertTrue(big.pathComponents.contains("big"))
    XCTAssertEqual(PosterURLVariants.biggest(of: big), big)
    let plain = URL(string: "https://cdn.example.com/a/123.jpg")!
    XCTAssertEqual(PosterURLVariants.biggest(of: plain), plain)
  }

  func testOrphanedPosters() {
    XCTAssertEqual(PosterURLVariants.orphaned(removed: ["a", "b", "", "a"], remaining: ["b", "c"]), ["a"])
    XCTAssertTrue(PosterURLVariants.orphaned(removed: [], remaining: ["a"]).isEmpty)
  }

  func testUnpinPosterRemovesEverySize() throws {
    let name = "KinoPubImagesTests-\(UUID().uuidString)"
    let pipeline = ImagePipeline(directoryName: name)
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(name)
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    defer {
      try? FileManager.default.removeItem(at: caches)
      try? FileManager.default.removeItem(at: support)
    }
    let small = URL(string: "https://cdn.example.com/poster/item/small/123.jpg")!
    let big = URL(string: "https://cdn.example.com/poster/item/big/123.jpg")!
    let other = URL(string: "https://cdn.example.com/poster/item/small/124.jpg")!
    for url in [small, big, other] {
      try Data([1]).write(to: support.appendingPathComponent(ImagePipeline.fileName(for: url)))
    }
    pipeline.unpinPoster(small)
    XCTAssertFalse(pipeline.isPinned(small))
    XCTAssertFalse(pipeline.isPinned(big))
    XCTAssertTrue(pipeline.isPinned(other))
  }

  func testDiskReadRefreshesModificationDate() async throws {
    let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
    let name = "KinoPubImagesTests-\(UUID().uuidString)"
    let pipeline = ImagePipeline(directoryName: name)
    let url = URL(string: "https://invalid.invalid/old.png")!
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(name)
    defer {
      try? FileManager.default.removeItem(at: caches)
      try? FileManager.default.removeItem(at: support)
    }
    let file = caches.appendingPathComponent(ImagePipeline.fileName(for: url))
    try png.write(to: file)
    let old = Date(timeIntervalSince1970: 1000)
    try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
    _ = try await pipeline.image(for: url)
    let date = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    XCTAssertGreaterThan(date ?? old, Date(timeIntervalSinceNow: -60))
  }

  func testDecodeRejectsGarbage() {
    XCTAssertNil(ImagePipeline.decode(Data("not an image".utf8)))
  }

  func testServesFromDiskWithoutNetwork() async throws {
    // A 1x1 PNG written straight into the disk cache must load even though the URL is unreachable.
    let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
    let name = "KinoPubImagesTests-\(UUID().uuidString)"
    let pipeline = ImagePipeline(directoryName: name)
    let url = URL(string: "https://invalid.invalid/poster.png")!
    let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent(name)
    defer {
      try? FileManager.default.removeItem(at: caches)
      try? FileManager.default.removeItem(at: support)
    }
    try png.write(to: caches.appendingPathComponent(ImagePipeline.fileName(for: url)))
    let image = try await pipeline.image(for: url, pinned: true)
    XCTAssertEqual(image.width, 1)
    XCTAssertNotNil(pipeline.memoryImage(for: url))
    XCTAssertTrue(FileManager.default.fileExists(atPath: support.appendingPathComponent(ImagePipeline.fileName(for: url)).path))
  }
}

final class SessionAdjustmentTests: XCTestCase {
  func testUnauthorizedWithALiveSessionIsAServerProblemWithRetry() {
    let adjusted = UserFacingError(kind: .unauthorized).adjusted(sessionIsAlive: true)
    XCTAssertEqual(adjusted.kind, .server)
    XCTAssertTrue(adjusted.isRetryable)
  }

  func testUnauthorizedWithoutASessionStaysUnauthorized() {
    XCTAssertEqual(UserFacingError(kind: .unauthorized).adjusted(sessionIsAlive: false).kind, .unauthorized)
  }

  func testOtherKindsAndServerMessagesAreKept() {
    XCTAssertEqual(UserFacingError(kind: .timeout).adjusted(sessionIsAlive: true).kind, .timeout)
    let withMessage = UserFacingError(kind: .unauthorized, serverMessage: "Код истёк")
    XCTAssertEqual(withMessage.adjusted(sessionIsAlive: true), withMessage)
  }
}
