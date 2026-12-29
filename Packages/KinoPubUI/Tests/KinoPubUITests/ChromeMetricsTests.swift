import XCTest
import SwiftUI
@testable import KinoPubUI

/// Phone, pad and Mac keep the sizes the screens had before the metrics existed; a TV gets the 10-foot ones.
final class ChromeMetricsTests: XCTestCase {
  func testPhonePadMacKeepTodaysSizes() {
    for chrome in [PlatformChrome.phone, .pad, .mac] {
      let m = chrome.metrics
      XCTAssertEqual(m.posterWidth, 132); XCTAssertEqual(m.cardSpacing, 14); XCTAssertEqual(m.shelfTitleSize, 20)
      XCTAssertEqual(m.posterTitleSize, 14); XCTAssertEqual(m.posterSubtitleSize, 13)
      XCTAssertEqual(m.posterCornerRadius, 12); XCTAssertEqual(m.posterBadgeHeight, 20)
      XCTAssertNil(m.continueCardWidth); XCTAssertFalse(m.showsHomeHero)
      XCTAssertEqual(m.titleInset, 20); XCTAssertEqual(m.titleMaxWidth, 1400); XCTAssertFalse(m.showsTitleHero)
      XCTAssertTrue(m.showsPlayerOverlays)
      XCTAssertNil(m.posterGridMinimum)
      XCTAssertTrue(m.searchOffersRefinements)
      XCTAssertNil(m.searchInset); XCTAssertFalse(m.searchKeepsSystemBackdrop)
      XCTAssertNil(m.chipTextSize)
      XCTAssertNil(m.chipHeight)
      XCTAssertEqual(m.chipFocusRoom, 0)
      XCTAssertTrue(m.fadesTypeBarEdge)
      XCTAssertFalse(m.opaqueTypeBar)
      XCTAssertEqual([m.activationTitleSize, m.activationTextSize, m.activationCodeSize, m.activationCodeHeight,
                      m.activationSpacing, m.activationInset], [24, 16, 40, 44, 50, 16])
      XCTAssertNil(m.activationQRSize)
      XCTAssertTrue(m.activationOpensLink)
      XCTAssertTrue(m.activationCopiesCode)
      XCTAssertNil(m.tileHeight); XCTAssertNil(m.tileWidth)
      XCTAssertNil(m.collectionCardWidth); XCTAssertNil(m.collectionCoverSize); XCTAssertNil(m.collectionCardHeight)
      XCTAssertFalse(m.collectionCaptionBelow)
      XCTAssertNil(m.episodeCardWidth); XCTAssertNil(m.sectionTitleSize); XCTAssertNil(m.peopleLabelWidth); XCTAssertEqual(m.episodesPanelTitleSize, 20)
      XCTAssertTrue(m.tabRootShowsTitle); XCTAssertFalse(m.randomInFilterBar); XCTAssertEqual(m.factsScale, 1)
      XCTAssertEqual(m.cardFocusRoom, 0); XCTAssertEqual(m.typeBarFadeWidth, 32); XCTAssertEqual(m.settingsMaxWidth, 1100)
      XCTAssertNil(m.settingsAccountWidth); XCTAssertTrue(m.settingsRowsShareCard)
      XCTAssertNil(m.settingsInset); XCTAssertTrue(m.offersLogExport)
      XCTAssertEqual(m.posterBadgeSize, 11); XCTAssertEqual(m.posterBadgeHeight, 20)
      // 1.3: the TV's focus and marks change nothing here.
      XCTAssertFalse(m.seeAllFollowsFocus); XCTAssertFalse(m.liftsArtwork)
      XCTAssertNil(m.posterMarkHeight); XCTAssertEqual(m.posterMarkInset, 6)
      XCTAssertNil(m.focusedBackdropMaxLuminance); XCTAssertNil(m.wallTitleSize)
      XCTAssertFalse(m.homeShowsLibraryShelves); XCTAssertFalse(m.discoverSplitsKinds)
      XCTAssertNil(m.titleColumnWidth); XCTAssertTrue(m.titleNameSizes.isEmpty); XCTAssertNil(m.titlePlotLines); XCTAssertNil(m.titleHeaderHeight); XCTAssertFalse(m.zoomsTitleOpen)
      XCTAssertNil(m.episodeEyebrowSize); XCTAssertNil(m.episodeTitleSize); XCTAssertNil(m.episodeMarkSize)
      XCTAssertFalse(m.searchGroupsKinds)
      XCTAssertNil(m.playerEpisodesTabHeight); XCTAssertNil(m.playerEpisodeCardWidth)
      // tvfix13: the TV's lists, states and chip focus change nothing here.
      XCTAssertNil(m.wallRowThumbSize); XCTAssertFalse(m.focusPaintsChipsWhite); XCTAssertNil(m.wallRowTextWidth); XCTAssertEqual(m.artTopShadeHeight, 0)
      // ux13: only a press picks a segment here.
      XCTAssertNil(m.segmentFocusSettle)
      XCTAssertNil(m.stateSymbolSize); XCTAssertNil(m.stateTextSize)
      XCTAssertEqual(m.stateCircleSize, 64); XCTAssertEqual(m.stateTitleSize, 22); XCTAssertEqual(m.stateTextWidth, 440)
    }
    XCTAssertEqual(PlatformChrome.phone.metrics.screenInset, 16)
    XCTAssertEqual(PlatformChrome.pad.metrics.screenInset, 20)
    XCTAssertEqual(PlatformChrome.mac.metrics.screenInset, 20)
  }

  func testTVUsesTenFootSizes() {
    let m = PlatformChrome.tv.metrics
    XCTAssertEqual(m.wallRowThumbSize, CGSize(width: 288, height: 162)); XCTAssertTrue(m.focusPaintsChipsWhite)
    // A list row of a wall fits the screen: margin, frame, text and «Смотреть» (about 200) inside 1920 - 2 · 80.
    // «Подборки › Все»: four cards and three gaps from margin to margin.
    XCTAssertEqual(CGFloat(m.collectionGridColumns) * (m.collectionGridCardWidth ?? 0) + CGFloat(m.collectionGridColumns - 1) * m.cardSpacing,
                   1920 - 2 * m.screenInset)
    XCTAssertLessThan(m.wallRowThumbSize!.width + 2 * m.wallRowGap + (m.wallRowTextWidth ?? 0) + 200, 1760)
    XCTAssertEqual(m.stateTitleSize, 38); XCTAssertEqual(m.stateTextSize, 28)
    // A switch follows the focus after a rest longer than one deliberate step of the remote (0.3–0.5 s), so walking
    // through a switch to the control beside it (Обзор's kinds to «Фильтры») picks nothing on the way.
    XCTAssertEqual(m.segmentFocusSettle ?? 0, 0.6, accuracy: 0.001)
    // A two-line name on a genre card stays clear of its symbol: 16 + symbol < card - 20 - two lines.
    XCTAssertLessThan(16 + m.tileSymbolSize, (m.tileHeight ?? 0) - 20 - 2 * m.tileTitleSize * 1.2)
    XCTAssertEqual(m.screenInset, 80); XCTAssertEqual(m.posterWidth, 248); XCTAssertEqual(m.continueCardWidth, 430)
    XCTAssertTrue(m.showsHomeHero); XCTAssertEqual(m.homeHeroHeight, 462); XCTAssertEqual(m.homeHeroTitleSize, 76)
    XCTAssertFalse(m.showsPlayerOverlays)
    XCTAssertEqual(m.posterGridMinimum, 248)
    XCTAssertTrue(m.searchStartShowsPopular)
    XCTAssertEqual(m.searchInset, 16); XCTAssertTrue(m.searchKeepsSystemBackdrop)
    XCTAssertFalse(m.offersListLayout)
    XCTAssertEqual(m.chipHeight, 56)
    XCTAssertFalse(m.fadesTypeBarEdge)
    XCTAssertEqual(m.tileHeight, 170); XCTAssertEqual(m.tileWidth, 300)
    XCTAssertEqual(m.collectionCardWidth, 430); XCTAssertEqual(m.collectionCoverSize, CGSize(width: 430, height: 242))
    XCTAssertEqual(m.collectionCardHeight, 320); XCTAssertTrue(m.collectionCaptionBelow)
    XCTAssertNotNil(m.activationQRSize)
    XCTAssertFalse(m.activationOpensLink)
    XCTAssertFalse(m.activationCopiesCode)
    XCTAssertTrue(m.activationCodeMonospaced)
    XCTAssertEqual(m.episodeCardWidth, 420); XCTAssertEqual(m.sectionTitleSize, 38); XCTAssertEqual(m.peopleLabelWidth, 220); XCTAssertEqual(m.episodesPanelTitleSize, 38)
    XCTAssertFalse(m.tabRootShowsTitle); XCTAssertTrue(m.randomInFilterBar); XCTAssertEqual(m.factsScale, 2)
    XCTAssertGreaterThanOrEqual(m.cardFocusRoom, 24); XCTAssertGreaterThan(m.typeBarFadeWidth, 32)
    XCTAssertNotNil(m.settingsAccountWidth); XCTAssertFalse(m.settingsRowsShareCard)
    XCTAssertEqual(m.settingsInset, 0); XCTAssertFalse(m.offersLogExport)
    XCTAssertGreaterThanOrEqual(m.posterBadgeSize, 20)
    XCTAssertTrue(m.seeAllFollowsFocus); XCTAssertTrue(m.liftsArtwork)
    XCTAssertGreaterThanOrEqual(m.posterStackSpacing, 24, "The lifted artwork (×1.1) covers the caption")
    XCTAssertEqual(m.posterMarkHeight, 38); XCTAssertEqual(m.posterMarkInset, 12)
    XCTAssertEqual(m.focusedBackdropMaxLuminance, 0.04); XCTAssertEqual(m.wallTitleSize, 64)
    XCTAssertTrue(m.homeShowsLibraryShelves); XCTAssertTrue(m.discoverSplitsKinds)
    XCTAssertEqual(m.titleColumnWidth, 1000); XCTAssertEqual(m.titleNameSizes, [96, 76, 64]); XCTAssertEqual(m.titlePlotLines, 3); XCTAssertEqual(m.titleHeaderHeight, 790)
    XCTAssertFalse(m.zoomsTitleOpen, "tvOS 27.2 draws the zoom as a plain cross-fade (spec §14)")
    XCTAssertEqual(m.episodeEyebrowSize, 23); XCTAssertEqual(m.episodeTitleSize, 28); XCTAssertEqual(m.episodeMarkSize, 22)
    XCTAssertTrue(m.searchGroupsKinds)
    XCTAssertEqual(m.playerEpisodesTabHeight, 380); XCTAssertEqual(m.playerEpisodeCardWidth, 340)
  }

  /// Only a TV's player fills the system info card.
  func testPlayerFillsInfoCardOnlyOnTV() {
#if os(tvOS)
    XCTAssertTrue(PlatformChrome.playerFillsInfoCard)
#else
    XCTAssertFalse(PlatformChrome.playerFillsInfoCard)
#endif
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
