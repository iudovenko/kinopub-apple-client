import XCTest
@testable import KinoPubUI

final class StreamQualityPreferenceTests: XCTestCase {

  private var defaults: UserDefaults!
  private var suiteName: String!

  override func setUp() {
    super.setUp()
    suiteName = "StreamQualityPreferenceTests.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  func testAutomaticByDefaultAndForJunk() {
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), StreamQualityPreference.automatic)
    defaults.set(999, forKey: StreamQualityPreference.defaultsKey)
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), StreamQualityPreference.automatic)
  }

  func testReadsLabels() {
    XCTAssertEqual(StreamQualityPreference.height(of: "1080p"), 1080)
    XCTAssertEqual(StreamQualityPreference.height(of: "2160p"), 2160)
    XCTAssertEqual(StreamQualityPreference.height(of: "4K"), 2160)
    XCTAssertNil(StreamQualityPreference.height(of: "HD"))
  }

  func testPicksTheBestNotAboveThePreferred() {
    let labels = ["480p", "720p", "1080p", "4K"]
    XCTAssertNil(StreamQualityPreference.pick(preferred: 0, from: labels))
    XCTAssertEqual(StreamQualityPreference.pick(preferred: 1080, from: labels), "1080p")
    XCTAssertEqual(StreamQualityPreference.pick(preferred: 2160, from: labels), "4K")
    XCTAssertEqual(StreamQualityPreference.pick(preferred: 2160, from: ["720p", "1080p"]), "1080p")
    // Nothing small enough: the smallest offered.
    XCTAssertEqual(StreamQualityPreference.pick(preferred: 720, from: ["1080p", "4K"]), "1080p")
    XCTAssertNil(StreamQualityPreference.pick(preferred: 1080, from: []))
  }

  func testRemembersThePlayerChoice() {
    StreamQualityPreference.save(label: "4K", to: defaults)
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), 2160)
    StreamQualityPreference.save(label: "480p", to: defaults)
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), 720)
    StreamQualityPreference.save(label: "HD", to: defaults)
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), 720)
    StreamQualityPreference.save(label: nil, to: defaults)
    XCTAssertEqual(StreamQualityPreference.storedHeight(in: defaults), StreamQualityPreference.automatic)
  }
}
