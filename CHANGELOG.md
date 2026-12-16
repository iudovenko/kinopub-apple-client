# Changelog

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
