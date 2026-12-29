# Apple TV 1.3: polish pass (designer review of every screen)

Status: **done on branch polish13, 29.12.2026, waits for the owner's look at the screenshots** (`review/img/13pl2-NN-*.jpg`, with `-before` for every changed screen).
Sources: the owner's note on «Продолжить › Все» («немного странно выглядит выделение и сегодня»), «все скриншоты
ui/ux дизайнеру на ревью и делай правки», [tvos-1.3.md](tvos-1.3.md) (§1, §7, §12a), the audit of rc13 and the
13tf before / after shots. CLAUDE.md rules win.

How it was reviewed: every TV screen and focus state driven with the remote on the simulator (offline fixtures, real
CDN art: `-seedFixtures YES -simulateHTTPStatus 500 -readOnlyAccount YES -fixtureCatalog YES -mainRecoKind all`),
~80 screenshots before and after. Each screen was also held against its earlier versions (13tf-*-before = rc13 before
the TV batch, the rc13 audit shots, 13b* / 13pt* / 13rd*) and the better one kept. No Apple TV hardware: everything
below is verified on tvOS simulators only.

## The list row («Продолжить › Все», «Новые серии › Все»)

What the owner saw: every row on a dark plate even at rest; the focused row a grey slab with the frame lifting past
the slab's left edge; «сегодня» alone at the far right of the text; «Смотреть» outside the slab, so a row read as
two pieces.

Decision (`WallListRow`, shared by both lists):

- **Nothing behind a row**, at rest or in focus. Rows are separated by air (`wallRowSpacing` 20 → 36), as the
  Apple TV app separates its lockups.
- **Focus is the frame's lift** (the same `artworkLift` as every card on the TV) plus the row's text brightening:
  the title to full white, the grey lines to white. No slab: the lift is the one focus language of the app.
- **One unit:** the row's two buttons share one focus state (`@FocusState` in the row), so while «Смотреть» has the
  focus the row's text stays bright, and «Смотреть» turns into the white chip. The text column has a fixed width
  (`wallRowTextWidth` 800), so «Смотреть» stands in one column right after the text, not at the screen's far end.
- **The date joins the first line:** «Сезон 2, серия 4 · осталось 24 мин · сегодня  КП 8,0  IMDb 8,5». The page's
  subtitle already says «по дате просмотра», so the date reads as when you watched it.
- The frame stays on the 80 pt margin, aligned with the big title; its ×1.1 lift grows past it as every card does.
- Routes unchanged: Down / Up row to row in either column, Right to «Смотреть», Left back, Up from the first row to the
  kind switch. Identifiers unchanged (`continue.row`, `continue.row.play`, `newEpisodesList.card`,
  `newEpisodesList.play`).

Considered and not taken: a faint halo spanning the row in focus (any plate brings the slab back); «Смотреть» under
the text (it breaks Down: the button would sit inside the row's frame); the earlier grid of «Продолжить» cards
(13tf-04-before) — calmer, but the owner chose the list on 28.12.

## Findings

Better = which version of the screen is kept after comparing with its earlier shots.

| # | Screen | Issue | Fix | Better | Status |
|---|---|---|---|---|---|
| 1 | «Продолжить › Все» | plates at rest, grey slab in focus, lift past the slab, lone «сегодня», «Смотреть» outside | the row above | current (redone); grid 13tf-04-before was the owner's rejected option | fixed |
| 2 | «Новые серии › Все» | same row | same row | current | fixed |
| 3 | «Новые серии › Все» | a lone «Раньше» over the whole list when every show falls in one group | a group's name only when there are two | current | fixed |
| 4 | Title page (series, movie) | «▶ Продолжить» white at rest: with the focus on a season, an episode or «Случайная серия» two white things on screen | white only in focus, the same clear glass as the buttons beside it at rest (`primaryWhiteOnlyInFocus`, TV header only) | current; 13b4 / 13fx had the same white-at-rest button | fixed |
| 5 | Title page | ↺ and trailer a 70 pt system circle beside the 91 × 68 bookmarks capsule | one glass capsule for all three | current | fixed |
| 6 | Home hero, Обзор banners, title page | bright art (the «AMAZON ORIGINAL» letters) sticking out around the tab bar's glass | a shade along the top of the art under the tab bar (`artTopShadeHeight` 240, `UnderTabsShade`), anchored to the screen's top in the banners that reach up under the tabs; on the title page, whose art starts at the screen's top, full down to the bar's bottom edge (`UnderTabsShade.tabBarBand` 120) — round 2 still showed «A … L» beside the bar, so the band is black 0.92 (0.8 left black letters readable on a white wall) | current | fixed |
| 7 | Фильтры (Обзор) | the focused value pill («Любой») white on white; three row heights; rows at 160 pt, not on the 80 grid | rows as the TV's Settings (`settingsRowButtonStyle`): one platter each, white with dark text in focus, value + ⌃⌄ opening a menu; the page on the 80 margin; «Сбросить фильтр» grey while there is nothing to reset | current; 13tf-16-before was an iOS form in a sheet | fixed |
| 8 | Home «Вам может понравиться» | the focused kind chip a dark capsule with dark text (its opaque fill hid the focus's white) | translucent fills, as every other TV chip | current | fixed |
| 9 | Home «Вам может понравиться» | «Все Фильмы Сериалы» right against «Все ›»: two «Все» side by side | on a TV the shelf's switch stands beside its name; «Все ›» stays at the far end | current | fixed |
| 10 | «Подборки › Все» | 430 pt cards in three columns with 170 pt between them | four 410 pt cards from margin to margin, the shelf's 40 pt gap (`collectionGridColumns` / `collectionGridCardWidth`) | current | fixed |
| 11 | «Подборки» covers | single picture vs fan | the fan (owner's pick, merged from cover13) | fan | merged |
| 12 | «Жанры › Все» | 60 pt between tiles across, 40 down | fixed-size cells, 40 both ways | current | fixed |
| 13 | Профиль | the rows cut with a hard edge right under the fixed «История просмотров» (half a line of the TVmaze note hanging there) | the list dissolves over 64 pt under it, clear for the first 32 pt (round 2 still showed the note's line dimmed) (and starts 64 pt lower, so a focused row never sits in the fade) | current | fixed |
| 13a | Библиотека | a first-row poster's lift grew right into the folders' bar (17 pt between them) | `cardFocusRoom` above the grid, as on every shelf | current | fixed |
| 14 | Каталог типа (ТВ-шоу) | the name 56 pt with the sort under it, unlike the walls (64 pt, controls at the far end) | — | — | open: the catalog's header is shared with Обзор's kinds bar and filters; a redo is bigger than a polish |
| 15 | Серии on a title page | Right to the end of a long row scrolls the first card to 40 pt, off the 80 column | — | — | open: the system's focus scrolling; a scroll target layout would change every episode row |
| 16 | Библиотека | Down from column 4 into a shorter last row does nothing | — | — | open: the grid is one `LazyVGrid`; no clean focus section shape for «the last item» without splitting the grid |
| 17 | Описание (sheet) | on very bright art (Офис) the system sheet's glass is light under white text | — | — | open: the system sheet; acceptable contrast on real art |
| 19 | Home (perf) | the backdrop's memory: +133 MB on the «Продолжить» shelf, +36 MB on the hero (simulator) | — | — | open: not explained by a 192 × 108 image; check the decode size and the `CIContext`'s lifetime on a device |
| 20 | Профиль › «Выйти из аккаунта» (system dialog) | the focused «Отмена» is a blank white pill: its label takes the screen's white tint (`.tint(Color.KinoPub.text)` from the tab view), white on the white focus | the dialog takes the system tint on TV (`systemDialogTint()` in PlatformAdapters), the screen keeps its white tint; the same for «Очистить журнал» and Search's «Ничего не нашлось». `testProfileRowsWalkDownAndQualityMenuOpens` opens the dialog, checks «Отмена» is focused and closes it with «Назад» | fixed after round 3 |
| 18 | Home, Обзор, walls, Поиск, История, persons, collections | checked: focus, 80 grid, type scale, truncation, Russian copy | — | current | OK |

## Rounds

Each round is a full capture of every TV screen and focus state (89 shots from a throwaway XCUITest driver, tvOS
simulator) and a review of all of them, not only the screens just changed.

| Round | Found | Fixed |
|---|---|---|
| 1 (before, rc13 + cover13) | #1–#17: list-row plates and the date in its own column, the filter page as a phone form, the title page's white primary button at rest, art letters around the tab bar, the reco chip's opaque fill, the lone «Новые серии» section header, the grids' gaps (Подборки, Жанры), Профиль's hard edge, Библиотека's lift into the folders' bar | everything marked fixed in the table (commits 0529ef2 … 5e3a4e0) |
| 2 | #6 still showed «A … L» beside the tab bar on the title page (0.8 black leaves black letters readable on a white wall); #13 still showed the TVmaze note's last line, dimmed, under «История просмотров»; the backdrop's measuring switch shipped in release builds | the title page's shade is full down to the bar, the band is 0.92; the Профиль fade is clear for its first 32 pt of 64; `-noFocusedBackdrop` is DEBUG only (c551887, f57731c, fe0c30e) |
| 3 (final) | nothing new from this pass: every screen as in round 2 or better. Older than this pass: #20 (logout dialog's «Отмена»), fixed afterwards. Also left: #14–#17 and #19 | — |

The driver's two «Вам может понравиться» chip shots land on the first card, not the chip. The chip's focus was
checked in round 1's shots, and `testRecommendationsListIsWallAndUpReachesKind` covers the way up to it.

## Performance (simulator, indicative only)

There is no Apple TV hardware, so these are tvOS simulator numbers on a Mac and only indicative. They come from a
throwaway XCUITest: `measure` with `XCTClockMetric`, `XCTCPUMetric` and `XCTMemoryMetric`, 5 iterations each, with
the remote moving the focus 10 steps per iteration. The "off" variants:

- Home: `-noFocusedBackdrop YES` (a DEBUG-only launch argument committed with this pass).
- Fan covers: a local build with the blur radius set to 0 (not committed).

Instruments' Animation Hitches refuses the simulator («Hitches is not supported on this platform»).
`scrollingAndDecelerationMetric` measures nothing for remote focus moves, so it was not used.

| Where | Variant | CPU time / iteration | Instructions (M) | Memory (MB, absolute) |
|---|---|---|---|---|
| Home, «Продолжить» shelf, Right ×5 / Left ×5 | backdrop on | 0.747 s ±6 % | 2 735 | 419 |
| | backdrop off | 0.673 s ±10 % | 2 537 | 286 |
| Home hero, page turns Right ×4 / Left ×4 | backdrop on | 0.491 s ±10 % | 1 350 | 298 |
| | backdrop off | 0.422 s ±7 % | 1 262 | 262 |
| Обзор «Подборки» shelf, Right ×4 / Left ×4 | fan, blur 18 | 0.531 s ±10 % | 2 157 | 442 |
| | fan, no blur | 0.488 s ±8 % | 2 202 | 447 |

Reading:

- **The focused-art backdrop** costs about 7–8 % more instructions and 10–16 % more CPU time while the focus moves.
  - The backdrop is blurred once per title, on a 192 × 108 copy off the main thread.
  - During a cross-fade it is two plain images, with no live blur per frame.
  - Memory is 36 MB higher on the hero and 133 MB higher on the «Продолжить» shelf. That is measured but not
    explained: a 192 × 108 backdrop should cost far less. Open item #19 is to check the decode size and the
    `CIContext`'s lifetime on a device.
  - It stays as the owner decided in §1: only Home, only big cards.
  - If a real Apple TV stutters, the first thing to cut is `-noFocusedBackdrop`'s path (one line in `MainView`).
- **The fan's blurred picture** shows no measurable cost: the instructions and memory are the same within noise, and
  the CPU time difference is inside the runs' spread. SwiftUI renders the blur once into the card's layer; the lift is
  a transform. The fan stays.
- **This pass adds no dynamic or translucent background.**
  - The list rows lost their plates.
  - The top shade is a static gradient.
  - The title page's primary button at rest became the same clear glass as the three buttons beside it: one more
    glass capsule where the system bordered circle already drew a material.

## Sizes (ChromeMetrics)

| Field | TV | Phone / iPad / Mac |
|---|---|---|
| `wallRowSpacing` | 20 → 36 | 10 (unchanged) |
| `wallRowGap` (new) | 32 | 12 (unused) |
| `wallRowTextWidth` (new) | 800 | nil |
| `artTopShadeHeight` (new) | 240 | 0 |
| `collectionGridColumns` / `collectionGridCardWidth` (new) | 4 / 410 | 1 / nil (unused) |

iPhone, iPad, Mac and Duo do not change: every new field is neutral there (`ChromeMetricsTests`), the title page's
primary keeps its white glass outside the TV header, the filter sheet keeps its form, and `ShelfHeader` keeps the
accessory at the far end.
