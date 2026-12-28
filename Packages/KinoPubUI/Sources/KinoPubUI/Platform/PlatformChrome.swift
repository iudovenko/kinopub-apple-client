//
//  PlatformChrome.swift
//  KinoPubUI
//
//  Which kind of screen the shared views are drawn on, and the sizes that follow from it (docs/specs/tvos.md §3).
//  Screens read `\.chromeMetrics` instead of asking which platform they run on. Phone and pad look like the Apple TV
//  app on an iPhone, a TV gets the 10-foot sizes, a Mac keeps its own.
//

import SwiftUI

public enum PlatformChrome: Sendable, Hashable {
  case phone, pad, mac, tv

  /// A TV and a Mac are what they are; on iOS the width class decides (an unfolded foldable or a Slide Over window
  /// follow their width, not the device).
  public static func resolved(sizeClass: UserInterfaceSizeClass?) -> PlatformChrome {
#if os(tvOS)
    .tv
#elseif os(macOS)
    .mac
#else
    sizeClass == .compact ? .phone : .pad
#endif
  }

  /// What a view gets before a root sets the chrome (sheets, previews).
  public static var platformDefault: PlatformChrome {
#if os(tvOS)
    .tv
#elseif os(macOS)
    .mac
#else
    .phone
#endif
  }

  public var metrics: ChromeMetrics { ChromeMetrics(self) }

  /// Titles can be saved for offline viewing. Not on a TV (docs/specs/tvos.md §1.9): its storage is a cache the
  /// system may purge.
  public static var supportsDownloads: Bool {
#if os(tvOS)
    false
#else
    true
#endif
  }

  /// The system player has a card about the title (plot, genres, poster) under the video.
  public static var playerShowsInfoCard: Bool {
#if os(tvOS)
    true
#else
    false
#endif
  }
}

/// Sizes of the shared screens per chrome.
public struct ChromeMetrics: Sendable, Equatable {
  /// Left and right margin of a screen's content.
  public let screenInset: CGFloat
  /// Top and bottom padding of Home's feed.
  public let screenVerticalInset: CGFloat
  /// Home's feed runs under the horizontal safe area (a TV's overscan margin) and keeps its own inset.
  public let fullBleedFeed: Bool
  /// Home's blurred backdrop behind the feed.
  public let showsHomeHaze: Bool
  /// A big title on top of Home.
  public let showsHomeHero: Bool
  /// Home's hero on a TV: its height (the art runs higher, under the tabs) and title size. As in the Apple TV app
  /// the art takes most of the screen, and the next row peeks from under it.
  public let homeHeroHeight: CGFloat
  public let homeHeroTitleSize: CGFloat
  /// Home holds only one's own titles (being watched, new episodes, the library), no picks of the service.
  public let homeHoldsOwnTitles: Bool
  /// Between Home's shelves.
  public let shelfSpacing: CGFloat
  /// Between cards in a shelf.
  public let cardSpacing: CGFloat
  public let shelfTitleSize: CGFloat
  public let seeAllSize: CGFloat
  public let posterWidth: CGFloat
  public let posterCornerRadius: CGFloat
  /// The focused card's artwork lifts by itself, its caption staying below (a TV): everything drawn over the poster
  /// is then part of it, or it would be left behind.
  public let liftsArtwork: Bool
  /// Between the poster and its caption; on a TV the focused poster grows into this gap.
  public let posterStackSpacing: CGFloat
  public let posterTitleSize: CGFloat
  public let posterSubtitleSize: CGFloat
  /// Ratings badge on a poster: the full line, the tighter fallback, its height.
  public let posterBadgeSize: CGFloat
  public let posterBadgeCompactSize: CGFloat
  public let posterBadgeHeight: CGFloat
  /// «4K» and ✓ in the poster's corners: their height and margin (nil: the small touch-screen marks).
  public let posterMarkHeight: CGFloat?
  public let posterMarkInset: CGFloat
  /// «Продолжить» cards in one row of this width; nil keeps the phone strip / iPad grid.
  public let continueCardWidth: CGFloat?
  /// Padding of the caption inside a «Продолжить» card.
  public let continueCaptionInset: CGFloat
  /// Title of a regular «Продолжить» card; nil keeps `.headline`.
  public let continueTitleSize: CGFloat?
  public let continueCaptionSize: CGFloat
  /// Kinopoisk and IMDb on a «Продолжить» card, after where you are.
  public let continueShowsRatings: Bool
  /// The start is covered until Home's banner is there: a TV first opens its tab menu over the page, and there
  /// is no way to start with the menu folded.
  public let coversStart: Bool
  /// Title page: side margin, widest column, and whether a full-screen header (art, big title) replaces the card.
  public let titleInset: CGFloat
  public let titleMaxWidth: CGFloat
  public let showsTitleHero: Bool
  /// The player draws its own buttons and cards over the video. A TV leaves it all to the system transport bar.
  public let showsPlayerOverlays: Bool
  /// Poster grids (search results, catalogs, bookmarks): smallest column and the gaps. nil keeps the phone / iPad
  /// grid (three across / 180 pt columns).
  public let posterGridMinimum: CGFloat?
  public let posterGridSpacing: CGFloat?
  public let posterGridRowSpacing: CGFloat?
  public let offersListLayout: Bool
  /// Text of the recent-query chips; nil: `.subheadline`.
  public let chipTextSize: CGFloat?
  /// Kind segments, «Фильтры» and filter chips: height and side padding (nil: the touch sizes), room above and
  /// below for the focus lift, and whether the kind bar fades at its trailing edge.
  public let chipHeight: CGFloat?
  public let chipPadding: CGFloat?
  public let chipFocusRoom: CGFloat
  public let fadesTypeBarEdge: Bool
  /// «Обзор» as two feeds, movies and series, each under full-screen banners (otherwise one feed for
  /// everything, the kinds as catalogs).
  public let discoverSplitsKinds: Bool
  /// Genre tiles: coloured cards of this height, in one row at this width (nil: quiet tiles 44 / 48 tall, 10 apart, in
  /// a grid). Collections on Обзор: the cover with the name under it, this wide (nil: a third of the width, the name
  /// beside a small cover).
  public let tileHeight: CGFloat?
  public let tileSpacing: CGFloat?
  public let collectionCardWidth: CGFloat?
  public let tileWidth: CGFloat?
  /// The title page's episodes: one row of 16:9 cards this wide (nil: the rows list, two to a line on an iPad).
  public let episodeCardWidth: CGFloat?
  /// Section titles on the title page («Серии», «В ролях»; nil: `.title2` heavy).
  public let sectionTitleSize: CGFloat?
  /// The «Режиссёр» / «В ролях» column (nil: 96, scaled with the text).
  public let peopleLabelWidth: CGFloat?
  /// The show's name in the player's one-line episodes header.
  public let episodesPanelTitleSize: CGFloat
  /// A tab's root shows its title (a TV names the tab in the tab bar already, and its title would be grey).
  public let tabRootShowsTitle: Bool
  /// Обзор's «Случайный» sits in the kinds bar beside «Фильтры» instead of the toolbar.
  public let randomInFilterBar: Bool
  /// The title's facts card (running time, genre, voiceovers…): its 12 / 14 pt text, spacing and corners times this.
  public let factsScale: CGFloat
  /// Activation (sign-in) screen: sizes, a monospaced code, a QR code of the link (nil: none), and whether the
  /// screen offers to open the link here (a TV cannot: it shows the address, the QR, a countdown and a new code).
  public let activationTitleSize: CGFloat
  public let activationTextSize: CGFloat
  public let activationCodeSize: CGFloat
  public let activationCodeHeight: CGFloat
  public let activationCodeMonospaced: Bool
  public let activationSpacing: CGFloat
  public let activationInset: CGFloat
  public let activationQRSize: CGFloat?
  public let activationOpensLink: Bool
  /// «Скопировать» under the activation code (no pasteboard on a TV).
  public let activationCopiesCode: Bool
  /// Room above a horizontal row of cards for the focused card's lift (a TV's focus grows the card over the shelf
  /// title otherwise).
  public let cardFocusRoom: CGFloat
  /// Width of the kind bar's fade at its trailing edge, over the chips that scroll on under «Фильтры».
  public let typeBarFadeWidth: CGFloat
  /// Settings / profile columns: the widest they grow and their side inset (nil: the screen inset).
  public let settingsMaxWidth: CGFloat
  public let settingsInset: CGFloat?
  /// The library as in the Apple TV app: the folder's name in this size on top with the count under it, over the art
  /// of the focused title (nil: folder segments and a line with the order, on a plain background).
  public let libraryTitleSize: CGFloat?
  /// Profile as the system Settings of a TV: the account in a column this wide on the left, one column of rows on the
  /// right (nil: the account on top, the groups under it).
  public let settingsAccountWidth: CGFloat?
  /// Rows of a settings group share one card with hairlines; without it (a TV) every row is a platter of its own.
  public let settingsRowsShareCard: Bool
  /// «Отправить логи» (a share sheet; a TV has none).
  public let offersLogExport: Bool
  /// The search answers by kind, movies and series apart, on big posters.
  public let searchSplitsKinds: Bool
  /// Side margin of the search tab's own content (nil: the screen's). A TV's results share the screen with the
  /// system keyboard, which has margins of its own.
  public let searchInset: CGFloat?
  /// A setting puts the tabs in a bar at the top centre instead of the sidebar.
  public let offersTabsOnTop: Bool
  /// Profile has switches for the player's rarer buttons (a TV shows every one of them in its bar).
  public let offersPlayerButtons: Bool
  /// The filter's sheet on a TV: the system's own is so narrow that the rows touch its edges.
  public let filterSheetSize: CGSize?
  /// The lists of the filter (genres, years, scores) open inside its sheet, as in a TV's Settings, and Back closes
  /// them (otherwise menus, and sheets on top with «Готово»).
  public let pushesFilterLists: Bool
  /// Empty and error states: their text and icon times this.
  public let stateScale: CGFloat
  /// The profile tab is called «Настройки».
  public let profileIsSettings: Bool
  /// A remote moves the focus over the screen (a TV): banners turn with it and cards light up under it. Otherwise a
  /// finger or a pointer does.
  public let isFocusDriven: Bool
  /// iPhone and iPad, as in the Apple TV app: a page starts with its art from the very top of the screen, under the
  /// status bar, dissolving into its own colours; the page's big title lies on the art.
  public let showsArtHeaders: Bool
  /// A title opens out of its card and folds back into it (an iPhone and an iPad).
  public let opensWithZoom: Bool
  /// Posters are drawn from the big file: the medium one is softer than a phone's screen at this size.
  public let usesBigPosters: Bool
  /// The title on a page's art (bookmarks, a genre, a collection, history…).
  public let pageTitleSize: CGFloat
  /// Banners: text and buttons in the middle (a phone) or at the leading edge; sizes of the text under the title,
  /// of the buttons and of the page dots; the widest the text grows; room under it.
  public let heroIsCentered: Bool
  public let heroTextSize: CGFloat
  public let heroTextWidth: CGFloat
  public let heroSpacing: CGFloat
  public let heroBottomInset: CGFloat
  public let heroPillTextSize: CGFloat
  public let heroPillHeight: CGFloat
  public let heroPillPadding: CGFloat
  public let heroDotSize: CGFloat
  /// 16:9 cards (episodes, history, collections, channels): the name, the line beside it, the marks on the picture.
  public let cardTitleSize: CGFloat
  public let cardTextSize: CGFloat
  public let cardMarkSize: CGFloat
  /// The symbol a coloured genre card carries.
  public let tileSymbolSize: CGFloat
  /// Posters across a phone's grid.
  public let posterGridColumns: Int
  /// Smallest 16:9 card in a wall of them (nil: rows).
  public let wideGridMinimum: CGFloat?

  /// The height of art that starts at the top of a `page` this big: most of a screen for a banner or a title, about
  /// half for a list's header (`share` of it). Never so tall that a wide frame would show only a sliver.
  public func artHeight(on page: CGSize, share: CGFloat = 1) -> CGFloat {
    guard page.width > 0, page.height > 0 else { return 560 * share }
    let full = heroIsCentered ? min(page.height * 0.74, page.width * 1.62) : min(page.height * 0.74, page.width * 0.82)
    return (full * share).rounded()
  }

  public init(_ chrome: PlatformChrome) {
    switch chrome {
    case .tv:
      screenInset = 80; screenVerticalInset = 60; fullBleedFeed = true; showsHomeHaze = false; showsHomeHero = true
      homeHeroHeight = 740; homeHeroTitleSize = 76; homeHoldsOwnTitles = true
      shelfSpacing = 50; cardSpacing = 40; shelfTitleSize = 32; seeAllSize = 24
      liftsArtwork = true; posterWidth = 248; posterCornerRadius = 16; posterStackSpacing = 26; posterTitleSize = 22; posterSubtitleSize = 19
      posterBadgeSize = 20; posterBadgeCompactSize = 18; posterBadgeHeight = 32
      posterMarkHeight = 38; posterMarkInset = 12
      continueCardWidth = 430; continueCaptionInset = 24; continueTitleSize = 26; continueCaptionSize = 20
      continueShowsRatings = false; coversStart = true
      titleInset = 80; titleMaxWidth = .infinity; showsTitleHero = true; showsPlayerOverlays = false
      posterGridMinimum = 248; posterGridSpacing = 40; posterGridRowSpacing = 50
      offersListLayout = false; chipTextSize = 26
      searchSplitsKinds = true; searchInset = 40; offersTabsOnTop = true; offersPlayerButtons = true
      chipHeight = 56; chipPadding = 24; chipFocusRoom = 14; fadesTypeBarEdge = false; discoverSplitsKinds = true
      tileHeight = 170; tileWidth = 300; tileSpacing = 40; collectionCardWidth = 430
      filterSheetSize = CGSize(width: 1100, height: 880)
      pushesFilterLists = true; stateScale = 1.6; profileIsSettings = true
      episodeCardWidth = 460; sectionTitleSize = 38; peopleLabelWidth = 220; episodesPanelTitleSize = 38
      tabRootShowsTitle = false; randomInFilterBar = true; factsScale = 2
      activationTitleSize = 48; activationTextSize = 29; activationCodeSize = 110; activationCodeHeight = 130
      activationCodeMonospaced = true; activationSpacing = 50; activationInset = 80; activationQRSize = 380
      activationOpensLink = false; activationCopiesCode = false
      cardFocusRoom = 30; typeBarFadeWidth = 120; settingsMaxWidth = 1760; settingsInset = 0; offersLogExport = false
      libraryTitleSize = 64; settingsAccountWidth = 620; settingsRowsShareCard = false
      isFocusDriven = true; showsArtHeaders = false; opensWithZoom = false; usesBigPosters = false; pageTitleSize = 64
      heroIsCentered = false; heroTextSize = 24; heroTextWidth = 900; heroSpacing = 24; heroBottomInset = 48
      heroPillTextSize = 29; heroPillHeight = 66; heroPillPadding = 36; heroDotSize = 10
      cardTitleSize = 26; cardTextSize = 20; cardMarkSize = 21; tileSymbolSize = 76
      posterGridColumns = 3; wideGridMinimum = 400
    case .phone, .pad:
      let isPhone = chrome == .phone
      screenInset = isPhone ? 16 : 24; screenVerticalInset = 0; fullBleedFeed = false; showsHomeHaze = false
      showsHomeHero = true; homeHeroHeight = 0; homeHeroTitleSize = isPhone ? 36 : 54; homeHoldsOwnTitles = true
      shelfSpacing = isPhone ? 14 : 20; cardSpacing = isPhone ? 12 : 16; shelfTitleSize = isPhone ? 22 : 24; seeAllSize = 15
      liftsArtwork = false; posterWidth = isPhone ? 150 : 176; posterCornerRadius = 14; posterStackSpacing = 7
      posterTitleSize = 15; posterSubtitleSize = 13
      posterBadgeSize = 11; posterBadgeCompactSize = 10; posterBadgeHeight = 20
      posterMarkHeight = nil; posterMarkInset = 6
      continueCardWidth = isPhone ? 300 : 350; continueCaptionInset = 16; continueTitleSize = 18
      continueCaptionSize = 14; continueShowsRatings = false; coversStart = true
      titleInset = isPhone ? 20 : 32; titleMaxWidth = 1400; showsTitleHero = false; showsPlayerOverlays = true
      posterGridMinimum = nil; posterGridSpacing = nil; posterGridRowSpacing = nil
      offersListLayout = true; chipTextSize = nil
      searchSplitsKinds = false; searchInset = nil; offersTabsOnTop = false; offersPlayerButtons = false
      chipHeight = nil; chipPadding = nil; chipFocusRoom = 0; fadesTypeBarEdge = true; discoverSplitsKinds = true
      tileHeight = isPhone ? 104 : 124; tileWidth = isPhone ? 176 : 220; tileSpacing = isPhone ? 12 : 16
      collectionCardWidth = isPhone ? 300 : 350
      filterSheetSize = nil
      pushesFilterLists = false; stateScale = 1; profileIsSettings = false
      episodeCardWidth = isPhone ? 290 : 330; sectionTitleSize = isPhone ? 22 : 24; peopleLabelWidth = nil
      episodesPanelTitleSize = 20
      tabRootShowsTitle = true; randomInFilterBar = false; factsScale = 1
      activationTitleSize = isPhone ? 30 : 36; activationTextSize = 17; activationCodeSize = isPhone ? 48 : 56
      activationCodeHeight = isPhone ? 56 : 64
      activationCodeMonospaced = true; activationSpacing = 28; activationInset = 24; activationQRSize = nil
      activationOpensLink = true; activationCopiesCode = true
      cardFocusRoom = 0; typeBarFadeWidth = 32; settingsMaxWidth = isPhone ? 1100 : 760; settingsInset = nil; offersLogExport = true
      libraryTitleSize = nil; settingsAccountWidth = nil; settingsRowsShareCard = true
      isFocusDriven = false; showsArtHeaders = true; opensWithZoom = true; usesBigPosters = true
      pageTitleSize = isPhone ? 36 : 50
      heroIsCentered = isPhone; heroTextSize = isPhone ? 15 : 18; heroTextWidth = isPhone ? .infinity : 560
      heroSpacing = isPhone ? 16 : 20; heroBottomInset = isPhone ? 34 : 44
      heroPillTextSize = 17; heroPillHeight = 50; heroPillPadding = 26; heroDotSize = 7
      cardTitleSize = isPhone ? 16 : 17; cardTextSize = 13; cardMarkSize = 13; tileSymbolSize = 48
      posterGridColumns = 2; wideGridMinimum = isPhone ? 300 : 320
    case .mac:
      screenInset = 20; screenVerticalInset = 8; fullBleedFeed = false; showsHomeHaze = true
      showsHomeHero = false; homeHeroHeight = 0; homeHeroTitleSize = 0; homeHoldsOwnTitles = false
      shelfSpacing = 8; cardSpacing = 14; shelfTitleSize = 20; seeAllSize = 15
      liftsArtwork = false; posterWidth = 132; posterCornerRadius = 12; posterStackSpacing = 5; posterTitleSize = 14; posterSubtitleSize = 13
      posterBadgeSize = 11; posterBadgeCompactSize = 10; posterBadgeHeight = 20
      posterMarkHeight = nil; posterMarkInset = 6
      continueCardWidth = nil; continueCaptionInset = 20; continueTitleSize = nil
      continueCaptionSize = 14; continueShowsRatings = true; coversStart = false
      titleInset = 20; titleMaxWidth = 1400; showsTitleHero = false; showsPlayerOverlays = true
      posterGridMinimum = nil; posterGridSpacing = nil; posterGridRowSpacing = nil
      offersListLayout = true; chipTextSize = nil
      searchSplitsKinds = false; searchInset = nil; offersTabsOnTop = false; offersPlayerButtons = false
      chipHeight = nil; chipPadding = nil; chipFocusRoom = 0; fadesTypeBarEdge = true; discoverSplitsKinds = false
      tileHeight = nil; tileWidth = nil; tileSpacing = nil; collectionCardWidth = nil
      filterSheetSize = nil
      pushesFilterLists = false; stateScale = 1; profileIsSettings = false
      episodeCardWidth = nil; sectionTitleSize = nil; peopleLabelWidth = nil; episodesPanelTitleSize = 20
      tabRootShowsTitle = true; randomInFilterBar = false; factsScale = 1
      activationTitleSize = 24; activationTextSize = 16; activationCodeSize = 40; activationCodeHeight = 44
      activationCodeMonospaced = false; activationSpacing = 50; activationInset = 16; activationQRSize = nil
      activationOpensLink = true; activationCopiesCode = true
      cardFocusRoom = 0; typeBarFadeWidth = 32; settingsMaxWidth = 1100; settingsInset = nil; offersLogExport = true
      libraryTitleSize = nil; settingsAccountWidth = nil; settingsRowsShareCard = true
      isFocusDriven = false; showsArtHeaders = false; opensWithZoom = false; usesBigPosters = false; pageTitleSize = 34
      heroIsCentered = false; heroTextSize = 15; heroTextWidth = 560; heroSpacing = 16; heroBottomInset = 40
      heroPillTextSize = 17; heroPillHeight = 50; heroPillPadding = 26; heroDotSize = 7
      cardTitleSize = 16; cardTextSize = 13; cardMarkSize = 13; tileSymbolSize = 44
      posterGridColumns = 3; wideGridMinimum = nil
    }
  }
}

public extension EnvironmentValues {
  @Entry var platformChrome: PlatformChrome = .platformDefault
  var chromeMetrics: ChromeMetrics { platformChrome.metrics }
}

public extension ChromeMetrics {
  /// Progress, checkmarks and picked chips: white where the art leads (an iPhone, an iPad), else the brand's green.
  var markTint: Color { showsArtHeaders ? .white : Color.KinoPub.accent }
  /// The selected tab in the tab bar: the system blue on an iPhone and an iPad.
  var selectedTabTint: Color { showsArtHeaders ? .blue : Color.KinoPub.text }
}
