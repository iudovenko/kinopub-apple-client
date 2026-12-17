//
//  SessionGateTests.swift
//  KinoPubBackendTests
//

import XCTest
@testable import KinoPubBackend

final class SessionGateTests: XCTestCase {

  func testOpenGateDoesNotWait() async {
    let gate = SessionGate()
    let start = Date()
    await gate.wait()
    XCTAssertLessThan(Date().timeIntervalSince(start), 0.1)
  }

  func testClosedGateWaitsUntilOpened() async {
    let gate = SessionGate(closed: true, maxWait: 5)
    let start = Date()
    Task {
      try? await Task.sleep(nanoseconds: 300_000_000)
      await gate.open()
    }
    await gate.wait()
    let waited = Date().timeIntervalSince(start)
    XCTAssertGreaterThanOrEqual(waited, 0.25, "Запрос не дождался нового токена")
    XCTAssertLessThan(waited, 2)
  }

  func testAHungRefreshDoesNotHangRequests() async {
    let gate = SessionGate(closed: true, maxWait: 0.3)
    let start = Date()
    await gate.wait()
    XCTAssertLessThan(Date().timeIntervalSince(start), 2, "Запрос завис за закрытыми воротами")
    let stillClosed = await gate.isClosed
    XCTAssertTrue(stillClosed)
  }
}
