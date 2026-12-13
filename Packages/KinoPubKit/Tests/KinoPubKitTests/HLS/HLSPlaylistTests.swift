//
//  HLSPlaylistTests.swift
//

import XCTest
@testable import KinoPubKit

final class HLSPlaylistTests: XCTestCase {

  func testMasterVariantsAndRenditions() throws {
    let master = try HLSPlaylist.parseMaster(HLSFixtures.master, baseURL: HLSFixtures.masterURL)

    XCTAssertEqual(master.version, 4)
    XCTAssertEqual(master.variants.count, 3)
    let best = master.variants[0]
    XCTAssertEqual(best.bandwidth, 6_000_000)
    XCTAssertEqual(best.averageBandwidth, 4_000_000)
    XCTAssertEqual(best.resolution?.width, 1920)
    XCTAssertEqual(best.resolution?.height, 1072)
    XCTAssertEqual(best.audioGroup, "audio1080")
    XCTAssertEqual(best.subtitlesGroup, "sub")
    XCTAssertEqual(best.attributes["CODECS"], "avc1.640028,mp4a.40.2", "quoted values keep their commas")

    XCTAssertEqual(master.audioRenditions.count, 5)
    let rus = master.audioRenditions[0]
    XCTAssertEqual(rus.name, "01. Многоголосый, закадровый (RUS)")
    XCTAssertEqual(rus.language, "rus")
    XCTAssertTrue(rus.isDefault)
    XCTAssertFalse(master.audioRenditions[1].isDefault)
    XCTAssertEqual(master.subtitleRenditions.map(\.name), ["English", "Русские"])
  }

  func testRelativeURLsAreResolvedAgainstThePlaylist() throws {
    let master = try HLSPlaylist.parseMaster(HLSFixtures.master, baseURL: HLSFixtures.masterURL)
    XCTAssertEqual(master.variants[2].url.absoluteString, "https://api.example.com/manifest/hls4/abc/v/480/index.m3u8")
    XCTAssertEqual(master.subtitleRenditions[0].url?.absoluteString, "https://api.example.com/manifest/hls4/abc/subs/eng.m3u8")
  }

  func testMediaPlaylistSegments() throws {
    let base = URL(string: "https://cdn.example.net/v/720/index.m3u8")!
    let media = try HLSPlaylist.parseMedia(HLSFixtures.media(count: 3), baseURL: base)
    XCTAssertEqual(media.segments.count, 3)
    XCTAssertEqual(media.targetDuration, 11)
    XCTAssertTrue(media.hasEndList)
    XCTAssertEqual(media.segments[1].duration, 10.01, accuracy: 0.0001)
    XCTAssertEqual(media.segments[1].url.absoluteString, "https://cdn.example.net/v/720/seg-1.ts?token=y")
    XCTAssertEqual(media.totalDuration, 30.03, accuracy: 0.001)
  }

  func testMapByteRangeAndDiscontinuity() throws {
    let text = """
    #EXTM3U
    #EXT-X-VERSION:7
    #EXT-X-TARGETDURATION:6
    #EXT-X-MAP:URI="init.mp4",BYTERANGE="720@0"
    #EXT-X-KEY:METHOD=NONE
    #EXTINF:6.0,
    #EXT-X-BYTERANGE:1000@720
    media.mp4
    #EXT-X-DISCONTINUITY
    #EXTINF:5.5,title
    #EXT-X-BYTERANGE:2000
    media.mp4
    #EXT-X-ENDLIST
    """
    let media = try HLSPlaylist.parseMedia(text, baseURL: URL(string: "https://cdn.example.net/x/index.m3u8")!)
    XCTAssertEqual(media.segments.count, 2)
    XCTAssertEqual(media.segments[0].map?.url.absoluteString, "https://cdn.example.net/x/init.mp4")
    XCTAssertEqual(media.segments[0].map?.byteRange, .init(length: 720, offset: 0))
    XCTAssertEqual(media.segments[0].byteRange, .init(length: 1000, offset: 720))
    XCTAssertEqual(media.segments[1].byteRange, .init(length: 2000, offset: 1720), "a range without offset continues the previous one")
    XCTAssertTrue(media.segments[1].discontinuity)
    XCTAssertEqual(media.segments[1].title, "title")
  }

  func testEncryptedStreamsAreRejected() {
    let text = "#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI=\"key.bin\"\n#EXTINF:10,\na.ts\n#EXT-X-ENDLIST"
    XCTAssertThrowsError(try HLSPlaylist.parseMedia(text, baseURL: HLSFixtures.masterURL)) { error in
      XCTAssertEqual(error as? HLSPlaylistError, .encrypted(method: "AES-128"))
    }
  }

  func testGarbageIsRejected() {
    XCTAssertThrowsError(try HLSPlaylist.parseMedia("<html>504 Gateway Time-out</html>", baseURL: HLSFixtures.masterURL))
    XCTAssertThrowsError(try HLSPlaylist.parseMaster("#EXTM3U\n#EXTINF:10,\na.ts", baseURL: HLSFixtures.masterURL))
    XCTAssertThrowsError(try HLSPlaylist.parseMedia("#EXTM3U\n#EXT-X-ENDLIST", baseURL: HLSFixtures.masterURL))
  }

  func testToleratesCRLFAndBlankLines() throws {
    let text = "\u{FEFF}#EXTM3U\r\n\r\n#EXTINF:4,\r\n a.ts \r\n#EXT-X-ENDLIST\r\n"
    let media = try HLSPlaylist.parseMedia(text, baseURL: URL(string: "https://h/p/i.m3u8")!)
    XCTAssertEqual(media.segments.map(\.url.absoluteString), ["https://h/p/a.ts"])
  }

  func testAttributesRoundTrip() {
    let attributes = HLSAttributes("BANDWIDTH=1,CODECS=\"a,b\",AUDIO=\"g\"")
    XCTAssertEqual(attributes.serialized(excluding: ["AUDIO"]), "BANDWIDTH=1,CODECS=\"a,b\"")
  }
}
