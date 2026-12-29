# Changelog

## 1.3 — 2026-12-29

iPad, iPhone, the foldable iPhone and Apple TV (checked on the tvOS simulator). The Mac builds, but its UI tests were
not run for this release, so the Mac is not part of it.

### New
- **Downloads keep going in the background** (iPhone, iPad): a system progress item shows how much is left while the
  app is away; when all is done it says «Скачано».
- **Titles under «Похожее»** on the title page, not only posters.
- **Big bookmark folders** load in full (the server pages them by 20).
- **«Новые серии»** shows only shows you actually watch.
- **Apple TV profile** in the style of the system Settings: the account on the left, one column of rows on the right,
  quality in a menu, watch history as the first row (contributed by Vladimir Anisimov, PR #1).
- **«Озвучка» by studio.** The player names the dubs by studio («LostFilm · Многоголосый») under their languages: in
  the settings menu on iPhone, iPad and Mac and on the Apple TV transport bar. The pick is remembered for the show by
  studio, so the next episode plays the same studio, then the same kind, then the language; downloads keep the
  studios of their tracks.
- **Profile → «Устройство»** on every device (a tab of the Mac Settings): the model, the codecs, 4K and HDR as the
  server sends them to this device, read-only (changed in the kino.watch account). Behind it one «[device]» line in
  the journal and the system log; the app never writes the device's settings.
- **Episode air dates from TVmaze** on every device, behind «Даты выхода серий (TVmaze)» in Profile (on by default,
  with what it sends under it: the show's IMDb number, no account data): «Новая серия: среда, 30 декабря» /
  «Сериал завершён» on the title page, the air date in each episode's caption and the dated episodes still to come.
- **Apple TV Top Shelf** shows «Новые серии» (Play starts the next episode) and the first bookmark folder after
  «Продолжить»; switching «Новые серии» off in Profile takes the row off the Top Shelf too.
- **Apple TV player.** Down on the remote brings the info card with the plot, the facts, the poster and «Следующая
  серия» / «С начала», and a «Серии» tab beside it with the show's episodes, opening on the one playing.
- **Apple TV Главная.** The hero turns through up to 8 titles being watched (dots say which page), and the first four
  bookmark folders follow as shelves under «Вам может понравиться».
- **Apple TV Обзор** split into «Фильмы | Сериалы» with a full-screen banner, «Фильтры» and «Что посмотреть?»,
  genres as coloured cards, «Подборки» as wide cards and «Ещё разделы» (documentaries, concerts, TV shows, 3D).
- **Subtitles** are back in the player's ⚙ menu next to «Озвучка» (iPhone, iPad, Mac) and on the Apple TV transport
  bar; the empty «Скрытые субтитры» (closed captions) the system adds to every stream are left out.
- **Apple TV collections** show a fan of three of their posters over the collection's picture, the name and the views
  under the card; «Подборки › Все» is a wall of such cards.
- **Apple TV search by kind.** «Всё · Сериалы · Фильмы · Другое» chips under the keyboard; «Всё» shows each kind in a
  row, a kind its own grid; when all results are of one kind, no chips.

### Changed
- **Apple TV search** shows the system backdrop beside the keyboard instead of a black rectangle, and four posters a
  row (PR #1).
- **Apple TV title page.** The title's art fills the screen behind the page; one column at the bottom left, the same
  for a movie and a series: the name (with the original title), the facts, KP / IMDb with the quality, three lines of
  the plot (focusable to read in full only when cut), the buttons (the primary one white only in focus) and the
  progress; «Видео пока нет» is a plain caption, not a dimmed button; «Серии» or
  «Похожее» shows under them without scrolling. Episode
  cards are 420 pt with ▶ or a green ✓, the progress and «осталось 19 мин» on the picture and a «Продолжить» / «Далее»
  capsule.
- **Apple TV Главная** lies on the blurred art of the big card in focus (the banner, a «Продолжить» card); other pages
  stay calm. Posters, cards and list rows lift their artwork in focus like Home
  Screen icons instead of sitting on a white platter; a focused «Все ›» is a white capsule; 4K and the watched ✓ are big enough to read from the sofa.
- **Apple TV «Все ›»** shows only on the shelf in focus, and Down lands on the next shelf's cards. «Все ›», a genre
  and «История просмотров» open walls: the name in big letters with the count, the order and «Фильтры» in one row.
  Collections, genres, a person and the filters name themselves the same way, with no grey title in the bar.
- **Apple TV «Продолжить › Все» and «Новые серии › Все»** are lists at TV sizes: a press on a row plays it (resumes,
  or the next episode), «ⓘ О сериале» / «О фильме» beside it opens the page.
- **Apple TV switches** (Обзор's kinds, search kinds, «Вам может понравиться», the «Все ›» orders, Библиотека's
  folders, seasons) pick the option the focus rests on, with no press; walking across them picks nothing.
- **Apple TV chips and buttons** share one focus: a quiet capsule at rest, white with dark text in focus. «Фильтры»
  is a page in the style of the TV's Settings; errors and empty folders are drawn at TV sizes with chip buttons.
- **Apple TV Обзор.** «Новинки» leave out the titles on the banner above them.
- **«Вам может понравиться › Все»** on iPad and iPhone: a compact kind switch pinned under the title and a poster
  grid; on Apple TV a wall.
- **Apple TV margins.** Обзор, Библиотека and all collections start 80 pt from the screen's edge, as Главная does;
  Библиотека shows six posters across, its folder chips and the order menu in one row.
- **Apple TV display.** With Match Content on in Settings a title switches the TV to its frame rate and range (HDR,
  Dolby Vision); live channels do not, so zapping does not blank the screen.

### Fixed
- **Bookmarks** could not be added or removed (the server wants the parameters in the request body).
- **Finished movies** leave «Продолжить»: 90 % of a movie (the credits) counts as watched, 95 % of an episode.
- **Movies in the history** were taken for series (the server sends season 0 for them).
- **Top Shelf** on a real Apple TV keeps its snapshot in the caches, the only place tvOS lets the app write.
- **Lists left while loading** (collections, genres, «Все ›») load again on return instead of staying blank.
- **Apple TV focus** stays on «Свежие» / «Фильтры» / the sort menu when the list changes.
- **kinopub:// links** could be dropped while their title loaded.
- **Apple TV dialogs.** The focused «Отмена» showed as a blank white pill.
- **Apple TV focus routes.** Back from a «Все ›» page returns to it; a short shelf under a long one is no longer
  skipped; Up reaches Библиотека's folders, «История просмотров» and the picked sort; a kind page whose catalog failed
  no longer traps the focus on «Фильтры».
- **Apple TV cast and director chips** open the person's titles.
- **A genre or country list that never loads** says so after 8 s instead of «Загрузка…» for good.
- **«Новые серии»** on Home counts as many titles as its page shows.

## 1.2 — 2026-12-22

iPad, iPhone, the foldable iPhone and Apple TV. The Mac is not part of this release.

### New
- **Home while it loads.** On a cold start (first launch, after sign-in, when the saved shelves are old) «Продолжить»,
  «Сейчас смотрят», «Вам может понравиться» and the TV hero show skeletons in their real layout instead of an empty
  screen; the content fades in without moving anything. With saved shelves Home is full at once, as before.

### Changed
- **Apple TV Home.** The hero is lower (450 pt): one title no longer fills the TV, the «Продолжить» row is on screen
  at launch.
- **«Продолжить · С2 · Э4».** One label on every device (VoiceOver still says «сезон 2, серия 4»).
- **Search.** «е» finds «ё» in recent searches and the filter lists (genres, countries, collections).
- **Reduce Motion.** Banners and bars fade instead of sliding or zooming.

### Fixed
- **iPhone Home.** Once scrolled, «Главная» gets a dark backing and no longer sits over the shelf titles.
- **Foldable iPhone.** The «Продолжить» shelf no longer runs under the side tab rail and the clock.
- **Apple TV title page.** The focused bookmark, «С начала» and trailer buttons draw black icons on the white platter.
- **Downloads.** The list no longer regroups on every progress tick (less CPU while downloading).

## 1.1.1 — 2026-12-20

### Fixed
- **Where an episode starts.** Only «Продолжить» continues from the saved position. An episode card, «Случайная
  серия», the next episode and the player's episodes panel start from 0:00 and offer «Продолжить с 28:20» for a few
  seconds (on Apple TV in the transport bar). «Случайная серия» no longer clears the saved position before playing,
  and a short look from the beginning does not overwrite it (nothing is stored before a minute has played).
- **Search tab.** Opening it no longer raises the keyboard. On iPad (and a foldable iPhone's side rail) the field
  sits under the tab bar, as in the TV app, and the tabs stay reachable while typing.
- **iPad tab bar in portrait.** «Профиль» is an icon at the end of the bar, next to search, so every tab shows
  (on an 11-inch iPad it used to hide behind «›»).

## 1.1 — 2026-12-20

The same app now runs on the Mac, on Apple TV and on the foldable iPhone, from one codebase: shared screens with thin
platform adapters and one source of sizes (`PlatformChrome` / `ChromeMetrics`).

### New platforms
- **Mac:**
  - a native window with a sidebar (Home, Discover, Bookmarks, Downloads) and Settings;
  - the player opens in its own window; keyboard shortcuts; controls come back on mouse move.
- **Apple TV:**
  - top tabs, Home at 10-foot size with a hero for the title you are watching, Discover, Search, Library and Profile;
  - the system player with the app's menus (quality, sleep timer, episodes) in the transport bar;
  - sign-in at TV size with a QR code;
  - a Top Shelf extension with «Continue»;
  - no downloads on a TV.
- **iPhone Duo (foldable):** layouts, the player's rotation lock and the episodes sheet follow the screen in use.
- **Links:** `kinopub://item/{id}` and `kinopub://play/{id}?season=&episode=` on every platform.

### iPhone
- Phone layouts across the app: 132 pt shelves, 3-column grids, one-line poster scores, a 4K badge.
- The player rotates freely; episodes in a sheet when upright, a side panel on its side.
- The sign-in code can be copied.

### Fixes
- A dead session (the server refusing the token refresh) now opens the sign-in screen with «Session ended — sign in
  again» instead of leaving every shelf on «The server isn't responding».
- After the first sign-in, Home and Discover load their shelves at once (they used to wait for pull-to-refresh).
- Start-up requests wait for the token refresh instead of failing with the old token.
- Secrets are masked before they reach a log: tokens and the client secret no longer appear in the cURL of a refresh.
- TV: readable focused buttons, room for the focus lift above card rows, larger chips and ratings.
- The next episode's name under the title actions, in quotes.

### Tests
- UI tests for Apple TV (Siri Remote) and the Mac; screenshot tests of every main screen on offline fixtures.

## 1.0 — 2026-12-16

The first release of the reworked kino.pub (kino.watch) client: iOS / iPadOS 26, Liquid Glass, iPad first.

### Interface
- New navigation: Home, Discover, Library (Bookmarks | Downloads), Profile and Search, with a sidebar on iPad.
- **Home:**
  - *Continue watching*: a large card, a 2×2 grid and *All*;
  - *Watching now*, *New episodes*, *Recommended for you*.
- **Discover:** content types, shelves, collections, genres, full lists behind *All ›*.
- **Title page:**
  - on iPad, a facts card sits beside the description;
  - seasons and episodes, director and cast with filmographies;
  - bookmark folders.
- Kinopoisk and IMDb ratings on posters, *Continue watching* cards, list rows and the title page.
- Larger posters on iPad: 132 pt shelves, grids from 180 pt.
- One title menu for every card, the same from the long press, the «⋯» button and VoiceOver: *Open page*, *Choose episode*, then the screen's own actions.
- Loading, empty and error states as in the mockups; an offline banner.

### Player
- AVKit with AirPlay and Picture in Picture.
- One settings menu: quality, audio track, subtitles, speed, autoplay, sleep timer.
- Double tap to seek ±10 s, hold for 2×, an episodes panel, a next-episode card.
- Recovery from stream errors.
- AirPlay no longer pauses after a stream error while the iPad is locked. Each redraw of the screen under the player used to build a hidden extra player. One of those could restart the stream and take over AirPlay, which paused the real one.

### Downloads
- Offline HLS with a choice of quality and audio track, optionally Wi‑Fi only.
- Shows are grouped by season, in two columns on iPad.

### Reliability
- For a slow or unavailable server: retries with backoff and jitter, a request budget, shelves kept on disk.
- *Send logs* in Profile: a diagnostic journal of the player, AirPlay, network, background and lock state, and errors, shared as one file.

### For developers
- `@Observable` models, one shared `AppRoute`, packages on iOS 26.
- No third-party dependencies.
- Unit tests in every package. UI tests run on fixture data (`-seedFixtures`) and on simulated server errors (`-simulateHTTPStatus`).
