# Apple TV 1.3: UX pass (what the focus does, what a press leads to)

Status: **design, 29.12.2026, branch ux13 (from rc13 @a4e8596); rounds and results at the end.**
Sources: the owner's notes on the polish pass (below, verbatim), [tvos-1.3.md](tvos-1.3.md),
[tvos-1.3-polish.md](tvos-1.3-polish.md). CLAUDE.md rules win. No Apple TV hardware: everything here is verified on
tvOS simulators only.

The owner's notes:

1. «Главная: затемнение под панелью вкладок на яркой картинке - верни как было».
2. «надо поработать над тем что в фокусе и что отображается».
3. «на странице продолжить очевидно что при нажатии на сериал он должен включаться, а не страница его открываться. а
   страница это доп действием, вместо кнопки смотреть например.»
4. «в обзоре фильмы в шапке дублируются со строкой ниже».
5. «всякие фильмы-сериалы табы требуют доп нажатия на кнопку - поработай над UX, чтобы было более очевидно и занимало
   меньше нажатий».

Principles taken from them for every TV screen:

- **A press does the obvious thing for what is focused.** A title you are in the middle of plays; a poster of a title
  you have not started opens its page; a switch's option is picked by looking at it.
- **The secondary action sits beside the primary one**, never behind an extra screen: «О сериале» beside a row that
  plays, as on Home's hero («Продолжить» + «О сериале»). The long press keeps the full list («Открыть страницу»,
  «Выбрать серию», «Убрать»).
- **A switch follows the focus** (kinds, folders, seasons, a list's order), as the system's top tabs: what you look at
  is what you see. It waits 0.6 s of rest: longer than one deliberate step of the remote (0.3–0.5 s), so walking
  through a switch to the control beside it (Обзор's «Фильмы» to «Фильтры», a folder to the order menu, the seasons
  to «Случайная серия») picks nothing on the way, and a sweep loads nothing. A press still picks at once. The content changes in place; the focus stays on the switch. Coming into a switch from outside lands on the
  picked option, so moving up to it never switches anything by accident.
- **A switch does not follow the focus where picking would throw away what the page holds** (Обзор over a catalog
  with filters: there a kind still takes a press).
- Presses are counted with the Siri Remote from where the focus is when the screen opens (or from the tab bar for a
  tab); «Select» is a press of the touch surface / centre.

## Screen by screen

Presses: today → proposed.

| Screen | Today: focus → press → result (presses) | Proposed | Why |
|---|---|---|---|
| Home hero | at launch on «▶ Продолжить · С2 · Э4» → plays (1); Right «О сериале» → page (2) | unchanged; the shade under the tab bar removed (note 1) | already the model for the rest: play first, page second |
| Home «Продолжить» cards | Down → first card → plays (2); long press → «Открыть страницу» | unchanged | a continue card already plays |
| Home «Новые серии» / other poster shelves | poster → page | unchanged | posters stand for titles not started; their page is the right first step. The «Все ›» rows of «Новые серии» play (below) |
| Home «Вам может понравиться» | Up from the left posters skips the capsules (to «Новые серии»); from «Все ›» Left → Left → Select → the shelf filters (5 from a poster) | Up lands on the picked kind → Right: the shelf filters after 0.6 s (2) | note 5 |
| «Продолжить › Все» | first row in focus; Select → the title's page (1), then «Продолжить» on the page → plays (2, plus the page's load); or Right to «▶ Смотреть» → Select (2) | Select on the row → plays where you stopped / the next episode (1); ▶ on the focused frame says so; Right → «ⓘ О сериале / О фильме» → page (2); long press → «Открыть страницу», «Выбрать серию», «Убрать» | note 3: the list exists to get back to a show; the phone's row already plays |
| «Продолжить › Все», switch | Up from the first row → «Все» → Right → «Сериалы» → Select (3) | Up → Right: the list filters after 0.6 s (2) | note 5 |
| «Новые серии › Все» | Select → page (1); Right → «▶ Смотреть» → Select → the next episode (2) | Select → the next episode (1); Right → «ⓘ О сериале» → page (2) | the same row and the same promise as «Продолжить › Все»: these rows are «what to watch next» |
| «Вам может понравиться › Все», «Сейчас смотрят › Все» (sort), genre walls | Up to the switch → Right → Select (3) | Up → Right (2) | note 5; the order and filter menus stay menus (a menu needs a press to open) |
| Обзор, banner + «Новинки» | the banners show the first 5–8 of «Новинки», the shelf right under them starts with the same titles | the shelf leaves out the titles on the banners; a short list keeps at least 4 in the shelf (`BannerPicks`) | note 4 |
| Обзор, kinds | from the tab bar Down → «Фильмы» → Right → «Сериалы» → Select → the series feed (3) | Down → Right: the feed switches after 0.6 s (2). Over a catalog (a kind page from «Ещё разделы», or filters) a kind still takes a press | note 5; a catalog with filters must not vanish because the focus passed over a chip |
| Поиск, kinds of the results | Down to the chips → Right → Select (k + 2) | Down → Right (k + 1) | note 5 |
| Поиск, results of one kind | Down → «Всё» → Down → results (k + 2); «Всё» and «Сериалы 1» show the same | no chips, Down → results (k + 1); the section header names the kind | a switch with one real option is a stop with nothing to choose |
| Библиотека, folders | Down from the tab bar → «Смотрю» → Right → Select → the folder (3) | Down → Right (2); Down from the tab lands on the open folder even when another chip is nearer under the tab | note 5; landing on a neighbour would open it |
| Title page, seasons | Up from the episodes → «Сезон 2» (picked) → Left → Select → season 1 (3) | Up → Left (2); coming up from the episodes always lands on the shown season | note 5; without the landing rule Up from the episodes could switch the season by itself |
| Title page, the rest | «Продолжить» in focus at open → plays (1) | unchanged | |
| Профиль, История, persons, collections | | unchanged (checked in the rounds) | |

Not taken:

- A press on a focused switch option moving the focus down into the content: the system's top tabs do not, and Down
  does it with one press anyway.
- Home's «Новые серии» posters playing the next episode: a poster shelf that plays while every other poster shelf
  opens the page would be the odd one out; its «Все ›» rows play.
- The banners of Обзор fed from another list («Популярное», «Сейчас смотрят»): they would duplicate «Популярное» two
  shelves down, or Home's «Сейчас смотрят». «Новинки» on the banners and the rest of «Новинки» under them keeps one
  list in one place.
- Обзор's banners and the title page without the shade under the tab bar: the owner named Home only. On Обзор the
  kinds and «Фильтры» lie on the art right under the bar and need the shade to stay readable; on the title page round
  2 of the polish pass showed «AMAZON ORIGINAL» letters beside the bar without it. Both stay.

## Reuse

| What | Shared piece | TV | Touch screens / Mac |
|---|---|---|---|
| Switch follows the focus | `selectsOnFocus(isSelected:isEnabled:perform:)` (PlatformAdapters, KinoPubUI) inside an option's label; `ChromeMetrics.segmentFocusSettle` | 0.6 s | nil: nothing changes |
| Switches using it | `PillSegment` (reco shelf and wall, list orders), `ContinueAllView.kindSwitch`, `BookmarkFolderSegments`, season tabs, `SearchKindChips`, `DiscoverTypeBar` | on | off |
| Row that plays | `WallListRow` (TV walls only) | «О сериале» chip replaces «Смотреть» | phone / iPad rows unchanged |
| Banner and shelf without repeats | `BannerPicks` (KinoPubUI, pure, `swift test`), `ItemsShelfView.shownAbove` | Обзор's kind feeds | not used (no banners) |
| Home without the shade | `HeroArtFades.shadesUnderTabs`, `HeroPager.shadesUnderTabs` | Home off, Обзор on | no shade (`artTopShadeHeight` 0) |

Identifiers: `continue.row` and `newEpisodesList.card` stay (now they play). The removed «Смотреть» buttons took
`continue.row.play` / `newEpisodesList.play` with them; the new «О сериале» buttons are `continue.row.page` /
`newEpisodesList.page`.

## Rounds

Every TV screen shot with a throwaway driver (fixtures, simulator «KinoPub TV»; there is no Apple TV to try it on),
before and after each round, 88 frames a round.

- Before: «Продолжить › Все» Select opened the page; resting on «Сериалы» in its switch left the movies in the list;
  Down from the switch jumped to the fifth row (the one under the switch); Обзор's banner «Надежда» was also the
  first poster of «Новинки» under it; every switch needed a press.
- Round 1: rows play, the page chip sits beside them. Found: Home's «Вам может понравиться» chips are their own
  control (not `PillSegment`) and did not follow the focus; Down from the «Продолжить» switch still jumped to the fifth
  row; a fixture run could not resume (the continue details come from the server) and showed the page. Fixed: the
  chips use `selectsOnFocus`; the list's first row takes the focus coming in; DEBUG `-fixtureResumePlays`.
- Round 2: all switches follow the focus and keep it; Обзор shows one banner over four other «Новинки» (5 fixture
  movies: `BannerPicks` keeps four in the shelf). Found: search for one kind showed «Всё · Сериалы 1», two chips for
  one list; Библиотека remembers its folder, so walking over the folders now leaves another one open for the next
  launch (a fixture run started on «Пусто»). Fixed: no chips for one kind; a fixture run starts on the first folder
  again, and coming into the row is also steered to the open folder if the system lands on another chip.
- Round 3 (re-shot Home's «Вам может понравиться», Обзор's kinds and search kinds: the round-2 frames of those three
  came from a driver that never reached the switch, or from a query with one kind). Found: Up from the left posters
  of «Вам может понравиться» skipped its capsules and went on to «Новые серии» (also before this pass: the capsules
  were reachable only Left from «Все ›»). Fixed: that header row is one focus area that lands on the picked kind; Up
  from a poster on the right lands there too now, «Все ›» is one Right further. A UI test covers it.
- Satisfied after round 3: no screen where a press leads somewhere unexpected, the focus never lost after an
  automatic pick (checked with `hasFocus` after every switch in the UI tests).

## Cost of following the focus

Measured on the simulator (XCTClockMetric, XCTCPUMetric, XCTMemoryMetric of the app, 5 runs each, throwaway test):
the remote goes across a switch and back, either quickly (0.15 s between presses: nothing is picked on the way) or
resting (0.8 s: every option is picked).

| Switch | quick sweep: app CPU | resting sweep: app CPU (picks) | per pick | memory |
|---|---|---|---|---|
| Библиотека, folders (3 → and back) | 0.16 s | 0.39 s (6) | ≈ 40 ms | flat (±0.1 MB) |
| Обзор, kinds | 0.08 s | 0.19 s (2) | ≈ 55 ms | flat (±0.7 MB) |
| «Продолжить › Все», switch | 0.10 s | 0.65 s (4) | ≈ 140 ms (the list rebuilds) | flat (±0.1 MB) |

A quick sweep costs only the focus moves: the settle is a cancelled `Task.sleep`. A pick costs what a press on the
option cost before; nothing runs while the focus only passes over a switch.
