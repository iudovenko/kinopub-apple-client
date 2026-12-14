import XCTest
@testable import KinoPubBackend

private final class Recorder: @unchecked Sendable {
  private let lock = NSLock()
  private var _sleeps: [TimeInterval] = []
  private var _now = Date(timeIntervalSince1970: 10_000)
  var sleeps: [TimeInterval] { lock.withLock { _sleeps } }
  var now: Date { lock.withLock { _now } }
  func sleep(_ seconds: TimeInterval) { lock.withLock { _sleeps.append(seconds); _now = _now.addingTimeInterval(seconds) } }
  func advance(_ seconds: TimeInterval) { lock.withLock { _now = _now.addingTimeInterval(seconds) } }
}

/// Answers from a script of statuses (0 = a timeout error), taking `duration` virtual seconds per call.
private final class FlakySession: URLSessionProtocol, @unchecked Sendable {
  private let lock = NSLock()
  private var script: [Int]
  private(set) var calls = 0
  private(set) var timeouts: [TimeInterval] = []
  private let recorder: Recorder
  private let duration: TimeInterval
  init(_ script: [Int], recorder: Recorder, duration: TimeInterval = 0) { self.script = script; self.recorder = recorder; self.duration = duration }
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let status: Int = lock.withLock {
      calls += 1; timeouts.append(request.timeoutInterval)
      return script.count > 1 ? script.removeFirst() : script[0]
    }
    recorder.advance(duration)
    if status == 0 { throw URLError(.timedOut) }
    let body = status == 200 ? #"{"ok":true}"# : "<html>bad gateway</html>"
    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}

final class RequestResilienceTests: XCTestCase {
  private struct Answer: Decodable { let ok: Bool }
  private let get = RequestData(path: "/v1/history", method: "GET")

  private func client(_ session: FlakySession, _ recorder: Recorder, health: ServerHealth = ServerHealth()) -> APIClient {
    APIClient(baseUrl: "https://example.com", session: session, health: health,
              sleeper: { recorder.sleep($0) }, now: { recorder.now }, jitter: { 0.25 })
  }

  func testBackoffGrowsWithJitterAndStopsAfterTwoRetries() async {
    let recorder = Recorder()
    let session = FlakySession([502], recorder: recorder)
    do { let _: Answer = try await client(session, recorder).performRequest(with: get, decodingType: Answer.self); XCTFail("expected an error") } catch {}
    XCTAssertEqual(session.calls, 3)
    XCTAssertEqual(recorder.sleeps, [1.25, 2.25])
  }

  func testRetrySucceedsAfterATimeout() async throws {
    let recorder = Recorder()
    let session = FlakySession([0, 200], recorder: recorder)
    let answer: Answer = try await client(session, recorder).performRequest(with: get, decodingType: Answer.self)
    XCTAssertTrue(answer.ok)
    XCTAssertEqual(session.calls, 2)
  }

  func testTotalBudgetStopsRetriesOfASlowServer() async {
    let recorder = Recorder()
    // Every attempt burns 20 s: after the first, the next backoff would pass the 35 s budget.
    let session = FlakySession([0], recorder: recorder, duration: 20)
    do { let _: Answer = try await client(session, recorder).performRequest(with: get, decodingType: Answer.self); XCTFail("expected an error") } catch {}
    XCTAssertEqual(session.calls, 2)
  }

  func testEachAttemptGetsAShortTimeoutNotTheSystemDefault() async throws {
    let recorder = Recorder()
    let session = FlakySession([200], recorder: recorder)
    let _: Answer = try await client(session, recorder).performRequest(with: get, decodingType: Answer.self)
    XCTAssertEqual(session.timeouts.first, 20)
  }

  func testWritesAreNeverRetried() async {
    let recorder = Recorder()
    let session = FlakySession([502], recorder: recorder)
    do { let _: Answer = try await client(session, recorder).performRequest(with: RequestData(path: "/v1/watching/marktime", method: "POST"), decodingType: Answer.self); XCTFail() } catch {}
    XCTAssertEqual(session.calls, 1)
    XCTAssertTrue(recorder.sleeps.isEmpty)
  }

  func testBackgroundRequestsRetryOnlyOnce() async {
    let recorder = Recorder()
    let session = FlakySession([502], recorder: recorder)
    let c = client(session, recorder)
    do { let _: Answer = try await RequestPriority.runInBackground { try await c.performRequest(with: self.get, decodingType: Answer.self) }; XCTFail() } catch {}
    XCTAssertEqual(session.calls, 2)
  }

  func testBackgroundRequestIsRefusedWhileServerIsSickButUserRequestGoesThrough() async throws {
    let recorder = Recorder()
    let health = ServerHealth()
    for _ in 0..<3 { await health.record(duration: 1, failed: true, now: recorder.now) }
    let session = FlakySession([200], recorder: recorder)
    let c = client(session, recorder, health: health)
    do {
      let _: Answer = try await RequestPriority.runInBackground { try await c.performRequest(with: self.get, decodingType: Answer.self) }
      XCTFail("background work must stay quiet")
    } catch APIClientError.serverBusy {}
    XCTAssertEqual(session.calls, 0)
    // The user's own request is sent, and its success ends the quiet period.
    let answer: Answer = try await c.performRequest(with: get, decodingType: Answer.self)
    XCTAssertTrue(answer.ok)
    let status = await health.status(now: recorder.now)
    XCTAssertEqual(status, .ok)
  }

  func testHealthStates() async {
    let health = ServerHealth()
    let t0 = Date(timeIntervalSince1970: 0)
    var status = await health.status(now: t0)
    XCTAssertEqual(status, .ok)
    for _ in 0..<3 { await health.record(duration: 6, failed: false, now: t0) }
    status = await health.status(now: t0)
    XCTAssertEqual(status, .slow)
    for _ in 0..<3 { await health.record(duration: 1, failed: true, now: t0) }
    status = await health.status(now: t0)
    XCTAssertEqual(status, .sick)
    // Quiet only for a while: after that, background work may probe again.
    status = await health.status(now: t0.addingTimeInterval(60))
    XCTAssertNotEqual(status, .sick)
  }

  func testGateRunsAtMostTwoBackgroundJobsAtOnce() async {
    let gate = BackgroundGate(limit: 2)
    final class Probe: @unchecked Sendable { let lock = NSLock(); var current = 0; var peak = 0
      func enter() { lock.withLock { current += 1; peak = max(peak, current) } }
      func leave() { lock.withLock { current -= 1 } } }
    let probe = Probe()
    await withTaskGroup(of: Void.self) { group in
      for _ in 0..<6 {
        group.addTask { await gate.run { probe.enter(); try? await Task.sleep(for: .milliseconds(40)); probe.leave() } }
      }
    }
    XCTAssertEqual(probe.peak, 2)
  }
}
