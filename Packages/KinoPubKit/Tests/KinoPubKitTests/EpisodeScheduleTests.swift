import XCTest
@testable import KinoPubKit

final class EpisodeScheduleTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private func day(_ offset: Double) -> Date { now.addingTimeInterval(offset * 24 * 3600) }

  private func schedule(ended: Bool = false) -> EpisodeSchedule {
    EpisodeSchedule(airings: [.init(season: 2, number: 3, date: day(7)), .init(season: 2, number: 1, date: day(-7)),
                              .init(season: 2, number: 2, date: day(-2)), .init(season: 1, number: 9, date: day(-400))],
                    hasEnded: ended)
  }

  func testNext() {
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 2, now: now), .airs(.init(season: 2, number: 3, date: day(7))))
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 1, now: now), .awaited(.init(season: 2, number: 2, date: day(-2))))
    XCTAssertEqual(schedule().next(afterSeason: 2, number: 3, now: now), .unknown)
    XCTAssertEqual(schedule(ended: true).next(afterSeason: 2, number: 3, now: now), .ended)
  }

  func testLongAiredEpisodesAreNotPromised() {
    XCTAssertEqual(schedule().upcoming(afterSeason: 1, number: 1, now: now).map(\.number), [1, 2, 3])
  }

  func testUpcomingAndDates() {
    XCTAssertEqual(schedule().upcoming(afterSeason: 2, number: 2, now: now).map(\.id), ["airing.2.3"])
    XCTAssertEqual(schedule().date(season: 2, number: 2), day(-2))
    XCTAssertNil(schedule().date(season: 3, number: 1))
  }

  func testParse() throws {
    let json = """
    {"id":1,"status":"Running","_embedded":{"episodes":[
      {"season":1,"number":1,"airstamp":"2026-08-12T12:00:00+00:00"},
      {"season":1,"number":null,"airstamp":"2026-08-13T12:00:00+00:00"},
      {"season":1,"number":2,"airstamp":null}]}}
    """
    let parsed = try XCTUnwrap(EpisodeScheduleLoader.parse(Data(json.utf8)))
    XCTAssertFalse(parsed.hasEnded)
    XCTAssertEqual(parsed.airings.map(\.number), [1])
    XCTAssertNotNil(parsed.date(season: 1, number: 1))
    XCTAssertNil(EpisodeScheduleLoader.parse(Data("[]".utf8)))
  }

  // MARK: - The loader, against a stub (no network)

  override func setUp() {
    super.setUp()
    ScheduleStub.reset()
  }

  private func loader(enabled: Bool) -> EpisodeScheduleLoader {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [ScheduleStub.self]
    return EpisodeScheduleLoader(session: EpisodeScheduleLoader.makeSession(configuration: configuration),
                                 isEnabled: { enabled })
  }

  func testTurnedOffSendsNothing() async {
    let schedule = await loader(enabled: false).schedule(imdb: 1190634)
    XCTAssertNil(schedule)
    XCTAssertEqual(ScheduleStub.requests, [])
  }

  func testLoadsByIMDbAndCaches() async throws {
    let loader = loader(enabled: true)
    let loaded = await loader.schedule(imdb: 1190634)
    let schedule = try XCTUnwrap(loaded)
    XCTAssertEqual(schedule.airings.count, 2)
    XCTAssertTrue(schedule.hasEnded)
    XCTAssertEqual(ScheduleStub.requests, ["/lookup/shows?imdb=tt1190634", "/shows/42?embed=episodes"])
    _ = await loader.schedule(imdb: 1190634)
    XCTAssertEqual(ScheduleStub.requests.count, 2, "the second ask comes from the cache")
    await loader.clear()
    _ = await loader.schedule(imdb: 1190634)
    XCTAssertEqual(ScheduleStub.requests.count, 4, "a cleared cache asks again")
  }

  func testNoSuchShowIsNil() async {
    ScheduleStub.lookupStatus = 404
    let schedule = await loader(enabled: true).schedule(imdb: 7)
    XCTAssertNil(schedule)
    XCTAssertEqual(ScheduleStub.requests.count, 1)
  }

  func testNoIMDbSendsNothing() async {
    let schedule = await loader(enabled: true).schedule(imdb: 0)
    XCTAssertNil(schedule)
    XCTAssertEqual(ScheduleStub.requests, [])
  }
}

/// Answers TVmaze's two requests from memory and counts them.
final class ScheduleStub: URLProtocol, @unchecked Sendable {
  private static let lock = NSLock()
  nonisolated(unsafe) private static var log: [String] = []
  nonisolated(unsafe) static var lookupStatus = 200

  static var requests: [String] { lock.withLock { log } }

  static func reset() {
    lock.withLock {
      log = []
      lookupStatus = 200
    }
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    let path = url.path + (url.query.map { "?" + $0 } ?? "")
    let status = Self.lock.withLock { () -> Int in
      Self.log.append(path)
      return url.path.hasPrefix("/lookup") ? Self.lookupStatus : 200
    }
    let body = url.path.hasPrefix("/lookup") ? #"{"id":42}"#
      : #"{"id":42,"status":"Ended","_embedded":{"episodes":[{"season":1,"number":1,"airstamp":"2020-01-01T12:00:00+00:00"},{"season":1,"number":2,"airstamp":"2020-01-08T12:00:00+00:00"}]}}"#
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
