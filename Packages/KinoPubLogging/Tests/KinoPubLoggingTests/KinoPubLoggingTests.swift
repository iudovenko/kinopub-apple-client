import XCTest
@testable import KinoPubLogging

final class KinoPubLoggingTests: XCTestCase {

  func testCategoriesAreUnique() {
    let names = [LoggingCategory.viewCycle, .analytics, .backend, .app, .kit].map(\.rawValue)
    XCTAssertEqual(Set(names).count, names.count)
  }
}
