import XCTest
@testable import KinoPubBackend

final class TVChannelsTests: XCTestCase {

  private let json = """
  {"status":200,"channels":[
    {"id":80,"name":"cbssports","title":"CBS Sports","stream":"https://h/cbs/index.m3u8?token=1","logos":{"s":"https://h/s.png","m":"https://h/m.png"},"current":"","embed":"","playlist":"","status":"enable"},
    {"id":81,"name":"espn","title":"ЭСПН","stream":"https://h/espn/index.m3u8","logos":[],"status":"enable"},
    {"id":82,"name":"off","title":"Off","stream":"https://h/off.m3u8","status":"disable"},
    {"id":83,"name":"nostream","title":"No stream","status":"enable"},
    {"name":"broken"}
  ]}
  """

  private func channels() throws -> [TVChannel] {
    try JSONDecoder().decode(TVChannelsResponse.self, from: Data(json.utf8)).channels
  }

  func testDecodingSkipsBadRowsAndToleratesLogoShapes() throws {
    let list = try channels()
    XCTAssertEqual(list.map(\.id), [80, 81, 82, 83])
    XCTAssertEqual(list[1].logos, [:])
  }

  func testOnlyEnabledChannelsWithStreamArePlayable() throws {
    XCTAssertEqual(TVChannelList.playable(try channels()).map(\.id), [80, 81])
  }

  func testFilterIsCaseInsensitiveAndWorksWithCyrillic() throws {
    let list = TVChannelList.playable(try channels())
    XCTAssertEqual(TVChannelList.filter(list, query: "cbs").map(\.id), [80])
    XCTAssertEqual(TVChannelList.filter(list, query: "эсп").map(\.id), [81])
    XCTAssertEqual(TVChannelList.filter(list, query: "  ").count, 2)
    XCTAssertTrue(TVChannelList.filter(list, query: "zzz").isEmpty)
  }

  func testLogoPrefersMediumSize() throws {
    XCTAssertEqual(try channels()[0].logoURL?.absoluteString, "https://h/m.png")
  }

  func testRequestPath() {
    XCTAssertEqual(TVChannelsRequest().path, "/v1/tv")
  }
}

final class AudioTrackLabelTests: XCTestCase {

  private func track(_ index: Int, type: String? = "Многоголосый", author: String? = "Дохалов", lang: String = "rus", channels: Int = 6) -> AudioTrackDescriptor {
    AudioTrackDescriptor(index: index, typeTitle: type, authorTitle: author, lang: lang, channels: channels)
  }

  func testFullLabel() {
    XCTAssertEqual(AudioTrackLabel.text(track(1)), "Многоголосый · Дохалов (rus, 5.1)")
  }

  func testMissingPartsAreDropped() {
    XCTAssertEqual(AudioTrackLabel.text(track(1, author: nil, channels: 2)), "Многоголосый (rus, 2.0)")
    XCTAssertEqual(AudioTrackLabel.text(track(1, type: nil, author: "", lang: "", channels: 8)), "(7.1)")
    XCTAssertEqual(AudioTrackLabel.text(track(1, channels: 4)), "Многоголосый · Дохалов (rus, 4ch)")
  }

  func testVoiceNamesTheStudioFirst() {
    XCTAssertEqual(AudioTrackLabel.voice(track(1)), "Дохалов · Многоголосый")
    XCTAssertEqual(AudioTrackLabel.voice(track(1, type: "Оригинал", author: nil)), "Оригинал")
    XCTAssertNil(AudioTrackLabel.voice(track(1, type: nil, author: "")))
  }

  func testBareNameDropsNumberAndLanguage() {
    XCTAssertEqual(AudioTrackLabel.bareName("01. Многоголосый, закадровый (RUS)"), "Многоголосый, закадровый")
    XCTAssertEqual(AudioTrackLabel.bareName("Дубляж"), "Дубляж")
    XCTAssertEqual(AudioTrackLabel.bareName("09. Многоголосый. TVShows (RUS) AC3"), "Многоголосый. TVShows AC3")
    XCTAssertEqual(AudioTrackLabel.bareName("02. "), "02. ")
  }

  func testFormatFollowsTheLanguage() {
    XCTAssertEqual(AudioTrackLabel.format("09. Многоголосый. TVShows (RUS) AC3"), "AC3")
    XCTAssertNil(AudioTrackLabel.format("01. Дубляж (RUS)"))
  }

  func testMatchByLeadingNumber() {
    let tracks = [track(1), track(3, author: "BD CEE")]
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "03. Многоголосый (RUS)", position: 0, of: 2, in: tracks)?.index, 3)
  }

  func testMatchFallsBackToPositionOnlyWhenCountsAgree() {
    let tracks = [track(1), track(2)]
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "Russian", position: 1, of: 2, in: tracks)?.index, 2)
    XCTAssertNil(AudioTrackLabel.match(renditionName: "Russian", position: 1, of: 3, in: tracks))
  }

  func testPositionFollowsTheIndexNotTheAPIOrder() {
    // The API listed them 3, 1, 2; the master has them by index.
    let tracks = [track(3, author: "C"), track(1, author: "A"), track(2, author: "B")]
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "Русский", position: 0, of: 3, in: tracks)?.authorTitle, "A")
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "Русский", position: 2, of: 3, in: tracks)?.authorTitle, "C")
    XCTAssertEqual(AudioTrackLabel.matchLevel(renditionName: "Русский", position: 2, of: 3, in: tracks), "position")
    XCTAssertEqual(AudioTrackLabel.matchLevel(renditionName: "02. Дубляж (RUS)", position: 0, of: 3, in: tracks), "number")
  }

  func testNumberedNameWinsOverPosition() {
    let tracks = [track(1, author: "A"), track(2, author: "B")]
    XCTAssertEqual(AudioTrackLabel.match(renditionName: " 02. Дубляж (RUS)", position: 0, of: 2, in: tracks)?.authorTitle, "B")
  }

  /// A download keeps two of five tracks: counts differ, so only a number or the stored name tells them apart.
  func testOfflineSubsetMatchesByStoredNameOrNumber() {
    let all = (1...5).map { track($0, author: "S\($0)") }
    XCTAssertNil(AudioTrackLabel.match(renditionName: "Русский", position: 1, of: 2, in: all))
    let stored = [all[3].named("Русский"), all[1].named("Русский 2")]
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "Русский", position: 1, of: 2, in: stored)?.authorTitle, "S4")
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "Русский 2", position: 0, of: 2, in: stored)?.authorTitle, "S2")
    XCTAssertEqual(AudioTrackLabel.matchLevel(renditionName: "Русский 2", position: 0, of: 2, in: stored), "name")
    XCTAssertEqual(AudioTrackLabel.match(renditionName: "04. Дубляж (RUS)", position: 0, of: 2, in: all)?.authorTitle, "S4")
  }

  func testDownloadStoresItsTracksUnderTheirNames() {
    let api = [track(2, author: "B"), track(1, author: "A"), track(3, author: "C")]
    let master = ["Русский", "Русский", "English"].enumerated().map { $0.element + ($0.offset == 1 ? " 2" : "") }
    let stored = AudioTrackLabel.stored(names: ["English", "Русский"], master: master, tracks: api)
    XCTAssertEqual(stored.map(\.authorTitle), ["C", "A"])
    XCTAssertEqual(stored.map(\.renditionName), ["English", "Русский"])
    XCTAssertTrue(AudioTrackLabel.stored(names: ["Missing"], master: master, tracks: api).isEmpty)
  }

  func testDescriptorKeepsIdsAndRoundTrips() throws {
    let episode = try JSONDecoder().decode(EpisodeAudio.self, from: Data(#"{"id":1,"index":2,"codec":"aac","channels":2,"lang":"rus","type":{"id":4,"title":"Многоголосый","short_title":"MVO"},"author":{"id":17,"title":"LostFilm"}}"#.utf8))
    let descriptor = AudioTrackDescriptor(episode).named("02. Многоголосый (RUS)")
    XCTAssertEqual(descriptor.authorId, 17)
    XCTAssertEqual(descriptor.typeId, 4)
    XCTAssertEqual(descriptor.typeShortTitle, "MVO")
    let decoded = try JSONDecoder().decode(AudioTrackDescriptor.self, from: JSONEncoder().encode(descriptor))
    XCTAssertEqual(decoded, descriptor)
    // Stored by an older build (no ids, no name).
    let old = try JSONDecoder().decode(AudioTrackDescriptor.self, from: Data(#"{"index":1,"lang":"rus","channels":2}"#.utf8))
    XCTAssertNil(old.authorId)
    XCTAssertNil(old.renditionName)
  }

  func testBothAudioModelsConvert() throws {
    let episode = try JSONDecoder().decode(EpisodeAudio.self, from: Data(#"{"id":1,"index":2,"codec":"aac","channels":2,"lang":"rus","type":{"id":2,"title":"Дубляж","short_title":"DUB"},"author":{"id":1,"title":"Видеосервис"}}"#.utf8))
    XCTAssertEqual(AudioTrackLabel.text(AudioTrackDescriptor(episode)), "Дубляж · Видеосервис (rus, 2.0)")
  }
}
