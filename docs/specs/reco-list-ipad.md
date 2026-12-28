# «Вам может понравиться › Все» on an iPad (1.3)

The owner on a real iPad 10th gen, landscape: «На айпад 4 коряво как-то». What was wrong:

- **The switch.** `RecommendationsListView` used a system `Picker(.segmented)`: it fills the width it gets, so on a
  landscape iPad it was a 1170-pt bar with a third of the screen for the white «Все». Every other page with its own
  switch (Discover shelf «Все ›», Library) uses the app's compact capsule segment.
- **The title.** On iPadOS 26 with the tab bar at the top, a pushed page's inline title sits on its own row under
  the tab bar, and the scroll edge effect covers only the tab bar's row. With nothing pinned under the title, the
  posters scrolled straight under it: the title floated alone over the grid. (It is the same on every pushed page
  with an inline title, «Все ›» of a Discover shelf, «Продолжить › Все», «Жанры»; most of them are too short to
  scroll on a landscape iPad, so it shows on long lists only.)
- **The grid.** Its own adaptive 150-pt columns (seven narrow posters) instead of `PosterGrid` (180 pt, six).
- **A TV** had a plain scroll view with a segmented picker, not the wall the other «Все ›» pages are.

## The page

```
 ‹                  [▤ Главная  Обзор  Библиотека  ◉  ⌕]
                       Вам может понравиться              ← the bar's inline title (system)
 [Все | Фильмы | Сериалы]                                 ← PillSegment, pinned (safeAreaBar)
 ▓▓▓▓▓▓▓▓▓▓▓▓ dark backing under all three rows while scrolling ▓▓▓▓▓▓▓▓▓▓
 ▭▭▭▭  ▭▭▭▭  ▭▭▭▭  ▭▭▭▭  ▭▭▭▭  ▭▭▭▭                         ← PosterGrid, 22 pt rows, 16 pt padding
```

- The switch is `PillSegment` (each segment as wide as its label, the picked one white), pinned under the bar with
  `.safeAreaBar(edge: .top)` as Library pins its segments. The bar carries a dark backing (the page's black at
  92 %) that reaches up under the title and the tab bar: the soft scroll edge effect alone left the title and the
  segment as bare text over bright posters. At rest it is black on black, so the top of the page looks as before.
  `.scrollEdgeEffectStyle(.hard)` was tried for this page: still see-through on an iPad, and on a phone it drew a
  light grey band behind the bar even at rest. The app-wide style stays `.soft`.
- The title stays the system inline one on every size (`.inlineNavigationTitle()`): a large title under the pinned
  bar came out blurred by the edge effect on a phone.
- The grid is `PagedItemsGridView`'s: `PosterGrid.columns`, 22-pt rows, 16-pt padding; on a TV the wall's spacing.
- A TV: `WallPage` — «Вам может понравиться» in big letters, «N тайтлов» under it, the segment at the far end of the
  title row (Up from the first row of posters reaches it); nothing pinned.
- The Mac: the window toolbar names the page, the segment is pinned under it.

## Reuse map

| Piece | Shared | Per platform |
| --- | --- | --- |
| Page shell | `WallPage` (Features/Shared) | `ChromeMetrics.wallTitleSize` picks wall (TV) or plain scroll view |
| Switch | `PillSegment` (Features/Shared), also `ShelfListView`'s «Популярные \| Свежие \| Горячие» | `ChromeMetrics.chipTextSize / chipHeight / chipPadding`, `chipButtonStyle()` |
| Pinned bar | `.safeAreaBar(edge: .top)` + `Color.KinoPub.background` backing | skipped when the page is a wall |
| Grid | `PosterGrid.columns / rowSpacing` | `ChromeMetrics.posterGridMinimum` (TV) |
| Title | `.navigationTitle` + `inlineNavigationTitle()` | `PlatformAdapters` (iOS inline, Mac toolbar) |

Identifiers: `recoList` (page), `recoList.kind` (segment), `recoList.kind.all / .movies / .series`,
`recoList.card`; `shelfList.sort.<raw>` unchanged.

## Tests

- `DesignFixtureTests.testRecommendationsListOnIPadIsCompact` (iPad, landscape): the segment under 40 % of the
  width, its three ids; the title above the segment above the posters; after a slow drag the first row is under the
  bar while the title and the segment stay put near the top.
- `KinoPubTVUITests.testRecommendationsListIsWallAndUpReachesKind`: the wall's name and count, Up from the posters
  lands on the segment.
- The pinned bar on the other pushed pages (the floating title on long lists) is not changed here.
