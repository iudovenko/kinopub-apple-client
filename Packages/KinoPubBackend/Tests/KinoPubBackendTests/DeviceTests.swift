import XCTest
@testable import KinoPubBackend

/// Answers every call from a script of (path suffix → status, body); records what was asked.
private final class DeviceSession: URLSessionProtocol, @unchecked Sendable {
  private let lock = NSLock()
  private var answers: [(String, Int, String)]
  private(set) var requests: [URLRequest] = []
  init(_ answers: [(String, Int, String)]) { self.answers = answers }
  func data(for request: URLRequest) async throws -> (Data, URLResponse) {
    let (status, body): (Int, String) = lock.withLock {
      requests.append(request)
      let path = request.url?.path ?? ""
      let found = answers.first { path.hasSuffix($0.0) }
      return (found?.1 ?? 404, found?.2 ?? #"{"status":404}"#)
    }
    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }
}

final class DeviceTests: XCTestCase {

  private let settingsJSON = #"""
  {"settings":{
    "supportSsl":{"label":"SSL","value":1,"type":"checkbox"},
    "supportHevc":{"label":"HEVC","value":true,"type":"checkbox"},
    "supportHdr":{"label":"HDR","value":"0","type":"checkbox"},
    "support4k":{"label":"4K","value":"1","type":"checkbox"},
    "mixedPlaylist":{"label":"Mixed","value":false,"type":"checkbox"},
    "streamingType":{"label":"Тип","type":"list","value":[{"id":1,"label":"http","selected":0},{"id":4,"label":"hls4","selected":1}]},
    "serverLocation":{"label":"Сервер","type":"list","value":[{"id":2,"label":"Россия","selected":true},{"id":3,"label":"Европа","selected":false}]},
    "unknown":{"label":"?","value":{"odd":1}}
  }}
  """#

  // MARK: Decoding

  func testSettingsDecodeEveryShapeOfValue() throws {
    let settings = try JSONDecoder().decode(DeviceSettingsResponse.self, from: Data(settingsJSON.utf8)).settings
    XCTAssertEqual(settings.flag(DeviceSettings.supportSsl), true)
    XCTAssertEqual(settings.flag(DeviceSettings.supportHevc), true)
    XCTAssertEqual(settings.flag(DeviceSettings.supportHdr), false)
    XCTAssertEqual(settings.flag(DeviceSettings.support4k), true)
    XCTAssertEqual(settings.flag(DeviceSettings.mixedPlaylist), false)
    XCTAssertEqual(settings.selected(DeviceSettings.streamingType)?.id, 4)
    XCTAssertEqual(settings.selected(DeviceSettings.serverLocation)?.label, "Россия")
    XCTAssertNil(settings.entries["unknown"], "An odd value is left out, not the whole answer")
    XCTAssertEqual(settings.flags, DeviceFlags(hevc: true, hdr: false, uhd: true))
  }

  func testDeviceInfoAndListDecode() throws {
    let info = try JSONDecoder().decode(DeviceInfoResponse.self, from: Data(#"""
      {"device":{"id":"77","title":"KinoPub · Apple TV","hardware":"AppleTV14,1","software":"tvOS 26.2","last_seen":1700000000,
       "settings":{"supportHevc":{"value":1},"supportHdr":{"value":0},"support4k":{"value":1}}}}
      """#.utf8)).device
    XCTAssertEqual(info.id, 77)
    XCTAssertEqual(info.hardware, "AppleTV14,1")
    XCTAssertEqual(info.settings?.flags, DeviceFlags(hevc: true, hdr: false, uhd: true))
    let list = try JSONDecoder().decode(DeviceListResponse.self, from: Data(#"{"devices":[{"id":1,"title":"a","hardware":"x"},{"title":"no id"}]}"#.utf8))
    XCTAssertEqual(list.devices.map(\.id), [1])
  }

  func testFallbackPicksOurHardwareTheTitleFirstThenTheLatest() {
    let devices = [
      Device(id: 1, title: "KinoPub · Apple TV", hardware: "AppleTV14,1", software: "", lastSeen: 100),
      Device(id: 2, title: "Гостиная", hardware: "AppleTV14,1", software: "", lastSeen: 300),
      Device(id: 3, title: "KinoPub · Apple TV", hardware: "AppleTV14,1", software: "", lastSeen: 200),
      Device(id: 4, title: "KinoPub · iPhone", hardware: "iPhone18,1", software: "", lastSeen: 999)
    ]
    XCTAssertEqual(Device.pick(from: devices, title: "KinoPub · Apple TV", hardware: "AppleTV14,1")?.id, 3)
    XCTAssertEqual(Device.pick(from: devices, title: "Renamed", hardware: "AppleTV14,1")?.id, 2)
    XCTAssertNil(Device.pick(from: devices, title: "KinoPub · Mac", hardware: "Mac16,1"))
  }

  // MARK: Requests

  private let form = DeviceSettingsForm(supportSsl: true, supportHevc: true, supportHdr: false, support4k: true,
                                        mixedPlaylist: false, streamingType: 4, serverLocation: 2)

  func testSaveSettingsIsAFormPostOfEveryField() throws {
    let request = try XCTUnwrap(RequestBuilder(baseURL: URL(string: "https://api.example.com")!)
      .build(with: SaveDeviceSettingsRequest(id: 77, form: form)))
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.url?.absoluteString, "https://api.example.com/v1/device/77/settings")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertEqual(request.httpBody.map { String(decoding: $0, as: UTF8.self) },
                   "mixedPlaylist=0&serverLocation=2&streamingType=4&support4k=1&supportHdr=0&supportHevc=1&supportSsl=1")
  }

  func testNotifyIsAFormPost() throws {
    let request = try XCTUnwrap(RequestBuilder(baseURL: URL(string: "https://api.example.com")!)
      .build(with: DeviceNotifyRequest(title: "KinoPub · Apple TV", hardware: "AppleTV14,1", software: "tvOS 26.2 · KinoPub 1.3 (5)")))
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.url?.path, "/v1/device/notify")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    let body = request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
    XCTAssertTrue(body.hasPrefix("hardware=AppleTV14,1&software=tvOS%2026.2"), body)
    XCTAssertTrue(body.contains("&title=KinoPub%20%C2%B7%20Apple%20TV"), body)
  }

  func testEveryDeviceEndpointIsAdvisory() {
    let endpoints: [Endpoint] = [DeviceInfoRequest(), DeviceListRequest(), DeviceSettingsRequest(id: 1),
                                 SaveDeviceSettingsRequest(id: 1, form: form),
                                 DeviceNotifyRequest(title: "", hardware: "", software: ""),
                                 StreamingTypesRequest(), ServerLocationsRequest()]
    XCTAssertTrue(endpoints.allSatisfy(\.isAdvisory))
    XCTAssertFalse(MarkTimeRequest(id: 1, time: 1, video: nil, season: nil).isAdvisory)
  }

  // MARK: Advisory calls

  /// A sick device endpoint is asked once and leaves the server's health alone: background work is not held back.
  func testAdvisoryFailuresAreNotRetriedNorRecorded() async {
    let session = DeviceSession([("/device/info", 502, "<html>bad gateway</html>"), ("/device", 500, #"{"status":500}"#),
                                 ("/settings", 504, "")])
    let health = ServerHealth()
    let streak = UnauthorizedStreak(threshold: 1)
    let client = APIClient(baseUrl: "https://example.com", session: session, health: health, unauthorizedStreak: streak,
                           sleeper: { _ in })
    let service = DeviceServiceImpl(apiClient: client)
    do { _ = try await service.currentDevice(title: "t", hardware: "h"); XCTFail("expected an error") } catch {}
    do { _ = try await service.settings(deviceId: 1); XCTFail("expected an error") } catch {}
    XCTAssertEqual(session.requests.count, 3, "info, the list once, settings once: \(session.requests.map { $0.url!.path })")
    let status = await health.status()
    XCTAssertEqual(status, .ok)
    let allowed = await health.allowsBackground()
    XCTAssertTrue(allowed)
  }

  func testAdvisoryRejectionsDoNotCountTowardsSignOut() async {
    let session = DeviceSession([("/device/info", 401, #"{"status":401,"error":"unauthorized"}"#)])
    let streak = UnauthorizedStreak(threshold: 1)
    let client = APIClient(baseUrl: "https://example.com", session: session, unauthorizedStreak: streak, sleeper: { _ in })
    do { _ = try await client.performRequest(with: DeviceInfoRequest(), decodingType: DeviceInfoResponse.self) } catch {}
    XCTAssertEqual(session.requests.count, 1, "No second try of a 401")
    let fired = await streak.hasFired
    XCTAssertFalse(fired)
  }

  func testInfoFallsBackToTheList() async throws {
    let session = DeviceSession([("/device/info", 500, #"{"status":500}"#),
                                 ("/v1/device", 200, #"{"devices":[{"id":5,"title":"KinoPub · iPad","hardware":"iPad16,3","last_seen":9}]}"#)])
    let service = DeviceServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session, sleeper: { _ in }))
    let device = try await service.currentDevice(title: "KinoPub · iPad", hardware: "iPad16,3")
    XCTAssertEqual(device.id, 5)
  }

  func testReadOnlyBlocksBothWrites() async throws {
    let session = DeviceSession([])
    let service = DeviceServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session), isWriteBlocked: { true })
    try await service.saveSettings(deviceId: 1, form: form)
    try await service.notify(title: "a", hardware: "b", software: "c")
    XCTAssertTrue(session.requests.isEmpty, "Blocked writes reached the network: \(session.requests)")
  }

  func testUnblockedWritesPostOnce() async throws {
    let session = DeviceSession([("/settings", 200, #"{"status":200}"#), ("/notify", 200, #"{"status":200}"#)])
    let service = DeviceServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session))
    try await service.saveSettings(deviceId: 1, form: form)
    try await service.notify(title: "a", hardware: "b", software: "c")
    XCTAssertEqual(session.requests.map(\.httpMethod), ["POST", "POST"])
  }

  // MARK: Capabilities

  func testCapabilitiesOfEachDevice() {
    let tv4K = DeviceCapabilities(DeviceFacts(platform: .tv, decodesHEVC: true, showsHDR: true, machine: "AppleTV14,1"))
    XCTAssertEqual(tv4K, DeviceCapabilities(hevc: true, hdr: true, uhd: true))
    let tv4KOnSDR = DeviceCapabilities(DeviceFacts(platform: .tv, decodesHEVC: true, showsHDR: false, machine: "AppleTV11,1"))
    XCTAssertEqual(tv4KOnSDR, DeviceCapabilities(hevc: true, hdr: false, uhd: true))
    let tvHD = DeviceCapabilities(DeviceFacts(platform: .tv, decodesHEVC: false, showsHDR: false, machine: "AppleTV5,3"))
    XCTAssertEqual(tvHD, DeviceCapabilities(hevc: false, hdr: false, uhd: false))
    let phone = DeviceCapabilities(DeviceFacts(platform: .phone, decodesHEVC: true, showsHDR: true, machine: "iPhone18,1"))
    XCTAssertEqual(phone, DeviceCapabilities(hevc: true, hdr: true, uhd: false), "4K never on a phone")
    let pad = DeviceCapabilities(DeviceFacts(platform: .pad, decodesHEVC: true, showsHDR: true, machine: "iPad16,3", screenPixels: 4000))
    XCTAssertFalse(pad.uhd, "4K never on an iPad")
    let mac5K = DeviceCapabilities(DeviceFacts(platform: .mac, decodesHEVC: true, showsHDR: false, machine: "Mac16,1", screenPixels: 5120))
    XCTAssertEqual(mac5K, DeviceCapabilities(hevc: true, hdr: false, uhd: true))
    let macFHD = DeviceCapabilities(DeviceFacts(platform: .mac, decodesHEVC: true, showsHDR: true, machine: "Mac16,1", screenPixels: 2880))
    XCTAssertFalse(macFHD.uhd)
    let noHEVC = DeviceCapabilities(DeviceFacts(platform: .mac, decodesHEVC: false, showsHDR: true, machine: "MacBookPro11,1", screenPixels: 5120))
    XCTAssertEqual(noHEVC, DeviceCapabilities(hevc: false, hdr: false, uhd: false), "HDR and 4K only with HEVC")
  }

  // MARK: Plan

  private func server(hevc: Bool, hdr: Bool, uhd: Bool, streaming: Int? = 4, location: Int? = 2) -> DeviceSettings {
    var lists: [String: [DeviceSettingOption]] = [:]
    lists[DeviceSettings.streamingType] = [DeviceSettingOption(id: 1, label: "http", isSelected: false)]
      + (streaming.map { [DeviceSettingOption(id: $0, label: "hls4", isSelected: true)] } ?? [])
    lists[DeviceSettings.serverLocation] = location.map { [DeviceSettingOption(id: $0, label: "Россия", isSelected: true)] } ?? []
    return DeviceSettings(flags: [DeviceSettings.supportHevc: hevc, DeviceSettings.supportHdr: hdr, DeviceSettings.support4k: uhd,
                                  DeviceSettings.supportSsl: true, DeviceSettings.mixedPlaylist: false], lists: lists)
  }

  private let tv = DeviceCapabilities(hevc: true, hdr: true, uhd: true)

  func testFirstRunSwitchesOnWhatTheDeviceCanKeepingTheRest() {
    let form = DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: false, hdr: false, uhd: false), last: nil)
    XCTAssertEqual(form, DeviceSettingsForm(supportSsl: true, supportHevc: true, supportHdr: true, support4k: true,
                                            mixedPlaylist: false, streamingType: 4, serverLocation: 2))
  }

  func testNeverSwitchesOff() {
    let phone = DeviceCapabilities(hevc: true, hdr: false, uhd: false)
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: phone, server: server(hevc: true, hdr: true, uhd: true), last: nil),
                 "4K and HDR the person switched on stay on")
    let form = DeviceSettingsPlan.form(capabilities: phone, server: server(hevc: false, hdr: true, uhd: true), last: nil)
    XCTAssertEqual(form?.flags, DeviceFlags(hevc: true, hdr: true, uhd: true))
  }

  func testNothingToDoGivesNil() {
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: true, hdr: true, uhd: true), last: nil))
    let none = DeviceCapabilities(hevc: false, hdr: false, uhd: false)
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: none, server: server(hevc: false, hdr: false, uhd: false), last: nil))
  }

  func testHDROnlyWithHEVC() {
    let odd = DeviceCapabilities(hevc: false, hdr: true, uhd: false)
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: odd, server: server(hevc: false, hdr: false, uhd: false), last: nil))
  }

  func testSameCapabilitiesAsTheLastWriteWriteNothing() {
    // 4K was sent, the server kept it off (no plan for it): not asked again while nothing changed on the device.
    let last = DeviceSettingsRecord(flags: DeviceFlags(hevc: true, hdr: true, uhd: false), capabilities: tv)
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: true, hdr: true, uhd: false), last: last))
  }

  func testSwitchedOffOnTheSiteStaysOff() {
    // We wrote HEVC + HDR on; the person turned HDR off on the site. A new TV (capabilities changed) adds 4K only.
    let last = DeviceSettingsRecord(flags: DeviceFlags(hevc: true, hdr: true, uhd: false),
                                    capabilities: DeviceCapabilities(hevc: true, hdr: true, uhd: false))
    let form = DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: true, hdr: false, uhd: false), last: last)
    XCTAssertEqual(form?.flags, DeviceFlags(hevc: true, hdr: false, uhd: true))
  }

  func testMissingServerOrStreamKindGivesNil() {
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: false, hdr: false, uhd: false, location: nil), last: nil),
                 "No server picked: never made up")
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: tv, server: server(hevc: false, hdr: false, uhd: false, streaming: nil), last: nil))
    XCTAssertNil(DeviceSettingsPlan.form(capabilities: tv, server: DeviceSettings(flags: [DeviceSettings.supportHevc: false]), last: nil))
  }

  func testIgnoredSwitchesAreNamed() {
    let sent = DeviceSettingsForm(supportSsl: true, supportHevc: true, supportHdr: true, support4k: true, mixedPlaylist: false,
                                  streamingType: 4, serverLocation: 2)
    XCTAssertEqual(DeviceSettingsPlan.ignored(sent: sent, confirmed: DeviceFlags(hevc: true, hdr: true, uhd: false)), ["support4k"])
  }
}
