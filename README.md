# KinoPub for iPhone, iPad, Mac and Apple TV

[![Release](https://img.shields.io/github/v/release/iudovenko/kinopub-apple-client?label=release&color=brightgreen)](https://github.com/iudovenko/kinopub-apple-client/releases/latest) ![iOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-26-blue) ![macOS](https://img.shields.io/badge/macOS-26-blue) ![tvOS](https://img.shields.io/badge/tvOS-26-blue) ![Swift](https://img.shields.io/badge/Swift-6.4-orange) ![Runtime dependencies](https://img.shields.io/badge/runtime%20dependencies-0-lightgrey)

An unofficial client for kino.pub, now also known as **kino.watch**: one SwiftUI codebase for every Apple screen, a dark
theme with Liquid Glass, and offline downloads, so you can watch episodes and movies without internet.

It is an actively developed fork of [leoru/kinopub-apple-client](https://github.com/leoru/kinopub-apple-client),
rebuilt for iOS 26.

**Latest version: 1.3** (December 29, 2026), a big Apple TV release.
[Release notes](https://github.com/iudovenko/kinopub-apple-client/releases/tag/v1.3) · [CHANGELOG](CHANGELOG.md)

## Platforms

| Platform | What you get |
|---|---|
| **iPad** | The main target: sidebar or top tabs, large cards, a facts card beside the description. |
| **iPhone** | Phone layouts of every screen; the player rotates freely, episodes open in a sheet. |
| **iPhone Duo** (foldable) | Layouts follow the screen in use, and so do the player, its rotation lock and the episodes. |
| **Apple TV** | 10-foot layouts for the Siri Remote: a Home hero with a backdrop that follows the focus, full-screen title pages, collections as a fan of posters, a press on *Continue* plays. The system player, sign-in with a QR code, a Top Shelf with *Continue*, *New episodes* and a bookmark folder. |
| **Mac** | *Builds from source, not in a release yet.* A native window with a sidebar, the player in its own windows, keyboard shortcuts, Settings. |

Links `kinopub://item/{id}` and `kinopub://play/{id}?season=&episode=` open a title or start playback on every
platform.

## Screenshots

| iPad | |
|---|---|
| ![Home on iPad](docs/screenshots/home.jpg) | ![Title page on iPad](docs/screenshots/title.jpg) |

| iPhone | |
|---|---|
| ![Home on iPhone](docs/screenshots/iphone-home.jpg) | ![Title page on iPhone](docs/screenshots/iphone-title.jpg) |

| Apple TV | |
|---|---|
| ![Home on Apple TV](docs/screenshots/tv-home.jpg) | ![Title page on Apple TV](docs/screenshots/tv-title.jpg) |

| Mac | |
|---|---|
| ![Home on the Mac](docs/screenshots/mac-home.jpg) | ![Title page on the Mac](docs/screenshots/mac-title.jpg) |

## Features

The interface is in Russian and English.

- **Home:** *Continue watching* (a large card plus a 2×2 grid, and *All* with every title you started; cards can be
  hidden, finished titles leave on their own), *Watching now*, *New episodes* of the shows you watch, *Recommended for
  you* with an All / Movies / Series switch.
- **Discover:** content types, *New* and *Popular* shelves, collections, genres and filters, full lists behind *All ›*.
- **Search:** grid or list, filters by type, year, genre, country and rating, recent searches; «е» finds «ё».
- **Title page:**
  - facts, director and cast with filmographies, *Similar* titles;
  - seasons and episodes with watch marks, «Resume: season 2, episode 4», a random episode;
  - air dates of new episodes from TVmaze («New episode: Wednesday, December 30»), can be switched off;
  - bookmark folders, trailer, downloads.
- **Ratings:** Kinopoisk and IMDb on posters, cards, rows and the title page.
- **Player:**
  - AVKit with AirPlay and Picture in Picture;
  - one settings menu: quality, dubs by studio («LostFilm · Многоголосый»), subtitles, speed, autoplay, sleep timer;
  - the dub is remembered per show, so the next episode plays the same one;
  - double tap to seek ±10 s, hold for 2×, an episodes panel and a next-episode card.
- **Downloads:** offline HLS with a choice of quality and audio track (optionally Wi‑Fi only), shows grouped by season,
  the next episode plays offline too; on iPhone and iPad downloads continue in the background.
- **Library:** bookmarks and downloads on one screen.
- **Profile:** playback and download quality, shelf switches, *Device* (model, codecs, 4K and HDR as the server sees
  them), watch history, *Send logs*.
- **Slow or unavailable server:** retries with backoff, shelves kept on disk, clear errors with *Retry*, an offline
  banner.
- **Accessibility:** VoiceOver and Dynamic Type; Reduce Motion turns slides and zooms into fades; the long-press menu,
  the «⋯» menu and VoiceOver offer the same actions.

### Logs and diagnostics

*Profile › App › Send logs* builds one `.txt` file and opens the share sheet. It holds the device, app and OS versions,
the diagnostic journal of the last days (up to 2 MB: the player, background and lock, network changes, errors shown on
screen) and this run's system log. Tokens are masked and stream URLs are cut down to the host. Nothing is sent anywhere
automatically. To clear the journal, long-press the row.

## Building

You need Xcode 27 (the modules build in Swift 5 language mode), a device or simulator on iOS / iPadOS, macOS or tvOS 26,
and a kino.pub / kino.watch account. To sign in, enter the code the app shows at
[kino.pub/device](https://kino.pub/device).

1. Open `KinoPubAppleClient.xcodeproj` and choose a scheme: **KinoPubAppleClient** (iPhone and iPad), **KinoPubTV**
   (with the Top Shelf extension) or **KinoPubMac**.
2. To install on a device of your own, sign with your own team and bundle identifier.
3. Press ⌘R.

From the command line:

```sh
xcodebuild build -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
```

For Apple TV use `-scheme KinoPubTV -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation) (at 1080p)'`,
for the Mac `-scheme KinoPubMac -destination 'platform=macOS'`. There are no third-party runtime dependencies.

## Project layout

| Module | Contents |
|---|---|
| `KinoPubAppleClient` | The app: `Features/` has one folder per screen, `States/` holds navigation, auth and errors, `Resources/Localizable.xcstrings` the Russian and English strings. |
| `Packages/KinoPubBackend` | The kino.pub API: networking, models, services, retries and the request budget. |
| `Packages/KinoPubKit` | Downloads (offline HLS through a local HLS server), the downloads database, player logic. |
| `Packages/KinoPubUI` | Shared components and `PlatformChrome` / `ChromeMetrics` with the sizes for phone, iPad, Mac and TV, plus thin platform adapters. |
| `Packages/KinoPubLogging` | `OSLog` categories and the diagnostic journal behind *Send logs*. |
| `KinoPubTopShelf` | The Apple TV Top Shelf extension, fed by a snapshot the app saves. |
| `*UITests`, `KinoPubSnapshotTests` | UI tests per platform and snapshot tests, on fixtures. |
| `docs/specs/` | Design specs: the record of decisions code comments refer to. |

## Tests

- **Unit:** `swift test` in each package under `Packages/`.
- **UI:** `KinoPubAppleClientUITests` (iPhone, iPad, foldable), `KinoPubTVUITests` (scheme `KinoPubTV`, driven by the
  Siri Remote) and `KinoPubMacUITests` (scheme `KinoPubMac`; it moves the mouse, so it needs an unlocked Mac with the
  Accessibility and Screen Recording permissions). Most run on fixtures, with no network and no account.
- **Snapshots** ([plan](docs/specs/snapshot-testing.md)): whole screens and components compared with
  `SnapshotReferences/`; re-record with `TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all`.
  [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) is the only dependency, test-only.

```sh
xcodebuild test -project KinoPubAppleClient.xcodeproj -scheme KinoPubAppleClient \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -only-testing:KinoPubAppleClientUITests/DesignFixtureTests
```

Launch arguments for Debug builds:

| Argument | Effect |
|---|---|
| `-seedFixtures YES` | Fixture data instead of an account: shelves, bookmarks, downloads. |
| `-simulateHTTPStatus 500` | Every server request answers with this status. |
| `-readOnlyAccount YES` | Never sends watch marks or bookmark changes. |

## Contributing

Ideas and bugs go to [Issues](https://github.com/iudovenko/kinopub-apple-client/issues), fixes and features to pull
requests **against `develop`** (the default branch; `main` holds tagged releases only).

- [CLAUDE.md](CLAUDE.md) has the project rules: one screen for every platform with thin adapters, no third-party
  runtime dependencies, Swift 5 language mode, deployment target 26.
- Run `swift test` in the packages you changed and the UI tests of the platforms you touched.
- For anything visible, attach before/after screenshots and re-record the snapshot references.
- Tests stay read-only on a real account (`-readOnlyAccount YES`); never paste tokens or codes in issues or logs.

## Credits

- [leoru/kinopub-apple-client](https://github.com/leoru/kinopub-apple-client), the original client this fork grew from.
- Vladimir Anisimov, for the Apple TV search and profile (PR #1), the fixes taken from PR #2 and the Apple TV details
  taken from PR #3 (focus without a platter, the *All ›* focus capsule, captions under collection cards, the backdrop
  following the card in focus).
- The agent skills in `.claude/skills/` are MIT-licensed, with their licences kept: SwiftUI Pro and Swift Concurrency
  Pro by Paul Hudson, Swift FocusEngine Pro by Michael Haviv, SwiftUI Liquid Glass by FloWritesCode.

## Disclaimer

An unofficial app, not affiliated with kino.pub / kino.watch. It hosts no content; watching requires a kino.pub
subscription.
