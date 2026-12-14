import XCTest
@testable import KinoPubBackend

private actor Counter {
  private(set) var calls = 0
  func next() -> Int { calls += 1; return calls }
}

final class TaskCoalescerTests: XCTestCase {

  func testSimultaneousCallersShareOneRequest() async throws {
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    async let first = coalescer.value(for: 1) { try await Task.sleep(for: .milliseconds(150)); return await counter.next() }
    async let second = coalescer.value(for: 1) { try await Task.sleep(for: .milliseconds(150)); return await counter.next() }
    let (a, b) = try await (first, second)
    XCTAssertEqual(a, b)
    let calls = await counter.calls
    XCTAssertEqual(calls, 1)
  }

  func testDifferentKeysRunSeparately() async throws {
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    _ = try await coalescer.value(for: 1) { await counter.next() }
    _ = try await coalescer.value(for: 2) { await counter.next() }
    let calls = await counter.calls
    XCTAssertEqual(calls, 2)
  }

  func testAnswerIsKeptForTheTtlAndThenRefetched() async throws {
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    let t0 = Date(timeIntervalSince1970: 1000)
    let first = try await coalescer.value(for: 1, ttl: 60, now: t0) { await counter.next() }
    let cached = try await coalescer.value(for: 1, ttl: 60, now: t0.addingTimeInterval(30)) { await counter.next() }
    XCTAssertEqual(first, cached)
    let callsBefore = await counter.calls
    XCTAssertEqual(callsBefore, 1)
    // Past the ttl a new request is sent (the memo time is set when the answer arrives, i.e. "now").
    let later = try await coalescer.value(for: 1, ttl: 60, now: Date().addingTimeInterval(120)) { await counter.next() }
    XCTAssertEqual(later, 2)
  }

  func testInvalidateForcesANewRequest() async throws {
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    _ = try await coalescer.value(for: 1, ttl: 60) { await counter.next() }
    await coalescer.invalidate()
    let second = try await coalescer.value(for: 1, ttl: 60) { await counter.next() }
    XCTAssertEqual(second, 2)
  }

  func testFailureIsNotKeptAndTheNextCallRetries() async throws {
    struct Boom: Error {}
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    do { _ = try await coalescer.value(for: 1, ttl: 60) { throw Boom() }; XCTFail("expected a throw") } catch {}
    let ok = try await coalescer.value(for: 1, ttl: 60) { await counter.next() }
    XCTAssertEqual(ok, 1)
  }

  func testCancellingACallerDoesNotCancelTheSharedRequest() async throws {
    let coalescer = TaskCoalescer<Int, Int>()
    let counter = Counter()
    let first = Task { try await coalescer.value(for: 1) { try await Task.sleep(for: .milliseconds(200)); return await counter.next() } }
    try await Task.sleep(for: .milliseconds(30))
    let second = Task { try await coalescer.value(for: 1) { await counter.next() } }
    first.cancel()
    let value = try await second.value
    XCTAssertEqual(value, 1)
  }
}
