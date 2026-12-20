//
//  PosterSnapshotTests.swift
//  KinoPubSnapshotTests
//
//  Posters (`ContentItemView`): 4K badge, both / one / no scores, every `CardStatusOverlay` state, a long title,
//  the original title and the bookmark status line; ratings in their three styles.
//

import KinoPubBackend
import KinoPubUI
import SwiftUI
import XCTest

@MainActor
final class PosterSnapshotTests: XCTestCase {

  private let posterWidth = ComponentSnapshot.chrome.metrics.posterWidth


  private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    HStack(alignment: .top, spacing: 16) { content() }
      .padding(16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(Color.black)
  }

  private var rowSize: CGSize {
    CGSize(width: (posterWidth + 16) * 5 + 16, height: posterWidth * 1.5 + 120)
  }

  func testScores() async {
    await ComponentSnapshot.prefetch(SnapshotFixtures.all)
    let view = row {
      ForEach([SnapshotFixtures.movie, SnapshotFixtures.series, SnapshotFixtures.kinopoiskOnly,
               SnapshotFixtures.noScores, SnapshotFixtures.longTitle], id: \.id) { item in
        ContentItemView(mediaItem: item).frame(width: self.posterWidth)
      }
    }
    assertComponent(view.snapshotEnvironment(), size: rowSize, named: "scores")
  }

  func testStatuses() async {
    await ComponentSnapshot.prefetch(SnapshotFixtures.all)
    let statuses: [Int: WatchStatus] = [
      SnapshotFixtures.movie.id: WatchStatus(watched: true),
      SnapshotFixtures.series.id: WatchStatus(progress: 0.4, episodesWatched: 5, episodesTotal: 10),
      SnapshotFixtures.kinopoiskOnly.id: WatchStatus(progress: 0.7),
      SnapshotFixtures.noScores.id: WatchStatus(downloaded: true),
      SnapshotFixtures.longTitle.id: WatchStatus(watched: true, downloaded: true)
    ]
    let view = row {
      ForEach(SnapshotFixtures.all, id: \.id) { item in
        ContentItemView(mediaItem: item, showsStatus: true).frame(width: self.posterWidth)
      }
    }
    assertComponent(view.snapshotEnvironment(watchStatus: { statuses[$0] }), size: rowSize, named: "statuses")
  }

  func testOriginalTitles() async {
    await ComponentSnapshot.prefetch(SnapshotFixtures.all)
    let view = row {
      ForEach([SnapshotFixtures.movie, SnapshotFixtures.series, SnapshotFixtures.noScores], id: \.id) { item in
        ContentItemView(mediaItem: item, showsOriginalTitle: true).frame(width: self.posterWidth)
      }
      ContentItemView(mediaItem: SnapshotFixtures.kinopoiskOnly, showsKind: false, showsQuality: false,
                      caption: Text(verbatim: "Далее: С3 · Э8")).frame(width: self.posterWidth)
    }
    assertComponent(view.snapshotEnvironment(), size: rowSize, named: "original")
  }

  func testRatingStyles() {
    let both = TitleRatings(kinopoisk: 8.0, imdb: 8.5)
    let view = VStack(alignment: .leading, spacing: 16) {
      TitleRatingsView(both, style: .poster)
      TitleRatingsView(both, style: .caption)
      TitleRatingsView(both, style: .inline)
      TitleRatingsView(TitleRatings(kinopoisk: 6.9, imdb: nil), style: .inline)
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Color(white: 0.25))
    assertComponent(view.snapshotEnvironment(), size: CGSize(width: 360, height: 200), named: "ratings")
  }
}
