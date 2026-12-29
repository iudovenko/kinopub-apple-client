//
//  PlatformChrome.swift
//  KinoPubUI
//
//  Which kind of screen the shared views are drawn on, and the sizes that follow from it (docs/specs/tvos.md §3).
//  Screens read `\.chromeMetrics` instead of asking which platform they run on. Phone, pad and Mac carry today's
//  values; a TV gets the 10-foot ones.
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

  /// The system player's info card under the video (a TV, Down on the remote) gets the title's plot, facts and poster,
  /// and its buttons «Следующая серия» / «С начала» (docs/specs/tvos-1.3.md §15). iOS keeps the title line only.
  public static var playerFillsInfoCard: Bool {
#if os(tvOS)
    true
#else
    false
#endif
  }

  /// Titles can be saved for offline viewing. Not on a TV (docs/specs/tvos.md §1.9): its storage is a cache the
  /// system may purge.
  public static var supportsDownloads: Bool {
#if os(tvOS)
    false
#else
    true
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
  /// The focused big card's art (the hero's banner, a «Продолжить» card) lies blurred behind Home (a TV), dimmed until
  /// its brightest pixel is at most this relative luminance (and grey text stays readable on it, see `ArtWash`); nil:
  /// no such backdrop. Every other page keeps a calm background.
  public let focusedBackdropMaxLuminance: Double?
  /// A big title on top of Home.
  public let showsHomeHero: Bool
  /// Home's hero on a TV: its height (the art runs higher, under the tabs) and title size. Small enough that the
  /// «Продолжить» row is on screen at launch: one title must not take the whole TV.
  public let homeHeroHeight: CGFloat
  public let homeHeroTitleSize: CGFloat
  /// Home lists the first bookmark folders as shelves under its own (a TV: something of one's own without opening
  /// «Библиотека»).
  public let homeShowsLibraryShelves: Bool
  /// Between Home's shelves.
  public let shelfSpacing: CGFloat
  /// Between cards in a shelf.
  public let cardSpacing: CGFloat
  public let shelfTitleSize: CGFloat
  public let seeAllSize: CGFloat
  /// «Все ›» shows only on the shelf whose cards have the focus (a TV): Down from a shelf then lands on the next
  /// shelf's cards, not on its «Все ›». Elsewhere every shelf shows it.
  public let seeAllFollowsFocus: Bool
  public let posterWidth: CGFloat
  public let posterCornerRadius: CGFloat
  /// The focused card's artwork lifts by itself, its caption staying below (a TV): everything drawn over the poster
  /// is then part of it, or it would be left behind.
  public let liftsArtwork: Bool
  /// Between the poster and its caption; on a TV the focused artwork grows into this gap.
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
  /// Title page: side margin, widest column, and whether a full-screen header (art, big title) replaces the card.
  public let titleInset: CGFloat
  public let titleMaxWidth: CGFloat
  public let showsTitleHero: Bool
  /// The full-screen header: its one column (name, facts, ratings, plot, buttons) this wide at the bottom left, the
  /// header this tall (a TV: «Серии» and the top of its row under it); nil: no such header.
  public let titleColumnWidth: CGFloat?
  public let titleHeaderHeight: CGFloat?
  /// The name in that header: the first size whose one line fits the column, else two lines at the last one; the plot
  /// under it in this many lines (the rest in a sheet). Empty / nil: no such header.
  public let titleNameSizes: [CGFloat]
  public let titlePlotLines: Int?
  /// A title page grows out of the poster that opened it and folds back into it on Back (not with Reduce Motion);
  /// otherwise it is pushed as usual. Off on a TV too for now: on tvOS 27.2 the system zoom draws the same cross-fade as
  /// a plain push (docs/specs/tvos-1.3.md §14, measured on the simulator), so it would only cost focus tracking.
  public let zoomsTitleOpen: Bool
  /// The player draws its own buttons and cards over the video. A TV leaves it all to the system transport bar.
  public let showsPlayerOverlays: Bool
  /// Poster grids (search results, catalogs, bookmarks): smallest column and the gaps. nil keeps the phone / iPad
  /// grid (three across / 180 pt columns).
  public let posterGridMinimum: CGFloat?
  public let posterGridSpacing: CGFloat?
  public let posterGridRowSpacing: CGFloat?
  /// Search tab: «Популярное» under recent queries instead of the genre tiles; kinds, filters and the list layout
  /// on the results (a TV keeps the keyboard and a plain grid of results).
  public let searchStartShowsPopular: Bool
  public let searchOffersRefinements: Bool
  public let offersListLayout: Bool
  /// Search tab: side margin of what is under the field (nil: the screen inset). A TV may put its keyboard in a
  /// column on the left, so the pane is narrow and already inside the overscan margin: only the focus lift needs room
  /// (16 on a TV: a lifted poster grows about 10 pt a side and the pane clips at its edge; 40 put the column at 120).
  public let searchInset: CGFloat?
  /// Search tab: the system draws the backdrop behind the keyboard and the results (a TV), so the screen adds none;
  /// its own fill would be a black rectangle beside the keyboard.
  public let searchKeepsSystemBackdrop: Bool
  /// Text of the recent-query chips; nil: `.subheadline`.
  public let chipTextSize: CGFloat?
  /// Kind segments, «Фильтры» and filter chips: height and side padding (nil: the touch sizes), room above and
  /// below for the focus lift, and whether the kind bar fades at its trailing edge.
  public let chipHeight: CGFloat?
  public let chipPadding: CGFloat?
  public let chipFocusRoom: CGFloat
  /// White is the focus of a chip (a TV): the picked chip is translucent instead (`chipSelection`); elsewhere the
  /// picked chip is white.
  public let focusPaintsChipsWhite: Bool
  public let fadesTypeBarEdge: Bool
  /// The pinned kind bar sits on the screen's background (a TV has no glass bar behind it, so content would show
  /// through under the chips).
  public let opaqueTypeBar: Bool
  /// Search results split by kind: «Всё · Сериалы 3 · Фильмы 12 · Другое 2» chips, a section per kind under «Всё» (a TV,
  /// docs/specs/tvos-1.3.md §11). Elsewhere one grid of everything found.
  public let searchGroupsKinds: Bool
  /// Обзор as «Фильмы | Сериалы», each a feed of its own under full-screen banners of its new titles, the other
  /// kinds as tiles at the end; the kinds scroll with the page (a TV). Elsewhere «Всё» and a catalog per kind.
  public let discoverSplitsKinds: Bool
  /// Genre tiles (nil: 44 / 48 tall, 10 apart) and the collection cards on Обзор (nil: a third of the width, 100 tall,
  /// 112 × 72 cover).
  public let tileHeight: CGFloat?
  public let tileSpacing: CGFloat?
  /// Genre tiles as coloured cards this wide in one row (a TV); nil: the grid of quiet tiles.
  public let tileWidth: CGFloat?
  /// On such a card: the name at the bottom left and the faint symbol at the top right, small enough to stay clear of a
  /// two-line name («Документальные сериалы»).
  public let tileTitleSize: CGFloat
  public let tileSymbolSize: CGFloat
  public let collectionCardWidth: CGFloat?
  public let collectionCardHeight: CGFloat?
  public let collectionCoverSize: CGSize?
  /// A collection card is its 16:9 cover (lifting in focus) with the name and the views under it, as every card of a
  /// TV; elsewhere the cover beside the text on a quiet card. On a TV `collectionCoverSize` is that cover and
  /// `collectionCardHeight` the whole card.
  public let collectionCaptionBelow: Bool
  /// The title page's episodes: one row of 16:9 cards this wide (nil: the rows list, two to a line on an iPad).
  public let episodeCardWidth: CGFloat?
  /// A TV's episode card: «Серия 6» over the name, «▶ осталось 19 мин» on the picture and the «Продолжить» / «Далее»
  /// capsule, in these sizes; nil keeps the touch-screen card (✓ and ↓ badges, the white outline).
  public let episodeEyebrowSize: CGFloat?
  public let episodeTitleSize: CGFloat?
  public let episodeMarkSize: CGFloat?
  /// Section titles on the title page («Серии», «В ролях»; nil: `.title2` heavy).
  public let sectionTitleSize: CGFloat?
  /// The «Режиссёр» / «В ролях» column (nil: 96, scaled with the text).
  public let peopleLabelWidth: CGFloat?
  /// The show's name in the player's one-line episodes header.
  public let episodesPanelTitleSize: CGFloat
  /// The player's «Серии» tab beside the system info card (a TV): its height and the episode cards in it; nil: none.
  public let playerEpisodesTabHeight: CGFloat?
  public let playerEpisodeCardWidth: CGFloat?
  /// A tab's root shows its title (a TV names the tab in the tab bar already, and its title would be grey).
  public let tabRootShowsTitle: Bool
  /// A wall of cards («Все ›» of a shelf, a genre, the history) names itself in letters this big over the grid, its
  /// controls at the far end (a TV); nil: the navigation bar names it.
  public let wallTitleSize: CGFloat?
  /// A TV wall's list («Продолжить › Все», «Новые серии › Все»): a 16:9 frame this big at the start of each row (nil:
  /// the touch screens' own rows), the row's title and text sizes, and the gap between rows.
  public let wallRowThumbSize: CGSize?
  public let wallRowTitleSize: CGFloat
  public let wallRowTextSize: CGFloat
  public let wallRowSpacing: CGFloat
  /// The gap between the frame, the text and «Смотреть» in such a row, and the text column's width (nil: as wide as it
  /// needs), so «Смотреть» stands in one column right after the text, not at the screen's far end.
  public let wallRowGap: CGFloat
  public let wallRowTextWidth: CGFloat?
  /// The shade along the top of full-screen art (banners, a title's page) under the tab bar; 0: none.
  public let artTopShadeHeight: CGFloat
  /// A page's switch (kinds, folders, seasons, the order of a list) picks the option the focus has rested on this many
  /// seconds, as a TV's top tabs do: no press to switch, and sweeping across does not load each option on the way
  /// (`selectsOnFocus`); nil: only a press picks.
  public let segmentFocusSettle: Double?
  /// «Подборки › Все» on a TV: this many cards across, each this wide (4 · 410 + 3 · 40 fills 1760; nil: a shelf's).
  public let collectionGridColumns: Int
  public let collectionGridCardWidth: CGFloat?
  /// A whole-page empty or error state (`MessageStateView`, which `ErrorStateView` becomes too): the symbol in its
  /// circle, the title, the line under it and its widest line (nil: the touch screens' 22 / 64 / 22 / subheadline /
  /// 440 and their two layouts).
  public let stateSymbolSize: CGFloat?
  public let stateCircleSize: CGFloat
  public let stateTitleSize: CGFloat
  public let stateTextSize: CGFloat?
  public let stateTextWidth: CGFloat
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
  /// Profile as the system Settings of a TV: the account in a column this wide on the left, one column of rows on the
  /// right (nil: the account on top, the groups under it).
  public let settingsAccountWidth: CGFloat?
  /// Rows of a settings group share one card with hairlines; without it (a TV) every row is a platter of its own.
  public let settingsRowsShareCard: Bool
  /// «Отправить логи» (a share sheet; a TV has none).
  public let offersLogExport: Bool

  public init(_ chrome: PlatformChrome) {
    switch chrome {
    case .tv:
      screenInset = 80; screenVerticalInset = 60; fullBleedFeed = true; showsHomeHaze = false; showsHomeHero = true
      focusedBackdropMaxLuminance = 0.04; wallTitleSize = 64
      wallRowThumbSize = CGSize(width: 288, height: 162); wallRowTitleSize = 30; wallRowTextSize = 23; wallRowSpacing = 36
      wallRowGap = 32; wallRowTextWidth = 800; artTopShadeHeight = 240; segmentFocusSettle = 0.6
      collectionGridColumns = 4; collectionGridCardWidth = 410
      stateSymbolSize = 40; stateCircleSize = 112; stateTitleSize = 38; stateTextSize = 28; stateTextWidth = 900
      homeHeroHeight = 462; homeHeroTitleSize = 76; homeShowsLibraryShelves = true
      shelfSpacing = 50; cardSpacing = 40; shelfTitleSize = 32; seeAllSize = 24; seeAllFollowsFocus = true
      liftsArtwork = true; posterWidth = 248; posterCornerRadius = 16; posterStackSpacing = 26; posterTitleSize = 22; posterSubtitleSize = 19
      posterBadgeSize = 20; posterBadgeCompactSize = 18; posterBadgeHeight = 32
      posterMarkHeight = 38; posterMarkInset = 12
      continueCardWidth = 430; continueCaptionInset = 24; continueTitleSize = 26; continueCaptionSize = 20
      titleInset = 80; titleMaxWidth = .infinity; showsTitleHero = true; showsPlayerOverlays = false
      titleColumnWidth = 1000; titleHeaderHeight = 790; zoomsTitleOpen = false
      titleNameSizes = [96, 76, 64]; titlePlotLines = 3
      posterGridMinimum = 248; posterGridSpacing = 40; posterGridRowSpacing = 50
      searchStartShowsPopular = true; searchOffersRefinements = false; offersListLayout = false; chipTextSize = 26
      searchInset = 16; searchKeepsSystemBackdrop = true
      chipHeight = 56; chipPadding = 24; chipFocusRoom = 14; focusPaintsChipsWhite = true; fadesTypeBarEdge = false; opaqueTypeBar = true
      discoverSplitsKinds = true; searchGroupsKinds = true
      playerEpisodesTabHeight = 380; playerEpisodeCardWidth = 340
      tileHeight = 170; tileSpacing = 40; tileWidth = 300; tileTitleSize = 28; tileSymbolSize = 56
      collectionCardWidth = 430; collectionCardHeight = 320; collectionCoverSize = CGSize(width: 430, height: 242)
      collectionCaptionBelow = true
      episodeCardWidth = 420; episodeEyebrowSize = 23; episodeTitleSize = 28; episodeMarkSize = 22
      sectionTitleSize = 38; peopleLabelWidth = 220; episodesPanelTitleSize = 38
      tabRootShowsTitle = false; randomInFilterBar = true; factsScale = 2
      activationTitleSize = 48; activationTextSize = 29; activationCodeSize = 110; activationCodeHeight = 130
      activationCodeMonospaced = true; activationSpacing = 50; activationInset = 80; activationQRSize = 380
      activationOpensLink = false; activationCopiesCode = false
      cardFocusRoom = 30; typeBarFadeWidth = 120; settingsMaxWidth = 1760; settingsInset = 0; offersLogExport = false
      settingsAccountWidth = 620; settingsRowsShareCard = false
    case .phone, .pad, .mac:
      screenInset = chrome == .phone ? 16 : 20; screenVerticalInset = 8; fullBleedFeed = false; showsHomeHaze = true
      focusedBackdropMaxLuminance = nil; wallTitleSize = nil
      wallRowThumbSize = nil; wallRowTitleSize = 17; wallRowTextSize = 14; wallRowSpacing = 10
      wallRowGap = 12; wallRowTextWidth = nil; artTopShadeHeight = 0; segmentFocusSettle = nil
      collectionGridColumns = 1; collectionGridCardWidth = nil
      stateSymbolSize = nil; stateCircleSize = 64; stateTitleSize = 22; stateTextSize = nil; stateTextWidth = 440
      showsHomeHero = false; homeHeroHeight = 0; homeHeroTitleSize = 0; homeShowsLibraryShelves = false
      shelfSpacing = 8; cardSpacing = 14; shelfTitleSize = 20; seeAllSize = 15; seeAllFollowsFocus = false
      liftsArtwork = false; posterWidth = 132; posterCornerRadius = 12; posterStackSpacing = 5; posterTitleSize = 14; posterSubtitleSize = 13
      posterBadgeSize = 11; posterBadgeCompactSize = 10; posterBadgeHeight = 20
      posterMarkHeight = nil; posterMarkInset = 6
      continueCardWidth = nil; continueCaptionInset = chrome == .phone ? 16 : 20; continueTitleSize = nil
      continueCaptionSize = 14
      titleInset = 20; titleMaxWidth = 1400; showsTitleHero = false; showsPlayerOverlays = true
      titleColumnWidth = nil; titleHeaderHeight = nil; zoomsTitleOpen = false
      titleNameSizes = []; titlePlotLines = nil
      posterGridMinimum = nil; posterGridSpacing = nil; posterGridRowSpacing = nil
      searchStartShowsPopular = false; searchOffersRefinements = true; offersListLayout = true; chipTextSize = nil
      searchInset = nil; searchKeepsSystemBackdrop = false
      chipHeight = nil; chipPadding = nil; chipFocusRoom = 0; focusPaintsChipsWhite = false; fadesTypeBarEdge = true; opaqueTypeBar = false
      discoverSplitsKinds = false; searchGroupsKinds = false
      playerEpisodesTabHeight = nil; playerEpisodeCardWidth = nil
      tileHeight = nil; tileSpacing = nil; tileWidth = nil; tileTitleSize = 17; tileSymbolSize = 28
      collectionCardWidth = nil; collectionCardHeight = nil; collectionCoverSize = nil; collectionCaptionBelow = false
      episodeCardWidth = nil; episodeEyebrowSize = nil; episodeTitleSize = nil; episodeMarkSize = nil
      sectionTitleSize = nil; peopleLabelWidth = nil; episodesPanelTitleSize = 20
      tabRootShowsTitle = true; randomInFilterBar = false; factsScale = 1
      activationTitleSize = 24; activationTextSize = 16; activationCodeSize = 40; activationCodeHeight = 44
      activationCodeMonospaced = false; activationSpacing = 50; activationInset = 16; activationQRSize = nil
      activationOpensLink = true; activationCopiesCode = true
      cardFocusRoom = 0; typeBarFadeWidth = 32; settingsMaxWidth = 1100; settingsInset = nil; offersLogExport = true
      settingsAccountWidth = nil; settingsRowsShareCard = true
    }
  }
}

public extension EnvironmentValues {
  @Entry var platformChrome: PlatformChrome = .platformDefault
  var chromeMetrics: ChromeMetrics { platformChrome.metrics }
}
