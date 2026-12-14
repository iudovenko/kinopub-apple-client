import XCTest
@testable import KinoPubBackend

final class ContinueMoviesTests: XCTestCase {

  private func movie(_ id: Int) -> WatchingMovie {
    let json = #"{"id":\#(id),"title":"M\#(id)","type":"movie","subtype":""}"#
    return try! JSONDecoder().decode(WatchingMovie.self, from: Data(json.utf8))
  }

  private func watch(time: Double, status: Int = 0, duration: Double? = nil) -> WatchData {
    let d = duration.map { ",\"duration\":\($0)" } ?? ""
    let json = #"{"item":{"videos":[{"id":1,"number":1,"title":"x","time":\#(time),"status":\#(status)\#(d)}]}}"#
    return try! JSONDecoder().decode(WatchData.self, from: Data(json.utf8))
  }

  private func history(time: Double?, duration: Double?) -> HistoryEntry {
    let media = duration.map { HistoryEntry.Media(id: nil, number: nil, snumber: nil, title: nil, duration: $0, thumbnail: nil) }
    return HistoryEntry(time: time, counter: nil, lastSeen: nil, item: .init(id: 1, title: "M", type: "movie", year: nil, posters: nil), media: media)
  }

  func testDecodesLiveShapedAnswer() throws {
    let json = #"{"items":[{"id":128776,"posters":{"big":"b","medium":"m","small":"s"},"subtype":"","title":"Одиссея / The Odyssey","type":"movie"}],"status":200}"#
    let response = try JSONDecoder().decode(WatchingMoviesResponse.self, from: Data(json.utf8))
    XCTAssertEqual(response.items.map(\.id), [128776])
    XCTAssertNil(response.items[0].posters?.wide)
  }

  func testWatchDataDecodesWithAndWithoutDuration() {
    XCTAssertNil(watch(time: 5).item.videos?.first?.duration)
    XCTAssertEqual(watch(time: 5, duration: 100).item.videos?.first?.duration, 100)
  }

  func testCandidatesSkipShownDuplicatesAndRespectLimit() {
    let list = [movie(1), movie(2), movie(2), movie(3), movie(4)]
    XCTAssertEqual(ContinueMovies.candidates(shown: [1], watching: list, limit: 2).map(\.id), [2, 3])
    XCTAssertTrue(ContinueMovies.candidates(shown: [128776], watching: [movie(128776)], limit: 6).isEmpty)
    XCTAssertEqual(ContinueMovies.candidates(shown: [], watching: list, limit: 10).map(\.id), [1, 2, 3, 4])
  }

  func testFinishedMovieIsDropped() {
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 9000, status: 1), fallback: nil), .drop)
  }

  func testNeverStartedMovieIsDropped() {
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 0), fallback: nil), .drop)
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 0), fallback: history(time: 0, duration: 100)), .drop)
  }

  func testProgressUsesHistoryDurationAsFallback() {
    guard case .show(let fraction?) = ContinueMovies.progress(watch: watch(time: 139), fallback: history(time: 139, duration: 10355)) else {
      return XCTFail("expected a progress bar")
    }
    XCTAssertEqual(fraction, 139.0 / 10355.0, accuracy: 0.0001)
  }

  func testProgressPrefersServerDurationAndClamps() {
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 50, duration: 100), fallback: history(time: 1, duration: 9999)), .show(fraction: 0.5))
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 500, duration: 100), fallback: nil), .show(fraction: 1))
  }

  func testUnknownLengthShowsWithoutBar() {
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 30), fallback: nil), .show(fraction: nil))
  }

  func testResumeTimeFallsBackToHistory() {
    XCTAssertEqual(ContinueMovies.progress(watch: watch(time: 0), fallback: history(time: 50, duration: 100)), .show(fraction: 0.5))
  }

  func testSyntheticEntryKeepsIdTitleAndTime() {
    let entry = ContinueMovies.entry(for: movie(7), time: 42)
    XCTAssertEqual(entry.item.id, 7)
    XCTAssertEqual(entry.item.title, "M7")
    XCTAssertEqual(entry.time, 42)
    XCTAssertFalse(entry.isSeries)
  }

  func testFetchWatchingMoviesHitsTheMoviesEndpoint() async throws {
    final class Session: URLSessionProtocol, @unchecked Sendable {
      var requests: [URLRequest] = []
      func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let body = #"{"items":[{"id":3,"title":"T","type":"movie"}],"status":200}"#
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
      }
    }
    let session = Session()
    let actions = UserActionsServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session))
    let movies = try await actions.fetchWatchingMovies()
    XCTAssertEqual(movies.map(\.id), [3])
    XCTAssertEqual(session.requests.count, 1)
    XCTAssertEqual(session.requests.first?.url?.path, "/v1/watching/movies")
    XCTAssertEqual(session.requests.first?.httpMethod, "GET")
  }
}
