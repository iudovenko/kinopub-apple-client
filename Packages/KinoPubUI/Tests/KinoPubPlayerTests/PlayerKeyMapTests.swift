import XCTest
@testable import KinoPubPlayer

final class PlayerKeyMapTests: XCTestCase {
  func testTransportKeys() {
    XCTAssertEqual(PlayerKeyMap.command(for: .space), .togglePlay)
    XCTAssertEqual(PlayerKeyMap.command(for: .left), .seek(-10))
    XCTAssertEqual(PlayerKeyMap.command(for: .right), .seek(10))
    XCTAssertEqual(PlayerKeyMap.command(for: .left, modifiers: .shift), .seek(-30))
    XCTAssertEqual(PlayerKeyMap.command(for: .right, modifiers: .shift), .seek(30))
    XCTAssertEqual(PlayerKeyMap.command(for: .up), .volume(0.1))
    XCTAssertEqual(PlayerKeyMap.command(for: .down), .volume(-0.1))
  }

  func testEpisodesAndWindow() {
    XCTAssertEqual(PlayerKeyMap.command(for: .right, modifiers: .command), .nextEpisode)
    XCTAssertEqual(PlayerKeyMap.command(for: .left, modifiers: .command), .previousEpisode)
    XCTAssertEqual(PlayerKeyMap.command(for: .character("e")), .toggleEpisodes)
    XCTAssertEqual(PlayerKeyMap.command(for: .character("F")), .toggleFullScreen)
    XCTAssertEqual(PlayerKeyMap.command(for: .character("f"), modifiers: [.control, .command]), .toggleFullScreen)
    XCTAssertEqual(PlayerKeyMap.command(for: .character("p"), modifiers: [.option, .command]), .togglePictureInPicture)
    XCTAssertEqual(PlayerKeyMap.command(for: .escape), .exitFullScreen)
  }

  func testSystemShortcutsAreLeftAlone() {
    XCTAssertNil(PlayerKeyMap.command(for: .character("w"), modifiers: .command))
    XCTAssertNil(PlayerKeyMap.command(for: .character("q"), modifiers: .command))
    XCTAssertNil(PlayerKeyMap.command(for: .space, modifiers: .command))
    XCTAssertNil(PlayerKeyMap.command(for: .character("x")))
  }
}
