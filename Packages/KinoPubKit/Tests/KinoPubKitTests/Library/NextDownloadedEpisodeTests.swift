//
//  NextDownloadedEpisodeTests.swift
//

import XCTest
@testable import KinoPubKit

private struct EpisodeMeta: Codable, Equatable, DownloadGroupingMeta {
  var groupID: Int
  var seasonNumber: Int?
  var episodeNumber: Int?
  var groupTitle: String { "Show" }
}

final class NextDownloadedEpisodeTests: XCTestCase {

  private func entry(_ name: String, show: Int = 1, season: Int?, episode: Int?) -> DownloadedFileInfo<EpisodeMeta> {
    DownloadedFileInfo(originalURL: URL(string: "https://example.com/\(name)")!,
                       localFilename: "Downloads/\(name)/master.m3u8",
                       downloadDate: Date(timeIntervalSince1970: 0),
                       metadata: EpisodeMeta(groupID: show, seasonNumber: season, episodeNumber: episode))
  }

  private func next(after season: Int, _ episode: Int, show: Int = 1,
                    in entries: [DownloadedFileInfo<EpisodeMeta>]) -> String? {
    NextDownloadedEpisode.find(after: EpisodePosition(season: season, episode: episode), inShow: show, among: entries)?
      .originalURL.lastPathComponent
  }

  func testNextEpisodeOfTheSameSeason() {
    let entries = [entry("s1e1", season: 1, episode: 1), entry("s1e2", season: 1, episode: 2), entry("s1e3", season: 1, episode: 3)]
    XCTAssertEqual(next(after: 1, 1, in: entries), "s1e2")
    XCTAssertEqual(next(after: 1, 2, in: entries), "s1e3")
  }

  func testCrossesIntoTheNextSeason() {
    let entries = [entry("s1e10", season: 1, episode: 10), entry("s2e1", season: 2, episode: 1), entry("s2e2", season: 2, episode: 2)]
    XCTAssertEqual(next(after: 1, 10, in: entries), "s2e1")
  }

  func testSkipsMissingSeasonsAndEpisodes() {
    let entries = [entry("s1e1", season: 1, episode: 1), entry("s1e5", season: 1, episode: 5), entry("s3e2", season: 3, episode: 2)]
    XCTAssertEqual(next(after: 1, 1, in: entries), "s1e5")
    XCTAssertEqual(next(after: 1, 5, in: entries), "s3e2")
  }

  func testUnsortedInputPicksTheClosestFollowingEpisode() {
    let entries = [entry("s2e3", season: 2, episode: 3), entry("s3e1", season: 3, episode: 1),
                   entry("s1e9", season: 1, episode: 9), entry("s2e1", season: 2, episode: 1), entry("s1e2", season: 1, episode: 2)]
    XCTAssertEqual(next(after: 1, 2, in: entries), "s1e9")
    XCTAssertEqual(next(after: 1, 9, in: entries), "s2e1")
    XCTAssertEqual(next(after: 2, 1, in: entries), "s2e3")
  }

  func testEpisodeNumbersAreComparedNumerically() {
    let entries = [entry("s1e10", season: 1, episode: 10), entry("s1e2", season: 1, episode: 2), entry("s10e1", season: 10, episode: 1)]
    XCTAssertEqual(next(after: 1, 1, in: entries), "s1e2")
    XCTAssertEqual(next(after: 1, 2, in: entries), "s1e10")
    XCTAssertEqual(next(after: 1, 10, in: entries), "s10e1")
  }

  func testOtherShowsAreIgnored() {
    let entries = [entry("other", show: 2, season: 1, episode: 2), entry("mine", show: 1, season: 2, episode: 1)]
    XCTAssertEqual(next(after: 1, 1, show: 1, in: entries), "mine")
    XCTAssertNil(next(after: 1, 2, show: 2, in: entries))
  }

  func testLastEpisodeHasNoSuccessor() {
    let entries = [entry("s1e1", season: 1, episode: 1), entry("s2e4", season: 2, episode: 4)]
    XCTAssertNil(next(after: 2, 4, in: entries))
    XCTAssertNil(next(after: 3, 1, in: entries))
  }

  func testCurrentEpisodeDoesNotHaveToBeDownloaded() {
    let entries = [entry("s1e4", season: 1, episode: 4)]
    XCTAssertEqual(next(after: 1, 2, in: entries), "s1e4")
  }

  func testMoviesAndEntriesWithoutNumbersAreNeverPicked() {
    let entries = [entry("movie", season: nil, episode: nil), entry("broken", season: 1, episode: nil)]
    XCTAssertNil(next(after: 0, 0, in: entries))
  }

  func testDuplicatesPreferTheFirstEntry() {
    let entries = [entry("newest", season: 1, episode: 2), entry("older", season: 1, episode: 2)]
    XCTAssertEqual(next(after: 1, 1, in: entries), "newest")
  }

  func testEmptyListHasNoSuccessor() {
    XCTAssertNil(next(after: 1, 1, in: []))
  }

  func testExactEntryLookup() {
    let entries = [entry("other", show: 2, season: 1, episode: 2), entry("s1e2", season: 1, episode: 2)]
    let found = NextDownloadedEpisode.entry(at: EpisodePosition(season: 1, episode: 2), inShow: 1, among: entries)
    XCTAssertEqual(found?.originalURL.lastPathComponent, "s1e2")
    XCTAssertNil(NextDownloadedEpisode.entry(at: EpisodePosition(season: 1, episode: 3), inShow: 1, among: entries))
  }
}
