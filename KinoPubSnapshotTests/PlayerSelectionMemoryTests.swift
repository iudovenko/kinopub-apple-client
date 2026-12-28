//
//  PlayerSelectionMemoryTests.swift
//  KinoPubSnapshotTests
//
//  The dub remembered for a show is one record for the show (docs/specs/playback-1.3.md, A): a downloaded episode
//  reads and writes the same record as the episode played online, and a download keeps the studio of its tracks.
//

import XCTest
import KinoPubBackend
@testable import KinoPub

@MainActor
final class PlayerSelectionMemoryTests: XCTestCase {

  private func episode(id: Int, number: Int, season: Int, show: Int) throws -> Episode {
    let json = #"{"id":\#(id),"title":"","thumbnail":"","duration":60,"tracks":1,"number":\#(number),"ac3":0,"audios":[],"#
      + #""watched":0,"watching":{"status":-1,"time":0},"subtitles":[],"files":[]}"#
    var decoded = try JSONDecoder().decode(Episode.self, from: Data(json.utf8))
    decoded.mediaId = show
    decoded.seasonNumber = season
    return decoded
  }

  func testOfflineEpisodeSharesTheShowsRecord() throws {
    let online = try episode(id: 5551, number: 3, season: 1, show: 990001)
    let offline = DownloadMeta(id: 990001, files: [], originalTitle: "The Boys S1E3", localizedTitle: "Пацаны S1E3", imageUrl: "",
                               metadata: WatchingMetadata(id: 5551, video: 3, season: 1))
    XCTAssertEqual(PlayerManager.watchMetadata(of: offline).id, PlayerManager.watchMetadata(of: online).id)
    XCTAssertEqual(PlayerManager.watchMetadata(of: online).id, 990001)
  }

  func testDownloadKeepsTheStudiosOfItsTracks() throws {
    let seasons = #"""
    [{"id":1,"title":"","number":1,"watching":{"status":0},"episodes":[{"id":5551,"title":"","thumbnail":"","duration":60,"tracks":2,"number":3,"ac3":0,
       "audios":[{"id":1,"index":1,"codec":"aac","channels":2,"lang":"rus","type":{"id":2,"title":"Дубляж"},"author":{"id":101,"title":"Невафильм"}},
                 {"id":2,"index":2,"codec":"aac","channels":6,"lang":"rus","type":{"id":4,"title":"Многоголосый"},"author":{"id":102,"title":"LostFilm"}}],
       "watched":0,"watching":{"status":-1,"time":0},"subtitles":[],"files":[]}]}]
    """#
    var item = MediaItem.mock(id: 990001)
    item.seasons = try JSONDecoder().decode([Season].self, from: Data(seasons.utf8))
    let downloadable = DownloadableMediaItem(name: "S1E3", files: [], mediaItem: item,
                                             watchingMetadata: WatchingMetadata(id: 5551, video: 3, season: 1))
    let meta = DownloadMeta.make(from: downloadable, audioNames: ["Русский 2"], masterAudioNames: ["Русский", "Русский 2"])
    XCTAssertEqual(meta.audioTracks?.map(\.authorId), [102])
    XCTAssertEqual(meta.audioTracks?.first?.renditionName, "Русский 2")
    // Stored and read back (the downloads database is JSON / plist of this type).
    let decoded = try JSONDecoder().decode(DownloadMeta.self, from: JSONEncoder().encode(meta))
    XCTAssertEqual(decoded.audioTracks, meta.audioTracks)
  }
}
