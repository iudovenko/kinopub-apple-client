//
//  WatchStatusIndexTests.swift
//

import XCTest
@testable import KinoPubBackend

final class WatchStatusIndexTests: XCTestCase {

  func testMovieInProgressShowsProgress() {
    let index = WatchStatusIndex.build(inProgress: [1: 0.4], facts: [:], downloaded: [])
    XCTAssertEqual(index[1]?.progress, 0.4)
    XCTAssertEqual(index[1]?.watched, false)
  }

  func testAPeekIsNotProgress() {
    let index = WatchStatusIndex.build(inProgress: [1: 0.01, 2: nil], facts: [:], downloaded: [])
    XCTAssertNil(index[1])
    XCTAssertNil(index[2])
  }

  func testNearlyFinishedMovieCountsAsWatched() {
    let index = WatchStatusIndex.build(inProgress: [1: 0.95], facts: [:], downloaded: [])
    XCTAssertEqual(index[1]?.watched, true)
    XCTAssertNil(index[1]?.progress)
  }

  func testSeriesShowsEpisodesOnlyWithAKnownTotal() {
    let facts = [7: TitleWatchFact(watchedEpisodes: 5, totalEpisodes: 10, watched: false)]
    let index = WatchStatusIndex.build(inProgress: [7: 0.5], facts: facts, downloaded: [])
    XCTAssertEqual(index[7]?.episodesWatched, 5)
    XCTAssertEqual(index[7]?.episodesTotal, 10)
    XCTAssertEqual(index[7]?.progress, 0.5)
    XCTAssertEqual(index[7]?.watched, false)
  }

  func testAnEpisodeNearTheEndDoesNotMarkTheSeriesWatched() {
    let facts = [7: TitleWatchFact(watchedEpisodes: 5, totalEpisodes: 10, watched: false)]
    let index = WatchStatusIndex.build(inProgress: [7: 0.97], facts: facts, downloaded: [])
    XCTAssertEqual(index[7]?.watched, false)
  }

  func testEveryEpisodeWatchedIsAWatchedSeries() {
    let facts = [7: TitleWatchFact(watchedEpisodes: 8, totalEpisodes: 8, watched: true)]
    let index = WatchStatusIndex.build(inProgress: [:], facts: facts, downloaded: [])
    XCTAssertEqual(index[7]?.watched, true)
    XCTAssertNil(index[7]?.episodesWatched)
  }

  func testUnwatchedFactSaysNothing() {
    let facts = [3: TitleWatchFact(watchedEpisodes: 0, totalEpisodes: 0, watched: false)]
    XCTAssertNil(WatchStatusIndex.build(inProgress: [:], facts: facts, downloaded: [])[3])
  }

  func testDownloadIsIndependent() {
    let facts = [3: TitleWatchFact(watchedEpisodes: 0, totalEpisodes: 0, watched: true)]
    let index = WatchStatusIndex.build(inProgress: [:], facts: facts, downloaded: [3, 4])
    XCTAssertEqual(index[3], WatchStatus(watched: true, downloaded: true))
    XCTAssertEqual(index[4], WatchStatus(downloaded: true))
  }
}
