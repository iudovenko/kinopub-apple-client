import XCTest
@testable import KinoPubUI

final class ScreenClassTests: XCTestCase {
  func testPhonesAndTheFoldablesOuterScreenArePhoneScreens() {
    XCTAssertTrue(ScreenClass.isPhoneScreen(isPhoneIdiom: true, screenSize: CGSize(width: 402, height: 874)))
    XCTAssertTrue(ScreenClass.isPhoneScreen(isPhoneIdiom: true, screenSize: CGSize(width: 874, height: 402)))
    XCTAssertTrue(ScreenClass.isPhoneScreen(isPhoneIdiom: true, screenSize: CGSize(width: 466, height: 678)))
  }

  func testTheFoldablesInnerScreenAndIPadsAreNot() {
    XCTAssertFalse(ScreenClass.isPhoneScreen(isPhoneIdiom: true, screenSize: CGSize(width: 669, height: 951)))
    XCTAssertFalse(ScreenClass.isPhoneScreen(isPhoneIdiom: true, screenSize: CGSize(width: 951, height: 669)))
    XCTAssertFalse(ScreenClass.isPhoneScreen(isPhoneIdiom: false, screenSize: CGSize(width: 744, height: 1133)))
    XCTAssertFalse(ScreenClass.isPhoneScreen(isPhoneIdiom: false, screenSize: CGSize(width: 500, height: 500)))
  }
}
