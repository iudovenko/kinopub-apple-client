//
//  HLSPlannerTests.swift
//
//  Variant / rendition choice and the local playlists written for offline playback.
//

import XCTest
@testable import KinoPubKit

final class HLSPlannerTests: XCTestCase {

  private var master: HLSMasterPlaylist!

  override func setUpWithError() throws {
    master = try HLSPlaylist.parseMaster(HLSFixtures.master, baseURL: HLSFixtures.masterURL)
  }

  private func media(_ count: Int, base: String = "https://cdn.example.net/v/720/", ext: String = "ts") throws -> HLSMediaPlaylist {
    try HLSPlaylist.parseMedia(HLSFixtures.media(count: count, base: base, ext: ext), baseURL: URL(string: base)!)
  }

  // MARK: Stream info

  func testStreamInfoForTheUI() {
    let info = HLSStreamInfo(master: master)
    XCTAssertEqual(info.qualities.map(\.height), [1072, 714, 402])
    XCTAssertEqual(info.qualities.map(\.label), ["1080p", "720p", "480p"])
    XCTAssertEqual(info.qualities[0].bandwidth, 4_000_000, "average bandwidth is preferred for estimates")
    XCTAssertEqual(info.audioTracks.map(\.name), ["01. Многоголосый, закадровый (RUS)", "02. Оригинал (ENG)"])
    XCTAssertTrue(info.audioTracks[0].isDefault)
    XCTAssertEqual(info.subtitleTracks.map(\.name), ["English", "Русские"])
    XCTAssertEqual(info.quality(closestTo: 720)?.height, 714)
    XCTAssertEqual(info.qualities[1].estimatedBytes(duration: 100), 37_500_000)
  }

  // MARK: Choice

  func testClosestVariantAndDefaultAudio() {
    let tracks = HLSPlanner.choose(HLSDownloadSelection(quality: 720), in: master)
    XCTAssertEqual(tracks.variant.resolution?.height, 714)
    XCTAssertEqual(tracks.audio.map(\.groupID), ["audio720"])
    XCTAssertEqual(tracks.audio.map(\.name), ["01. Многоголосый, закадровый (RUS)"])
    XCTAssertTrue(tracks.subtitles.isEmpty)

    XCTAssertEqual(HLSPlanner.choose(HLSDownloadSelection(quality: 2160), in: master).variant.resolution?.height, 1072)
    XCTAssertEqual(HLSPlanner.choose(HLSDownloadSelection(quality: 360), in: master).variant.resolution?.height, 402)
  }

  func testNamedAudioAndSubtitlesComeFromTheVariantGroup() {
    let selection = HLSDownloadSelection(quality: 1080, audioNames: ["02. Оригинал (ENG)", "01. Многоголосый, закадровый (RUS)"],
                                         subtitleNames: ["Русские"])
    let tracks = HLSPlanner.choose(selection, in: master)
    XCTAssertEqual(tracks.audio.map(\.url?.lastPathComponent), ["rus.m3u8", "eng.m3u8"], "master order is kept")
    XCTAssertTrue(tracks.audio.allSatisfy { $0.groupID == "audio1080" })
    XCTAssertEqual(tracks.subtitles.map(\.name), ["Русские"])
  }

  func testUnknownAudioNameFallsBackToDefault() {
    let tracks = HLSPlanner.choose(HLSDownloadSelection(quality: 480, audioNames: ["02. Оригинал (ENG)"]), in: master)
    // The 480p group has no English track.
    XCTAssertEqual(tracks.audio.map(\.name), ["01. Многоголосый, закадровый (RUS)"])
  }

  // MARK: Local playlists

  func testLocalMasterListsOnlyChosenTracksWithRelativePaths() throws {
    let selection = HLSDownloadSelection(quality: 720, audioNames: ["01. Многоголосый, закадровый (RUS)", "02. Оригинал (ENG)"],
                                         subtitleNames: ["English"])
    let tracks = HLSPlanner.choose(selection, in: master)
    let plan = HLSPlanner.makePlan(master: master, tracks: tracks, video: try media(5),
                                   audioPlaylists: [try media(5, base: "https://cdn.example.net/a/r/", ext: "aac"),
                                                    try media(5, base: "https://cdn.example.net/a/e/", ext: "aac")],
                                   subtitlePlaylists: [try media(1, base: "https://cdn.example.net/s/", ext: "vtt")])

    let local = try XCTUnwrap(plan.playlists[HLSLocalPlan.masterFilename])
    XCTAssertFalse(local.contains("https://"), "the local master must not reference the network")
    XCTAssertTrue(local.contains("#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"audio720\",NAME=\"01. Многоголосый, закадровый (RUS)\",LANGUAGE=\"rus\",DEFAULT=YES,AUTOSELECT=YES,URI=\"audio_0/index.m3u8\""))
    XCTAssertTrue(local.contains("NAME=\"02. Оригинал (ENG)\",LANGUAGE=\"eng\",DEFAULT=NO,AUTOSELECT=YES,URI=\"audio_1/index.m3u8\""))
    XCTAssertTrue(local.contains("TYPE=SUBTITLES,GROUP-ID=\"sub\",NAME=\"English\",LANGUAGE=\"eng\",DEFAULT=NO,AUTOSELECT=NO,FORCED=NO,URI=\"sub_0/index.m3u8\""))
    XCTAssertTrue(local.contains("#EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x714,CODECS=\"avc1.64001f,mp4a.40.2\",AUDIO=\"audio720\",SUBTITLES=\"sub\"\nvideo/index.m3u8"))
    XCTAssertEqual(local.components(separatedBy: "DEFAULT=YES").count - 1, 1, "exactly one default audio")
    XCTAssertEqual(local.components(separatedBy: "#EXT-X-STREAM-INF").count - 1, 1)

    XCTAssertEqual(Set(plan.playlists.keys), ["master.m3u8", "video/index.m3u8", "audio_0/index.m3u8", "audio_1/index.m3u8", "sub_0/index.m3u8"])
    XCTAssertEqual(plan.files.count, 16)
    XCTAssertEqual(plan.files.first?.id, "video/00000.ts")
    XCTAssertEqual(plan.files.first { $0.id.hasPrefix("audio_1") }?.id, "audio_1/00000.aac")
    XCTAssertEqual(plan.files.last?.id, "sub_0/00000.vtt")
    XCTAssertEqual(plan.estimatedBytes, Int64(3_000_000.0 / 8 * 50.05))
  }

  func testLocalMediaPlaylistIsVODWithRelativeNames() throws {
    let (text, files) = HLSPlanner.localMediaPlaylist(try media(3), directory: "video", defaultExtension: "ts")
    XCTAssertEqual(text, """
    #EXTM3U
    #EXT-X-VERSION:3
    #EXT-X-TARGETDURATION:11
    #EXT-X-MEDIA-SEQUENCE:0
    #EXT-X-PLAYLIST-TYPE:VOD
    #EXTINF:10.010,
    00000.ts
    #EXTINF:10.010,
    00001.ts
    #EXTINF:10.010,
    00002.ts
    #EXT-X-ENDLIST

    """)
    XCTAssertEqual(files.map(\.id), ["video/00000.ts", "video/00001.ts", "video/00002.ts"])
    XCTAssertEqual(files[2].url.absoluteString, "https://cdn.example.net/v/720/seg-2.ts?token=y")
  }

  func testByteRangesAndMapShareOneLocalFile() throws {
    let text = """
    #EXTM3U
    #EXT-X-VERSION:7
    #EXT-X-TARGETDURATION:6
    #EXT-X-MAP:URI="init.mp4"
    #EXTINF:6.0,
    #EXT-X-BYTERANGE:1000@0
    media.m4s
    #EXTINF:6.0,
    #EXT-X-BYTERANGE:1000
    media.m4s
    #EXT-X-ENDLIST
    """
    let playlist = try HLSPlaylist.parseMedia(text, baseURL: URL(string: "https://cdn.example.net/f/index.m3u8")!)
    let (local, files) = HLSPlanner.localMediaPlaylist(playlist, directory: "video", defaultExtension: "ts")
    XCTAssertEqual(files.map(\.id), ["video/init_00000.mp4", "video/00001.m4s"], "each remote URL is fetched once")
    XCTAssertTrue(local.contains("#EXT-X-VERSION:7"))
    XCTAssertTrue(local.contains("#EXT-X-MAP:URI=\"init_00000.mp4\""))
    XCTAssertTrue(local.contains("#EXT-X-BYTERANGE:1000@0\n00001.m4s"))
    XCTAssertTrue(local.contains("#EXT-X-BYTERANGE:1000@1000\n00001.m4s"))
  }

  func testFileExtensionIsSanitized() {
    XCTAssertEqual(HLSPlanner.fileExtension(of: URL(string: "https://h/a.TS?x=1")!, default: "ts"), "ts")
    XCTAssertEqual(HLSPlanner.fileExtension(of: URL(string: "https://h/segment")!, default: "aac"), "aac")
    XCTAssertEqual(HLSPlanner.fileExtension(of: URL(string: "https://h/a.verylongext")!, default: "ts"), "ts")
  }
}
