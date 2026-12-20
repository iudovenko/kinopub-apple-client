//
//  AppComponentSnapshotTests.swift
//  KinoPubSnapshotTests
//
//  Parts of screens that live in the app module: shelf header, a poster shelf, search rows, episode cards. Data
//  from the app's design fixtures (the host runs with -seedFixtures YES -fixtureImages YES).
//

@testable import KinoPub
import KinoPubBackend
import KinoPubUI
import SwiftUI
import XCTest

@MainActor
final class AppComponentSnapshotTests: XCTestCase {

  private let chrome = ComponentSnapshot.chrome
  private var items: [MediaItem] { DesignFixtures.makeItems() }

  private var width: CGFloat {
    switch chrome {
    case .phone: 390
    case .tv: 1600
    default: 900
    }
  }

  private func canvas<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    content()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(Color.black)
      .snapshotEnvironment(chrome: chrome)
  }

  func testShelfHeader() {
    let view = canvas {
      VStack(alignment: .leading, spacing: 24) {
        ShelfHeader(title: "Shelf_Hot")
        ShelfHeader(title: "Shelf_Hot", seeAll: .collections)
        ShelfHeader(title: "Shelf_Hot", subtitle: Text(verbatim: "Подборка недели"), seeAll: .collections, count: 12)
      }
      .padding(.vertical, 16)
    }
    assertComponent(view, size: CGSize(width: width, height: chrome == .tv ? 320 : 220), named: "header")
  }

  func testPosterShelf() async {
    let items = Array(self.items.prefix(8))
    await ComponentSnapshot.prefetch(items)
    // In a stack, as in the app: a NavigationLink outside one is drawn disabled (dimmed).
    let view = canvas {
      NavigationStack {
        PosterShelf(title: "Shelf_Hot", items: items, route: { $0.id })
          .padding(.vertical, 16)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .background(Color.black)
          .toolbar(.hidden, for: .navigationBar)
      }
    }
    let posterHeight = chrome.metrics.posterWidth * 1.5
    assertComponent(view, size: CGSize(width: width, height: posterHeight + (chrome == .tv ? 260 : 150)),
                    named: "shelf")
  }

  func testSearchRows() async {
    let items = Array(self.items.prefix(4))
    await ComponentSnapshot.prefetch(items)
    let view = canvas {
      VStack(spacing: 12) {
        ForEach(items, id: \.id) { SearchResultRow(item: $0) }
      }
      .padding(16)
    }
    assertComponent(view, size: CGSize(width: min(width, 700), height: chrome == .tv ? 900 : 520), named: "rows")
  }

  func testEpisodeCards() async throws {
    let series = try XCTUnwrap(DesignFixtures.details(id: 990_001), "no fixture series")
    await ComponentSnapshot.prefetch([series])
    let episodes = try XCTUnwrap(series.seasons?.last?.episodes)
    let states: [WatchState] = [WatchState(status: 1, time: 0), WatchState(status: 0, time: 1_700), .unwatched]
    let cardWidth: CGFloat = chrome == .tv ? 420 : 240
    let view = canvas {
      VStack(alignment: .leading, spacing: 20) {
        HStack(alignment: .top, spacing: 16) {
          ForEach(0..<3, id: \.self) { index in
            EpisodeCardView(episode: episodes[index + 2], state: states[index], isDownloaded: index == 0,
                            isUpNext: index == 1)
              .frame(width: cardWidth)
          }
        }
        ForEach(0..<2, id: \.self) { index in
          EpisodeCardView(episode: episodes[index + 3], state: states[index + 1], isDownloaded: false, isRow: true,
                          isHighlighted: index == 0)
        }
      }
      .padding(16)
    }
    assertComponent(view, size: CGSize(width: width, height: chrome == .tv ? 900 : 520), named: "episodes")
  }
}
