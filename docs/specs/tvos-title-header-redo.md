# Apple TV title page header, once more (1.3)

The owner's verdict on the header of 9fc22b5 (two columns, name about mid-screen): «дичь». What was wrong:

- Two unrelated columns: the name, facts and buttons on the left, the plot floating on the right at another height,
  with nothing lining them up and a wide gap between them.
- A movie and a series differ: KP / IMDb under the facts for the one, under the plot on the right for the other.
- The plot sat over the brightest part of the art (in the fixtures, right on the generated disc), a caption on a blob.
- «Видео пока нет» was a disabled glass button: grey on grey, it reads as broken, not as information.

## The layout

As the Apple TV app's product page: the art is the hero, the information is one block anchored bottom-left over a
shade, and the first row of the page peeks under it.

```
 ┌───────────────────────────── tabs ─────────────────────────────┐
 │                                                     (art)      │
 │                                                                │
 │  Пацаны                                   96 / 76 heavy, 1 line │
 │  The Boys                                     29 semibold      │
 │  2019 · 2 сезона · Comedy, Action · USA       28 medium        │
 │  КП 8,0  IMDb 8,5  [1080p]                    25 / chips 20    │
 │  Новая серия: среда… · Даты: TVmaze           (series with TVmaze)│
 │  Действие сериала разворачивается в мире,     27, ≤3 lines,    │
 │  где существуют супергерои…                   `titleColumnWidth`│
 │  [▶ Продолжить · С2 · Э4] (↺) (🔖) (▶︎▭)                          │
 │  ━━━━━━━━──────  «Чужие берега» · осталось 24 мин               │
 │                                                                │
 │  Серии  [Сезон 1] [Сезон 2]            …   Случайная серия  ⋯  │
 │  ▭▭▭▭  ▭▭▭▭  ▭▭▭▭  ▭▭▭▭                                         │
 └────────────────────────────────────────────────────────────────┘
```

- **One column**, `ChromeMetrics.titleColumnWidth` (TV 1000 pt) wide, from the 80-pt margin: no right column.
  Title, original title, the one facts line (year · runtime or seasons · two genres · country), KP / IMDb with the
  quality chips right under it, TVmaze's release line when there is one, the plot (3 lines; the whole text in the
  sheet as before), the buttons, the progress line. The same for a movie and a series.
- **The name** on one line at 96 pt, else at 76 pt, else in two lines at 64 pt: the tallest case (a long name,
  TVmaze's line, three lines of plot) still stays clear of the tabs.
- **Bottom-anchored** inside `titleHeaderHeight` (790, unchanged), so the block grows upwards and «Серии» /
  «Похожее» with the top of their first row stay where they are now. The art shows above the block (the tabs are
  over it), as in the Apple TV app.
- **Shade** (`TitleStage` only, not `HeroArtFades`, which Home's hero and Обзор share): a left-to-right shade
  stronger than the shared one and a rising one from the bottom, so the column reads over any art. The art still
  dissolves at the bottom into the page's background as before.
- **Focus:** the facts + plot block is one focus section across the width, the buttons another, so Up from any
  button lands on the plot right above them (from the season tabs Up reaches the buttons first), and Down from the plot returns to the
  buttons. Select on the plot opens the full text; its focus look is below.
- **«Видео пока нет»:** not a button any more. In the primary slot a plain caption, clock icon + text, 29 semibold,
  the subtitle grey, as tall as the bookmarks button and on its centre line; not focusable. Identifiers stay:
  `mediaItem.primary` (the slot) and `title.noVideo` (the caption), one element for VoiceOver. The focus starts on
  the bookmarks, as before.
- **Fixture art:** the generated disc is not moved. With the column on the left (x 80…1080 of 1920) the movie's
  disc lands right of the text, the series' above it; the `/wide/` URL also feeds episode stills, Home, Обзор and the
  component snapshots on every platform, so moving it would churn many unrelated references for nothing.

## The plot's focus

The owner on the faint plate behind the focused plot: «подложка выглядит несуразно». It was wider than the text,
stuck out left of the column's edge and lay as a grey slab over the art. Now there is no plate at all; the text itself
shows the focus, as a description on the Apple TV app's product page:

- **At rest** white at 0.72 (was 0.9): a secondary line under the facts, so focus has somewhere to go. Its frame is
  the column's, as before: the left edge on the name's line.
- **Focused** full white and 4 % larger, grown from the leading edge (`scaleEffect(anchor: .leading)`), so the left
  edge stays on the column line and the text grows only to the right (1000 → 1040 pt, still inside the screen). The
  lift is 0.2 s ease-out; with Reduce Motion only the colour changes. The column's shadow stays as it was.
- **No «Ещё ›»**: three lines show most plots whole, the lift already says the text is selectable, and anything
  below the text would push the bottom-anchored column up. Select opens the whole text in the sheet, as before.
- **Focusable only when cut short.** The owner: «и дескрипшен тоже зачем». A plot that fits its three lines has nothing
  more to show, so it is plain text (white 0.72, id `title.plot`) and Up from the buttons goes past it to the tabs.
  Only a plot longer than three lines is the button (`title.plot.more`) with the lift and the sheet. The header
  measures it: the three-line text against the whole text laid out in the same width behind it (hidden); the whole
  one taller means cut short.
- Identifiers and focus routes unchanged (`title.plot.more`, Up from the buttons lands on it, Down goes back).
- TV references `movie`, `series`, `series-schedule` recorded again: the resting plot is dimmer there (the focus is
  on the buttons). No other platform has this header.

## Sizes (ChromeMetrics, TV only)

| Field | Before | After |
|---|---|---|
| `titleAboutWidth` → `titleColumnWidth` | 720 (right column) | 1000 (the one column) |
| `titleHeaderHeight` | 790 | 790 |
| `titleNameSizes` (new) | 96, 2 lines | 96 / 76 on one line, else 64 in two |
| `titlePlotLines` (new) | 4 | 3 |

Phone / iPad / Mac: nil / empty, as before. The other fonts stay those of the TV header file (fixed there before).

## Reuse map

| Piece | Where | Change |
|---|---|---|
| `ChromeMetrics` (`KinoPubUI`) | all platforms | field renamed, TV value 1000; phone / iPad / Mac nil (unchanged) |
| `MediaItemTVHeader` | TV only | one column, ratings for both kinds in one place, 3-line plot |
| `TitleStage` | TV only (`showsTitleHero`) | own shade instead of `HeroArtFades` |
| `MediaItemPrimaryButton` (`MediaItemActions.swift`) | shared | `unavailableIsButton` (set by the TV only) → `unavailableIsCaption`: a plain caption; touch screens keep their capsule |
| `HeroArtFades`, fixture images | shared | none |

No iPad / iPhone / Duo / Mac reference may change; their title-page snapshots run without recording.

## Tests

- `ChromeMetricsTests`: the TV column width.
- TV UI: `testTitleHeaderColumns` → `testTitleHeaderOneColumn`: the plot under the facts in the name's column, above the buttons, Up reaches it;
  `testMovieWithoutVideoHeader` → «Видео пока нет» is not focusable and on the bookmarks' centre line, the plot in
  the name's column (the bookmarks menu's focused element is an unnamed one in its frame, so the test compares
  frames). `testTopShelfShowsContinueAndOpensTitle` waits for the name instead of reading it once (it had failed
  once before this change too, with the right name in the message).
- TV references recorded again: `testMovie`, `testSeries`, `testSeriesSchedule` (the header itself).
