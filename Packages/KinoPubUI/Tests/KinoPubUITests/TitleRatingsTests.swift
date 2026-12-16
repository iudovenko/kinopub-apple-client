import XCTest
import SwiftUI
@testable import KinoPubUI

final class TitleRatingsTests: XCTestCase {
  private let ru = Locale(identifier: "ru_RU")
  private let en = Locale(identifier: "en_US")

  func testFormatsOneDecimalInTheUsersLanguage() {
    XCTAssertEqual(TitleRatings.format(7.5, locale: ru), "7,5")
    XCTAssertEqual(TitleRatings.format(7, locale: ru), "7,0")
    XCTAssertEqual(TitleRatings.format(8.34, locale: en), "8.3")
  }

  func testDropsWhatIsNotAScore() {
    for bad in [nil, 0, -1, .nan, .infinity, 11] as [Double?] {
      XCTAssertTrue(TitleRatings(kinopoisk: bad, imdb: bad).isEmpty, "\(String(describing: bad)) counted as a score")
    }
    XCTAssertEqual(TitleRatings(kinopoisk: 10, imdb: nil).scores.map(\.value), [10])
  }

  func testKinopoiskComesFirstAndIMDbStandsInForIt() {
    let both = TitleRatings(kinopoisk: 8.0, imdb: 8.7)
    XCTAssertEqual(both.scores.map(\.source), [.kinopoisk, .imdb])
    XCTAssertEqual(both.primary?.source, .kinopoisk)
    XCTAssertEqual(TitleRatings(kinopoisk: 0, imdb: 8.1).primary?.source, .imdb)
    XCTAssertEqual(TitleRatings(kinopoisk: 0, imdb: 8.1).scores.count, 1)
  }

  func testSpokenTextListsEveryScoreInOrder() throws {
    let spoken = try XCTUnwrap(TitleRatings(kinopoisk: 8.3, imdb: 8.5).spokenText(locale: ru))
    XCTAssertTrue(spoken.hasSuffix("8,3, IMDb 8,5"), spoken)
    XCTAssertNil(TitleRatings(kinopoisk: nil, imdb: 0).spokenText(locale: ru))
    XCTAssertEqual(TitleRatings(kinopoisk: nil, imdb: 6.6).spokenText(locale: ru), "IMDb 6,6")
  }

  func testOldSnapshotsWithoutScoresStillDecode() throws {
    let decoded = try JSONDecoder().decode(TitleRatings.self, from: Data("{}".utf8))
    XCTAssertTrue(decoded.isEmpty)
  }

  /// A small poster stacks КП over IMDb (narrower than one line), a big one keeps one line; no scores draw nothing.
  @MainActor
  func testPosterBadgeStacksWhenNarrow() throws {
    let ratings = TitleRatings(kinopoisk: 8.0, imdb: 8.7)
    func size(width: CGFloat) -> CGSize {
      let renderer = ImageRenderer(content: TitleRatingsView(ratings, style: .poster).frame(maxWidth: width).fixedSize(horizontal: false, vertical: true))
      renderer.proposedSize = ProposedViewSize(width: width, height: nil)
      guard let image = renderer.cgImage else { return .zero }
      return CGSize(width: image.width, height: image.height)
    }
    let wide = size(width: 132 - 14), narrow = size(width: 104 - 14)
    XCTAssertGreaterThan(narrow.height, wide.height, "На узком постере плашка не в две строки")
    let empty = ImageRenderer(content: TitleRatingsView(TitleRatings(kinopoisk: nil, imdb: nil), style: .poster))
    XCTAssertEqual(empty.cgImage?.width ?? 0, 0)
  }
}
