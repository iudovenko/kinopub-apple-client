# Changelog

## Unreleased (develop)

### New
- **Redesign for iPhone, iPad and Apple TV** in the style of Apple's TV app: full-width artwork on Home, Discover and
  the title pages, larger cards, Movies and Series apart in Discover, a new episode browser. The Mac keeps its look.
- **KinoWatch**: a new name on screen and a Liquid Glass icon with the kino.watch mark.
- **Cards stretch into their page** on iPhone and iPad.
- **Every voiceover** on the title page and in the player, named by studio and kind; the choice is remembered.
- **Titles removed from «Продолжить»** stay removed on all devices (iCloud) and come back once watched again.
- **The device's name, model and system** in the kino.pub device list instead of «unknown».
- **Downloads keep going in the background** (iPhone, iPad): a system progress item shows how much is left while the
  app is away; when all is done it says «Скачано».
- **Titles under «Похожее»** on the title page, not only posters.
- **Big bookmark folders** load in full (the server pages them by 20).
- **«Новые серии»** shows only shows you actually watch.
- **Apple TV profile** in the style of the system Settings: the account on the left, one column of rows on the right,
  quality in a menu, watch history as the first row (contributed by Vladimir Anisimov, PR #1).

### Changed
- **Apple TV search** shows the system backdrop beside the keyboard instead of a black rectangle, and four posters a
  row (PR #1).

### Fixed
- **Home** no longer jumps when scrolled back to the top.
- **Bookmarks** could not be added or removed (the server wants the parameters in the request body).
- **Finished movies** leave «Продолжить»: 90 % of a movie (the credits) counts as watched, 95 % of an episode.
- **Movies in the history** were taken for series (the server sends season 0 for them).
- **Top Shelf** on a real Apple TV keeps its snapshot in the caches, the only place tvOS lets the app write.
- **Lists left while loading** (collections, genres, «Все ›») load again on return instead of staying blank.
- **Apple TV focus** stays on «Свежие» / «Фильтр» / the sort menu when the list changes.
- **kinopub:// links** could be dropped while their title loaded.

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
