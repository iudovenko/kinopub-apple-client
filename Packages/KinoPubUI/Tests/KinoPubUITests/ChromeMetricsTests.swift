import XCTest
import SwiftUI
@testable import KinoPubUI

/// A Mac keeps the sizes the screens had before the metrics existed, a phone and an iPad look like the Apple TV app
/// there, a TV gets the 10-foot sizes.
final class ChromeMetricsTests: XCTestCase {
  func testMacKeepsItsSizes() {
    let m = PlatformChrome.mac.metrics
    XCTAssertEqual(m.posterWidth, 132); XCTAssertEqual(m.cardSpacing, 14); XCTAssertEqual(m.shelfTitleSize, 20)
    XCTAssertEqual(m.posterTitleSize, 14); XCTAssertEqual(m.posterSubtitleSize, 13)
    XCTAssertEqual(m.posterCornerRadius, 12); XCTAssertEqual(m.posterBadgeHeight, 20)
    XCTAssertFalse(m.liftsArtwork); XCTAssertNil(m.libraryTitleSize)
    XCTAssertNil(m.continueCardWidth); XCTAssertFalse(m.showsHomeHero)
    XCTAssertEqual(m.titleInset, 20); XCTAssertEqual(m.titleMaxWidth, 1400); XCTAssertFalse(m.showsTitleHero)
    XCTAssertTrue(m.showsPlayerOverlays)
    XCTAssertNil(m.posterGridMinimum)
    XCTAssertFalse(m.searchSplitsKinds); XCTAssertNil(m.searchInset); XCTAssertFalse(m.offersTabsOnTop); XCTAssertFalse(m.offersPlayerButtons)
    XCTAssertNil(m.chipTextSize)
    XCTAssertNil(m.chipHeight)
    XCTAssertEqual(m.chipFocusRoom, 0)
    XCTAssertTrue(m.fadesTypeBarEdge)
    XCTAssertFalse(m.discoverSplitsKinds)
    XCTAssertEqual([m.activationTitleSize, m.activationTextSize, m.activationCodeSize, m.activationCodeHeight,
                    m.activationSpacing, m.activationInset], [24, 16, 40, 44, 50, 16])
    XCTAssertNil(m.activationQRSize)
    XCTAssertTrue(m.activationOpensLink)
    XCTAssertTrue(m.activationCopiesCode)
    XCTAssertNil(m.tileHeight); XCTAssertNil(m.tileWidth)
    XCTAssertNil(m.filterSheetSize); XCTAssertFalse(m.pushesFilterLists); XCTAssertEqual(m.stateScale, 1); XCTAssertFalse(m.profileIsSettings)
    XCTAssertNil(m.collectionCardWidth)
    XCTAssertNil(m.episodeCardWidth); XCTAssertNil(m.sectionTitleSize); XCTAssertNil(m.peopleLabelWidth); XCTAssertEqual(m.episodesPanelTitleSize, 20)
    XCTAssertTrue(m.tabRootShowsTitle); XCTAssertFalse(m.randomInFilterBar); XCTAssertEqual(m.factsScale, 1)
    XCTAssertEqual(m.cardFocusRoom, 0); XCTAssertEqual(m.typeBarFadeWidth, 32); XCTAssertEqual(m.settingsMaxWidth, 1100)
    XCTAssertNil(m.settingsAccountWidth); XCTAssertTrue(m.settingsRowsShareCard)
    XCTAssertNil(m.settingsInset); XCTAssertTrue(m.offersLogExport)
    XCTAssertEqual(m.posterBadgeSize, 11); XCTAssertEqual(m.posterBadgeHeight, 20)
    XCTAssertFalse(m.showsArtHeaders); XCTAssertFalse(m.opensWithZoom); XCTAssertFalse(m.usesBigPosters); XCTAssertFalse(m.coversStart)
    XCTAssertEqual(PlatformChrome.mac.metrics.screenInset, 20)
  }

  /// Big art on every page, Home with one's own titles only, episodes and genres as cards; nothing sized for a remote.
  func testPhoneAndPadShowBigArt() {
    for chrome in [PlatformChrome.phone, .pad] {
      let m = chrome.metrics
      XCTAssertTrue(m.showsArtHeaders); XCTAssertTrue(m.showsHomeHero); XCTAssertTrue(m.homeHoldsOwnTitles)
      XCTAssertTrue(m.discoverSplitsKinds); XCTAssertTrue(m.opensWithZoom); XCTAssertTrue(m.usesBigPosters)
      XCTAssertFalse(m.isFocusDriven); XCTAssertFalse(m.liftsArtwork); XCTAssertFalse(m.showsTitleHero); XCTAssertFalse(m.showsHomeHaze)
      XCTAssertNotNil(m.episodeCardWidth); XCTAssertNotNil(m.tileHeight); XCTAssertNotNil(m.collectionCardWidth)
      XCTAssertFalse(m.continueShowsRatings); XCTAssertFalse(m.profileIsSettings); XCTAssertTrue(m.showsPlayerOverlays)
      XCTAssertEqual(m.cardFocusRoom, 0); XCTAssertNil(m.libraryTitleSize); XCTAssertEqual(m.stateScale, 1)
    }
    XCTAssertEqual(PlatformChrome.phone.metrics.screenInset, 16)
    XCTAssertEqual(PlatformChrome.phone.metrics.posterGridColumns, 2)
    XCTAssertTrue(PlatformChrome.phone.metrics.heroIsCentered); XCTAssertFalse(PlatformChrome.pad.metrics.heroIsCentered)
  }

  /// A tall banner on a phone, most of an iPad's screen either way up, never a sliver of the frame.
  func testArtHeight() {
    let phone = PlatformChrome.phone.metrics, pad = PlatformChrome.pad.metrics
    XCTAssertEqual(phone.artHeight(on: CGSize(width: 402, height: 874)), 647)
    XCTAssertEqual(phone.artHeight(on: CGSize(width: 320, height: 874)), 518)
    XCTAssertEqual(pad.artHeight(on: CGSize(width: 1376, height: 1032)), 764)
    XCTAssertEqual(pad.artHeight(on: CGSize(width: 1032, height: 1376)), 846)
    XCTAssertGreaterThan(phone.artHeight(on: .zero), 0)
  }

  func testTVUsesTenFootSizes() {
    let m = PlatformChrome.tv.metrics
    XCTAssertEqual(m.screenInset, 80); XCTAssertEqual(m.posterWidth, 248); XCTAssertEqual(m.continueCardWidth, 430)
    XCTAssertTrue(m.isFocusDriven); XCTAssertFalse(m.showsArtHeaders); XCTAssertFalse(m.usesBigPosters)
    XCTAssertTrue(m.showsHomeHero); XCTAssertEqual(m.homeHeroHeight, 740); XCTAssertEqual(m.homeHeroTitleSize, 76)
    XCTAssertTrue(m.liftsArtwork); XCTAssertEqual(m.libraryTitleSize, 64)
    XCTAssertTrue(m.discoverSplitsKinds)
    XCTAssertGreaterThanOrEqual(m.posterStackSpacing, 24)
    XCTAssertFalse(m.showsPlayerOverlays)
    XCTAssertEqual(m.posterGridMinimum, 248)
    XCTAssertTrue(m.searchSplitsKinds); XCTAssertEqual(m.searchInset, 40); XCTAssertTrue(m.offersTabsOnTop); XCTAssertTrue(m.offersPlayerButtons)
    XCTAssertFalse(m.offersListLayout)
    XCTAssertEqual(m.chipHeight, 56)
    XCTAssertFalse(m.fadesTypeBarEdge)
    XCTAssertEqual(m.tileHeight, 170); XCTAssertEqual(m.tileWidth, 300)
    XCTAssertEqual(m.filterSheetSize?.width, 1100); XCTAssertTrue(m.pushesFilterLists); XCTAssertEqual(m.stateScale, 1.6); XCTAssertTrue(m.profileIsSettings)
    XCTAssertNotNil(m.activationQRSize)
    XCTAssertFalse(m.activationOpensLink)
    XCTAssertFalse(m.activationCopiesCode)
    XCTAssertTrue(m.activationCodeMonospaced)
    XCTAssertEqual(m.episodeCardWidth, 460); XCTAssertEqual(m.sectionTitleSize, 38); XCTAssertEqual(m.peopleLabelWidth, 220); XCTAssertEqual(m.episodesPanelTitleSize, 38)
    XCTAssertFalse(m.tabRootShowsTitle); XCTAssertTrue(m.randomInFilterBar); XCTAssertEqual(m.factsScale, 2)
    XCTAssertGreaterThanOrEqual(m.cardFocusRoom, 24); XCTAssertGreaterThan(m.typeBarFadeWidth, 32)
    XCTAssertNotNil(m.settingsAccountWidth); XCTAssertFalse(m.settingsRowsShareCard)
    XCTAssertEqual(m.settingsInset, 0); XCTAssertFalse(m.offersLogExport)
    XCTAssertGreaterThanOrEqual(m.posterBadgeSize, 20)
  }

  /// iOS follows the width class; a Mac and a TV are what they are whatever the class.
  func testResolvedChrome() {
#if os(iOS)
    XCTAssertEqual(PlatformChrome.resolved(sizeClass: .compact), .phone)
    XCTAssertEqual(PlatformChrome.resolved(sizeClass: .regular), .pad)
#elseif os(macOS)
    XCTAssertEqual(PlatformChrome.resolved(sizeClass: .compact), .mac)
    XCTAssertEqual(PlatformChrome.resolved(sizeClass: .regular), .mac)
#endif
  }
}
