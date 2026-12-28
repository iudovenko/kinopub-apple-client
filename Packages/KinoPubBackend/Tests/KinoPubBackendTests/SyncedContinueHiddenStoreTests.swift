import XCTest
@testable import KinoPubBackend

final class SyncedContinueHiddenStoreTests: XCTestCase {

  private final class Cloud: KeyValueCloud {
    var values: [String: Data] = [:]
    func cloudData(forKey key: String) -> Data? { values[key] }
    func setCloudData(_ data: Data?, forKey key: String) { values[key] = data }
    func cloudKeys() -> [String] { Array(values.keys) }
  }

  private func mark(at seconds: Double) -> ContinueHiddenMark {
    ContinueHiddenMark(lastSeen: 1, time: 10, season: nil, episode: nil, hiddenAt: Date(timeIntervalSince1970: seconds))
  }

  private func device(_ cloud: Cloud, now: Double = 1000) -> SyncedContinueHiddenStore {
    SyncedContinueHiddenStore(local: InMemoryContinueHiddenStore(), cloud: cloud,
                              now: { Date(timeIntervalSince1970: now) })
  }

  func testHiddenOnOneDeviceIsHiddenOnTheOther() {
    let cloud = Cloud()
    let tv = device(cloud), phone = device(cloud)
    tv.hide(7, mark(at: 100))
    XCTAssertTrue(phone.merge())
    XCTAssertEqual(phone.marks(), [7: mark(at: 100)])
    XCTAssertFalse(phone.merge(), "nothing new the second time")
  }

  func testBothDevicesKeepTheirOwn() {
    let cloud = Cloud()
    let tv = device(cloud), phone = device(cloud)
    tv.hide(1, mark(at: 100))
    phone.hide(2, mark(at: 101))
    tv.merge(); phone.merge()
    XCTAssertEqual(Set(tv.marks().keys), [1, 2])
    XCTAssertEqual(Set(phone.marks().keys), [1, 2])
  }

  func testWatchingAgainBringsItBackEverywhere() {
    let cloud = Cloud()
    let tv = device(cloud), phone = device(cloud)
    tv.hide(7, mark(at: 100)); phone.merge()
    phone.unhide([7])
    XCTAssertTrue(tv.merge())
    XCTAssertTrue(tv.marks().isEmpty)
    XCTAssertFalse(phone.merge())
    XCTAssertTrue(phone.marks().isEmpty)
  }

  func testHiddenAgainAfterItCameBack() {
    let cloud = Cloud()
    let tv = device(cloud), phone = device(cloud)
    tv.hide(7, mark(at: 100)); phone.merge(); phone.unhide([7]); tv.merge()
    tv.hide(7, mark(at: 2000)); phone.merge()
    XCTAssertEqual(phone.marks()[7], mark(at: 2000))
  }

  func testMarksFromBeforeTheCloudAreUploadedAndAnEmptyCloudRemovesNothing() {
    let cloud = Cloud()
    let local = InMemoryContinueHiddenStore()
    local.hide(5, mark(at: 50))
    let old = SyncedContinueHiddenStore(local: local, cloud: cloud)
    XCTAssertFalse(old.merge())
    XCTAssertEqual(Set(old.marks().keys), [5])
    let new = device(cloud)
    new.merge()
    XCTAssertEqual(Set(new.marks().keys), [5])
  }

  func testResetRestoresEverywhere() {
    let cloud = Cloud()
    let tv = device(cloud), phone = device(cloud)
    tv.hide(1, mark(at: 100)); tv.hide(2, mark(at: 100)); phone.merge()
    phone.reset(); tv.merge()
    XCTAssertTrue(tv.marks().isEmpty)
  }

  func testRecordsAreLimitedAndForeignKeysAreLeftAlone() {
    let cloud = Cloud()
    cloud.values["other"] = Data()
    let tv = device(cloud)
    for id in 0..<(SyncedContinueHiddenStore.maxRecords + 5) { tv.hide(id, mark(at: Double(id))) }
    XCTAssertEqual(cloud.values.count, SyncedContinueHiddenStore.maxRecords + 1)
    XCTAssertNotNil(cloud.values["other"])
    XCTAssertNil(cloud.values["continueHidden.v1.0"])
  }
}
