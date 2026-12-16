import XCTest
@testable import KinoPubUI

final class TitleActionsTests: XCTestCase {
  private enum Event: Equatable { case open(Int), choose(Int) }
  private var events: [Event] = []
  private lazy var navigation = TitleNavigation(openPage: { [unowned self] in events.append(.open($0.id)) },
                                                chooseEpisode: { [unowned self] in events.append(.choose($0.id)) })

  private let series = TitleSubject(id: 7, isSeries: true, title: "Наследники")
  private let movie = TitleSubject(id: 9, isSeries: false, title: "Дюна")

  private func ids(_ menu: TitleMenu) -> [String] { TitleActions.make(menu, navigation: navigation).map(\.id) }

  func testSeriesOffersOpenPageAndChooseEpisode() {
    XCTAssertEqual(ids(TitleMenu(subject: series, idPrefix: "x")), ["openPage", "chooseEpisode"])
  }

  func testMovieOffersOnlyOpenPage() {
    XCTAssertEqual(ids(TitleMenu(subject: movie, idPrefix: "x")), ["openPage"])
  }

  func testExtrasComeAfterTheCommonEntries() {
    let menu = TitleMenu(subject: series, idPrefix: "continueWatching",
                         extras: [.custom("hide", "Continue_Hide", "eye.slash", role: .destructive) {}])
    XCTAssertEqual(ids(menu), ["openPage", "chooseEpisode", "hide"])
    let hide = TitleActions.make(menu, navigation: navigation).last!
    XCTAssertEqual(TitleActions.identifier(menu, hide), "continueWatching.hide")
  }

  func testPosterMenuAddsBookmarksAndShareOnlyWhenGiven() {
    let url = URL(string: "https://example.invalid/item/7")!
    XCTAssertEqual(ids(TitleMenu(subject: series, idPrefix: "poster", addToBookmarks: {}, shareURL: url)),
                   ["openPage", "chooseEpisode", "addToBookmarks", "share"])
    XCTAssertEqual(ids(TitleMenu(subject: movie, idPrefix: "poster", shareURL: url)), ["openPage", "share"])
  }

  func testSeriesIsDecidedByType() {
    for type in ["serial", "docuserial", "tvshow"] { XCTAssertTrue(TitleSubject.isSeries(type: type), type) }
    for type in ["movie", "documovie", "concert", "3D"] { XCTAssertFalse(TitleSubject.isSeries(type: type), type) }
    XCTAssertFalse(TitleSubject.isSeries(type: nil))
  }

  func testEntriesNavigateThroughTheInstalledNavigation() {
    for action in TitleActions.make(TitleMenu(subject: series, idPrefix: "x"), navigation: navigation) {
      if case .button(let run) = action.kind { run() }
    }
    XCTAssertEqual(events, [.open(7), .choose(7)])
  }
}
