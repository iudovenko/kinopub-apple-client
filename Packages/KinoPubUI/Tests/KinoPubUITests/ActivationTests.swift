import XCTest
@testable import KinoPubUI

final class ActivationTests: XCTestCase {
  func testQRUsesTheCompleteLinkWhenGiven() {
    let url = ActivationLink.qrURL(verificationUri: "https://kino.pub/device", userCode: "AB12",
                                   complete: "https://kino.pub/device?user_code=AB12", prefillsCode: false)
    XCTAssertEqual(url?.absoluteString, "https://kino.pub/device?user_code=AB12")
  }

  func testQRPlainLinkAndPrefill() {
    XCTAssertEqual(ActivationLink.qrURL(verificationUri: "https://kino.pub/device", userCode: "AB12", complete: nil,
                                        prefillsCode: false)?.absoluteString, "https://kino.pub/device")
    XCTAssertEqual(ActivationLink.qrURL(verificationUri: "kino.pub/device", userCode: "AB12", complete: nil,
                                        prefillsCode: true)?.absoluteString, "https://kino.pub/device?code=AB12")
    XCTAssertEqual(ActivationLink.qrURL(verificationUri: "https://kino.pub/device?x=1", userCode: "AB12", complete: "bad",
                                        prefillsCode: true)?.absoluteString, "https://kino.pub/device?x=1&code=AB12")
  }

  func testDisplayText() {
    XCTAssertEqual(ActivationLink.displayText("https://kino.pub/device/"), "kino.pub/device")
    XCTAssertEqual(ActivationLink.displayText("kino.pub"), "kino.pub")
  }

  func testCountdown() {
    XCTAssertEqual(ActivationCountdown.text(299.2), "5:00")
    XCTAssertEqual(ActivationCountdown.text(59), "0:59")
    XCTAssertEqual(ActivationCountdown.text(0), "0:00")
    XCTAssertEqual(ActivationCountdown.text(-3), "0:00")
    XCTAssertEqual(ActivationCountdown.text(3600), "60:00")
    let now = Date()
    XCTAssertEqual(ActivationCountdown.remaining(until: now.addingTimeInterval(-5), now: now), 0)
    XCTAssertTrue(ActivationCountdown.isExpired(now, now: now))
    XCTAssertFalse(ActivationCountdown.isExpired(now.addingTimeInterval(1), now: now))
  }

  func testQRImage() throws {
    let image = try XCTUnwrap(QRCode.cgImage(for: "https://kino.pub/device", scale: 1))
    XCTAssertEqual(image.width, image.height)
    XCTAssertGreaterThanOrEqual(image.width, 21)
    let other = try XCTUnwrap(QRCode.cgImage(for: "https://kino.pub/device?code=ZZZZ", scale: 1))
    XCTAssertNotEqual(image.dataProvider?.data as Data?, other.dataProvider?.data as Data?)
  }
}
