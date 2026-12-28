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
    XCTAssertEqual(AudioTrackLabel.text(track(1)), "Дохалов · Многоголосый (rus, 5.1)")
  }

  func testMissingPartsAreDropped() {
    XCTAssertEqual(AudioTrackLabel.text(track(1, author: nil, channels: 2)), "Многоголосый (rus, 2.0)")
    XCTAssertEqual(AudioTrackLabel.text(track(1, type: nil, author: "", lang: "", channels: 8)), "(7.1)")
    XCTAssertEqual(AudioTrackLabel.text(track(1, channels: 4)), "Дохалов · Многоголосый (rus, 4ch)")
  }

  func testVoiceNamesTheStudioFirst() {
    XCTAssertEqual(AudioTrackLabel.voice(track(1)), "Дохалов · Многоголосый")
    XCTAssertEqual(AudioTrackLabel.voice(track(1, type: "Оригинал", author: nil)), "Оригинал")
    XCTAssertNil(AudioTrackLabel.voice(track(1, type: nil, author: "")))
  }

  func testVoicesListsEveryTrackOnce() {
    let tracks = [track(1, author: "LostFilm"), track(2, author: "LostFilm", channels: 2), track(3, author: "Кубик в Кубе"),
                  track(4, type: "Дубляж", author: nil), track(5, type: "Оригинал", author: nil, lang: "eng"),
                  track(6, type: nil, author: nil, lang: "ukr"), track(7, type: nil, author: nil, lang: "")]
    XCTAssertEqual(AudioTrackLabel.voices(tracks) { $0.uppercased() },
                   ["LostFilm · Многоголосый", "Кубик в Кубе · Многоголосый", "Дубляж", "Оригинал · ENG", "UKR"])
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

  func testBothAudioModelsConvert() throws {
    let episode = try JSONDecoder().decode(EpisodeAudio.self, from: Data(#"{"id":1,"index":2,"codec":"aac","channels":2,"lang":"rus","type":{"id":2,"title":"Дубляж","short_title":"DUB"},"author":{"id":1,"title":"Видеосервис"}}"#.utf8))
    XCTAssertEqual(AudioTrackLabel.text(AudioTrackDescriptor(episode)), "Видеосервис · Дубляж (rus, 2.0)")
  }
}
