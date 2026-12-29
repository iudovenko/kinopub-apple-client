import XCTest
@testable import KinoPubUI

/// The backdrop follows the focus once it rests, not every poster it passes (docs/specs/tvos-1.3.md §1).
@MainActor
final class FocusedArtTests: XCTestCase {
  private let a = URL(string: "https://example.com/a.jpg")!
  private let b = URL(string: "https://example.com/b.jpg")!
  private let c = URL(string: "https://example.com/c.jpg")!

  func testFirstArtShowsAtOnce() {
    let art = FocusedArt(settle: .milliseconds(50))
    art.show(a)
    XCTAssertEqual(art.url, a)
  }

  func testNextArtWaitsForTheFocusToRest() async throws {
    let art = FocusedArt(settle: .milliseconds(50))
    art.show(a)
    art.show(b)
    XCTAssertEqual(art.url, a, "Changed before the focus rested")
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(art.url, b)
  }

  func testRunOverPostersShowsOnlyTheLast() async throws {
    let art = FocusedArt(settle: .milliseconds(80))
    art.show(a)
    art.show(b)
    try await Task.sleep(for: .milliseconds(20))
    art.show(c)
    try await Task.sleep(for: .milliseconds(250))
    XCTAssertEqual(art.url, c)
  }

  func testNilKeepsWhatIsShown() async throws {
    let art = FocusedArt(settle: .milliseconds(50))
    art.show(a)
    art.show(nil)
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(art.url, a)
  }
}
