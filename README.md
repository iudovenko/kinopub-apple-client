# KinoPub (kino.watch) for iPhone, iPad, Mac and Apple TV — the up-to-date client

![Version](https://img.shields.io/badge/version-1.1-brightgreen) ![iOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-26-blue) ![macOS](https://img.shields.io/badge/macOS-26-blue) ![tvOS](https://img.shields.io/badge/tvOS-26-blue) ![Swift](https://img.shields.io/badge/Swift-6.4-orange) ![Dependencies](https://img.shields.io/badge/dependencies-0-lightgrey)

> **Actively developed fork** of [leoru/kinopub-apple-client](https://github.com/leoru/kinopub-apple-client), rebuilt for iOS 26. Watch offline: download episodes and movies and play them without internet.

An unofficial client for kino.pub, now also known as **kino.watch**. Dark theme, Liquid Glass, one codebase for every
Apple screen.

**Version 1.1**, December 20, 2026. See the [CHANGELOG](CHANGELOG.md).

## Platforms

| Platform | What you get |
|---|---|
| **iPad** | The main target: sidebar or top tabs, large cards, a facts card beside the description. |
| **iPhone** | Phone layouts of every screen; the player rotates freely, episodes in a sheet. |
| **iPhone Duo** (foldable) | Layouts follow the screen in use; the player, its rotation lock and the episodes adapt to a phone-sized or a large screen. |
| **Mac** | A native window with a sidebar, the player in its own windows, keyboard shortcuts, Settings. |
| **Apple TV** | 10-foot layouts driven by the Siri Remote, the system player, sign-in with a QR code, a «Continue» Top Shelf. |

Links `kinopub://item/{id}` and `kinopub://play/{id}?season=&episode=` open a title or start playback on every
platform.

| iPad | |
|---|---|
| ![Home on iPad](docs/screenshots/home.jpg) | ![Title page on iPad](docs/screenshots/title.jpg) |

| iPhone | | Apple TV |
|---|---|---|
| ![Home on iPhone](docs/screenshots/iphone-home.jpg) | ![Title page on iPhone](docs/screenshots/iphone-title.jpg) | ![Home on Apple TV](docs/screenshots/tv-home.jpg) ![Title page on Apple TV](docs/screenshots/tv-title.jpg) |

| Mac | |
|---|---|
| ![Home on the Mac](docs/screenshots/mac-home.jpg) | ![Title page on the Mac](docs/screenshots/mac-title.jpg) |

## Features

The app's interface is in Russian and English.

- **Home:**
  - *Continue watching*: a large card plus a 2×2 grid, and *All* with every title you started;
  - you can hide a card;
  - *Watching now*, *New episodes of your shows*, *Recommended for you* with an All / Movies / Series switch.
- **Discover:**
  - content types and *New* / *Popular* shelves;
  - collections and genres, filters;
  - full lists behind *All ›*.
- **Search:**
  - grid or list;
  - filters by type, year, genre, country and rating;
  - recent searches.
- **Title page:**
  - facts, director and cast with filmographies;
  - seasons and episodes with watch marks, «Resume: season 2, episode 4», a random episode;
  - bookmark folders, trailer, downloads.
- **Kinopoisk and IMDb ratings** on posters, cards, rows and the title page. When one score is missing, the other is shown alone.
- **Player:**
  - AVKit with AirPlay and Picture in Picture;
  - one settings menu: quality, audio track, subtitles, speed, autoplay, sleep timer;
  - gestures: double tap to seek ±10 s, hold for 2×;
  - an episodes panel and a next-episode card.
- **Downloads:**
  - offline HLS with a choice of quality and audio track, optionally Wi‑Fi only;
  - shows are grouped by season;
  - the next episode plays offline too.
- **Library:** bookmarks (folders as segments) and downloads on one screen.
- **Profile:**
  - playback and download quality, shelf switches;
  - watch history;
  - *Send logs*.
- **Slow or unavailable server:**
  - retries with backoff;
  - shelves kept on disk;
  - clear errors with *Retry*;
  - an offline banner.
- **Accessibility:**
  - VoiceOver and Dynamic Type;
  - the long-press menu, the «⋯» menu and VoiceOver offer the same actions.

## Requirements

- Xcode 27 (Swift 6.4 toolchain); the modules are built in Swift 5 language mode.
- iOS / iPadOS 26, macOS 26 or tvOS 26.
- A kino.pub / kino.watch account. To sign in, enter the code shown in the app at [kino.pub/device](https://kino.pub/device).

## Building

1. Open `KinoPubAppleClient.xcodeproj` and choose a scheme: **KinoPubAppleClient** (iPhone / iPad), **KinoPubMac** or **KinoPubTV** (with the Top Shelf extension).
2. To install on your own device, set your Team and Bundle Identifier under **Signing & Capabilities**. The current identifier is `com.iudovenko.kinopub`.
3. Press ⌘R.

From the command line:

```sh
xcodebuild build -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
```

There are no third-party dependencies: the app uses Apple frameworks only.

Apple TV and Mac from the command line: `-scheme KinoPubTV -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation) (at 1080p)'`, `-scheme KinoPubMac -destination 'platform=macOS'`.

## Project layout

| Module | Contents |
|---|---|
| `KinoPubAppleClient` | The app. `Features/` has one folder per screen. `States/` holds navigation, auth and errors. Also `Context/` and `Custom/`. `Resources/` holds `Localizable.xcstrings`, with Russian and English strings. |
| `Packages/KinoPubBackend` | The kino.pub API: networking and models, content and user-action services, retries and the request budget. |
| `Packages/KinoPubKit` | Downloads (offline HLS through a local HLS server), the downloads database, player logic. |
| `Packages/KinoPubUI` | Shared components: posters, ratings, the title menu, states, styles; `PlatformChrome` / `ChromeMetrics` with the sizes for phone, iPad, Mac and TV, and thin platform adapters. |
| `KinoPubTopShelf` | The Apple TV Top Shelf extension: «Continue» from the snapshot the app saves. |
| `Packages/KinoPubLogging` | `OSLog` categories and the diagnostic journal behind *Send logs*. |

Models are `@Observable`. One `AppRoute` serves every tab.

## Tests

- **Unit tests:** run `swift test` in each package (`Packages/KinoPubUI`, `KinoPubBackend`, `KinoPubKit`, `KinoPubLogging`).
- **UI tests:** the `KinoPubAppleClientUITests` target.
  - `DesignFixtureTests` run on fixture data, with no network and no account.
  - `FlakyServerTests` check how the app behaves when the server fails.
  - `ShowcaseTests` and `ReviewShotsTests` take screenshots of every screen.
- **Apple TV:** `KinoPubTVUITests` (scheme `KinoPubTV`), driven by the Siri Remote on fixtures.
- **Mac:** `KinoPubMacUITests` (scheme `KinoPubMac`); they move the mouse, so they need an unlocked Mac and the Accessibility and Screen Recording permissions.

```sh
xcodebuild test -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -only-testing:KinoPubAppleClientUITests/DesignFixtureTests \
  -only-testing:KinoPubAppleClientUITests/FlakyServerTests
```

Debug launch arguments (Debug builds only):

| Argument | Effect |
|---|---|
| `-seedFixtures YES` | Uses fixture data instead of an account: shelves, bookmarks, downloads. |
| `-simulateHTTPStatus 500` | Every server request answers with this status. |
| `-readOnlyAccount YES` | Never sends watch marks or bookmark changes. |

## Logs and diagnostics

*Profile › App › Send logs* builds one `.txt` file and opens the share sheet. The file contains:
- the device and the app and OS versions;
- the diagnostic journal of the last days, up to 2 MB;
- this run's system log.

The journal records:
- the player: rate changes with the system's reason, buffering, stream errors, AirPlay, audio interruptions;
- the app going to the background and the device locking;
- network changes and the errors shown on screen.

Tokens are masked, and stream URLs are cut down to the host. Nothing is sent anywhere automatically. To clear the journal, long-press the row.

## Contributing

This is a fork of [leoru/kinopub-apple-client](https://github.com/leoru/kinopub-apple-client). Ideas and bugs go to Issues, fixes to pull requests.

This app is not affiliated with kino.pub / kino.watch. Watching requires a subscription.
