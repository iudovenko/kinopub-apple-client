# KinoPub (kino.watch) for iPad and iPhone — the up-to-date client

![Version](https://img.shields.io/badge/version-1.0-brightgreen) ![iOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-26-blue) ![Swift](https://img.shields.io/badge/Swift-6.2-orange) ![Dependencies](https://img.shields.io/badge/dependencies-0-lightgrey)

> **An actively developed fork** of [leoru/kinopub-apple-client](https://github.com/leoru/kinopub-apple-client):
> - interface rebuilt for iOS 26 and Liquid Glass;
> - new player with AirPlay;
> - offline downloads;
> - Kinopoisk and IMDb ratings;
> - copes with a slow server.
>
> 100+ commits on top of the original, covered by UI and unit tests.

An unofficial client for kino.pub, now also known as **kino.watch**. Dark theme, iPad first, iPhone too.

**Version 1.0**, December 16, 2026. See the [CHANGELOG](CHANGELOG.md).

| Home | Title page |
|---|---|
| ![Home](docs/screenshots/home.jpg) | ![Title page](docs/screenshots/title.jpg) |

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

- Xcode 26: Swift 6.2, with the modules built in Swift 5 language mode.
- iOS / iPadOS 26.
- A kino.pub / kino.watch account. To sign in, enter the code shown in the app at [kino.pub/device](https://kino.pub/device).

## Building

1. Open `KinoPubAppleClient.xcodeproj` and choose the **KinoPubAppleClient** scheme.
2. To install on your own device, set your Team and Bundle Identifier under **Signing & Capabilities**. The current identifier is `com.iudovenko.kinopub`.
3. Press ⌘R.

From the command line:

```sh
xcodebuild build -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
```

There are no third-party dependencies: the app uses Apple frameworks only.

## Project layout

| Module | Contents |
|---|---|
| `KinoPubAppleClient` | The app. `Features/` has one folder per screen. `States/` holds navigation, auth and errors. Also `Context/` and `Custom/`. `Resources/` holds `Localizable.xcstrings`, with Russian and English strings. |
| `Packages/KinoPubBackend` | The kino.pub API: networking and models, content and user-action services, retries and the request budget. |
| `Packages/KinoPubKit` | Downloads (offline HLS through a local HLS server), the downloads database, player logic. |
| `Packages/KinoPubUI` | Shared components: posters, ratings, the title menu, states, styles. |
| `Packages/KinoPubLogging` | `OSLog` categories and the diagnostic journal behind *Send logs*. |

Models are `@Observable`. One `AppRoute` serves every tab.

## Tests

- **Unit tests:** run `swift test` in each package (`Packages/KinoPubUI`, `KinoPubBackend`, `KinoPubKit`, `KinoPubLogging`).
- **UI tests:** the `KinoPubAppleClientUITests` target.
  - `DesignFixtureTests` run on fixture data, with no network and no account.
  - `FlakyServerTests` check how the app behaves when the server fails.
  - `ShowcaseTests` take screenshots of every screen.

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
