//
//  DownloadLibraryTests.swift
//

import XCTest
@testable import KinoPubKit

private struct FakeMeta: Codable, Equatable, DownloadGroupingMeta {
  var groupID: Int
  var seasonNumber: Int?
  var episodeNumber: Int?
  var groupTitle: String
}

final class DownloadLibraryTests: XCTestCase {

  private func entry(_ name: String, show: Int, season: Int? = nil, episode: Int? = nil, title: String = "Show",
                     size: Int64? = 100, daysAgo: Double = 0) -> DownloadedFileInfo<FakeMeta> {
    DownloadedFileInfo(originalURL: URL(string: "https://example.com/\(name)")!,
                       localFilename: "Downloads/\(name)/master.m3u8",
                       downloadDate: Date(timeIntervalSince1970: 1_000_000 - daysAgo * 86_400),
                       metadata: FakeMeta(groupID: show, seasonNumber: season, episodeNumber: episode, groupTitle: title),
                       sizeOnDisk: size)
  }

  func testEpisodesOfAShowAreGroupedAndMoviesStaySingle() {
    let items = [
      entry("e6", show: 1, season: 1, episode: 6, title: "Parks", size: 200, daysAgo: 0),
      entry("movie", show: 2, size: 1_000, daysAgo: 1),
      entry("e2", show: 1, season: 1, episode: 2, title: "Parks", size: 300, daysAgo: 2),
      entry("s2e1", show: 1, season: 2, episode: 1, title: "Parks", size: nil, daysAgo: 3)
    ]
    let entries = DownloadLibrary.group(items)
    XCTAssertEqual(entries.count, 2)

    guard case .show(let group) = entries[0] else { return XCTFail("expected a group first (newest episode)") }
    XCTAssertEqual(group.title, "Parks")
    XCTAssertEqual(group.id, "show:1")
    XCTAssertEqual(group.episodes.map(\.localFilename),
                   ["Downloads/e2/master.m3u8", "Downloads/e6/master.m3u8", "Downloads/s2e1/master.m3u8"])
    XCTAssertEqual(group.totalBytes, 500)   // unknown size counts as 0
    XCTAssertTrue(group.spansSeveralSeasons)

    guard case .single(let movie) = entries[1] else { return XCTFail("expected the movie") }
    XCTAssertEqual(movie.localFilename, "Downloads/movie/master.m3u8")
    XCTAssertEqual(entries[1].id, movie.localFilename)
  }

  func testShowWithOneEpisodeStaysSingle() {
    let entries = DownloadLibrary.group([entry("e1", show: 1, season: 1, episode: 1),
                                         entry("other", show: 3, season: 1, episode: 4),
                                         entry("other2", show: 3, season: 1, episode: 5)])
    XCTAssertEqual(entries.count, 2)
    guard case .single = entries[0], case .show(let group) = entries[1] else { return XCTFail("unexpected grouping") }
    XCTAssertFalse(group.spansSeveralSeasons)
    XCTAssertEqual(DownloadLibrary.group([entry("e1", show: 1, season: 1, episode: 1)], minimumEpisodes: 1).count, 1)
    if case .show = DownloadLibrary.group([entry("e1", show: 1, season: 1, episode: 1)], minimumEpisodes: 1)[0] {} else {
      XCTFail("minimumEpisodes 1 must group a single episode")
    }
  }

  func testSelectedIdsExpandGroups() {
    let items = [entry("a", show: 1, season: 1, episode: 1), entry("b", show: 1, season: 1, episode: 2),
                 entry("m", show: 2), entry("n", show: 3)]
    let entries = DownloadLibrary.group(items)
    let picked = DownloadLibrary.items(for: ["show:1", "Downloads/n/master.m3u8", "Downloads/a/master.m3u8", "x"],
                                       in: entries)
    XCTAssertEqual(picked.map(\.localFilename),
                   ["Downloads/a/master.m3u8", "Downloads/b/master.m3u8", "Downloads/n/master.m3u8"])
  }

  func testShowTitleIsRecoveredFromCombinedTitle() {
    XCTAssertEqual(DownloadLibrary.showTitle(fromCombinedTitle: "Парки и зоны отдыха S1E6"), "Парки и зоны отдыха")
    XCTAssertEqual(DownloadLibrary.showTitle(fromCombinedTitle: "Show S12E104"), "Show")
    XCTAssertEqual(DownloadLibrary.showTitle(fromCombinedTitle: "Movie"), "Movie")
    XCTAssertEqual(DownloadLibrary.showTitle(fromCombinedTitle: "S1E6"), "S1E6")
    XCTAssertEqual(DownloadLibrary.showTitle(fromCombinedTitle: "S1E6 the movie"), "S1E6 the movie")
  }
}
