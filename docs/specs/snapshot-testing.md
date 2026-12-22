# Snapshot tests (swift-snapshot-testing): plan

Baseline for the SwiftUI review round ([swiftui-review-round1.md](swiftui-review-round1.md)), where nothing may
change on screen. Designed 19.12.2026; spike done 20.12.2026 (see «Spike results»).

## Findings that shape the plan

- Latest tag 1.19.7 (2026-10-21) — pin `exactVersion`, check GitHub for newer first. Test targets only; the app
  and the Top Shelf extension never link it. Check: `nm <binary> | grep -c SnapshotTesting` = 0 and
  `otool -L <binary> | grep -ci xctest` = 0 for `KinoPub` / `KinoPub.debug.dylib` / `KinoPubTopShelf` (SPM links
  statically, so `otool -L` alone would not see a leak).
- KinoPubUI's strings come from `Bundle.main` (the app's catalog), so snapshots inside the package's own tests
  would show raw keys. KinoPubUI's `Package.swift` stays untouched.
- Liquid Glass / materials render only with `drawHierarchyInKeyWindow: true`, which needs a host app.
- The Mac app is sandboxed: a hosted unit bundle could not write references into the repo. Mac = UI tests only.
- Project uses synchronized folders (objectVersion 70); app module is `KinoPub`; one app target for iOS/tvOS/macOS.
- Fixture posters are remote URLs (`m.staticpop.net`), and the simulators' image disk caches already hold real
  posters — both must be replaced by generated images.
- Profile's «до <дата>» (subscription end = now + 62 days) drifts daily: mask it or add `-fixtureNow`.
- Simulators are on different runtimes (iPhone 17 Pro iOS 26.0; iPad, Duo iOS 27.2; TV tvOS 27.2): references
  are stored per device + OS. No Xcode / runtime updates during the round.

**Platform priority: iPad → iPhone → Mac → Duo → TV.** The iPad simulator is the main device; every phase
records and checks in that order.

## Spike results (20.12.2026)

- Glass renders in layer A (`drawHierarchyInKeyWindow: true` in the host app), strings come from the app's catalog:
  iPhone 17 Pro and Apple TV; `FilterChipSnapshotTests` (inactive + accent-tinted chips over a striped gradient).
- Zero diff on a second run: layer A on iPhone and TV, layer B (Home) on iPhone and the Mac.
- Link check clean (see above) on iOS, tvOS (app + Top Shelf) and macOS.
- Xcode 27 aliases `Testing` to `_Testing_Unavailable` in UI test bundles, and SnapshotTesting imports Testing:
  `TESTING_FRAMEWORK_MODULE_ALIAS_FLAGS = ""` in the three UI test targets (we do not use Swift Testing there).
- References live at the repo root (`SnapshotReferences/`), never next to the tests: the test folders are
  synchronized, a PNG there would become a bundle resource. Helpers: `SnapshotSupport/ScreenSnapshot.swift`
  (layer B, shared by the three UI test targets) and `KinoPubSnapshotTests/ComponentSnapshot.swift` (layer A).
- Mac: the UI test runner is sandboxed (read-only outside its container) and needs the Documents folder permission
  once (the repo is in ~/Documents). References are read from the repo; a recording goes into the runner's
  container and into the xcresult as `snapref__<Suite>__<device>__<file>`; `scripts/snapshots-pull-mac.sh
  <xcresult>` copies it into the repo. Mac device folder: `Mac_<WxH>_macOS-<version>` (the host's macOS).
- Device folders: layer B `<simulator>_<WxH>_<OS>`, layer A `<simulator>_<OS>` (the size is in the image).
- Scheme `KinoPubSnapshots` runs layer A with `-AppleLanguages (ru) -AppleLocale ru_RU -readOnlyAccount YES`.
  Not built yet: `-snapshotHost`, fixture images, per-platform component sizes (a TV chip row needs more width).

## Phase 1 results (20.12.2026)

- `-fixtureImages YES` (`KinoPubAppleClient/Context/FixtureImages.swift`): poster / still URLs answered with images
  generated from an FNV hash of the URL through a `URLProtocol`; `ImagePipeline.sharedDirectoryName` moves the cache
  to its own folder, emptied on each such launch. `-snapshotHost YES`: the window stays black.
- 14 component tests in 5 suites (`FilterChip`, `Poster`, `State`, `AppComponent` — shelf header, poster shelf,
  search rows, episode cards): recorded on the iPad, iPhone 17 Pro and Apple TV, four clean runs on each.
  `snapshotEnvironment(chrome:watchStatus:)` is the one place for environment values; posters are prefetched into
  the pipeline's memory.
- A `NavigationLink` must be inside a `NavigationStack` in a snapshot, or it is drawn disabled (dimmed).
- Not covered by components (private parts of screens, phase 2 shows them): Continue / New episodes cards,
  `MediaItemHeaderView`, collection cards, the bookmark folders sheet, the filter bar.
- Layer B Home uses fixture images on the iPad, iPhone and Mac (each with clean reruns).

## Phase 2 results (20.12.2026)

- References: `ScreenSnapshotTests` 9 screens each on the iPad Pro 11 M5 (12 MB), iPhone 17 Pro iOS 26.0 (7.6 MB)
  and the unfolded Duo (7.1 MB); `TVScreenSnapshotTests` 8 screens (6.4 MB). Two clean runs in a row on each, not
  the three the plan asked for.
- `testHomeScrolled`: XCUITest drags have touch slop — a drag in the same direction as the last one moves 10 pt
  less than asked, one that turns back overshoots by 6–12 pt. `align` learns the slop and approaches the anchor
  from one side, so the scrolled position is the same in every run.
- The iPhone Library reference had to be re-recorded once: the glass tab bar had not settled in the first record.
- Mac (`MacScreenSnapshotTests`): 7 windows (Home, Discover, Bookmarks, Downloads, series, movie, sign-in) at
  1440×852 pt (`Mac_2880x1704_macOS-27.2`), two clean runs. The spike's Home reference (1690 px high) is gone. The
  `check` helper passes `#function` on, or every reference was named after the helper. Bookmarks waits for
  `bookmarks.folder`: the chip's label now carries the count («Смотрю, 9»).
- An XCUITest cannot run while the Mac screen is locked, simulators included (it hangs at «Getting device
  orientation»; Mac tests cannot activate the app): keep it awake (`caffeinate -d -i -u`) for long runs.

## Two layers

**A — new hosted unit target `KinoPubSnapshotTests`** (iOS + tvOS, host KinoPub.app): KinoPubUI components and
parts of screens with real strings and glass. Scheme `KinoPubSnapshots`, host launched with
`-snapshotHost YES` (DEBUG: the window shows black instead of RootView, so no auth check / loads / toasts).

**B — SnapshotTesting inside the existing UI test targets** (`KinoPubAppleClientUITests`, `KinoPubTVUITests`,
`KinoPubMacUITests`): whole screens on all five devices from the real app, `assertSnapshot` on a settled
screenshot. Replaces the planned pixel-diff script.

Screens are not snapshotted in layer A: their models are private `@State` loaded in `.task`; there is no
synchronous final state without changing production code.

## Determinism

- `FixtureImages.swift` (DEBUG): a `URLProtocol` answers poster / still URLs with generated PNGs (gradient from
  the URL hash, grid, id; 2:3 or 16:9), clears the image disk caches; `-fixtureImages YES` for layer B, a direct
  call + prefetch into `ImagePipeline` memory for layer A (first frame without placeholder or fade).
- Layer A: animations off (`UIView.setAnimationsEnabled(false)`, `disablesAnimations`), dark, Dynamic Type
  `.large`, `ru_RU`, explicit `platformChrome` + size class per variant; one `snapshotEnvironment(chrome:)`
  helper injects every environment value (step B of the round changes only that file).
- Layer B: wait until two screenshots 0.3 s apart are equal (timeout 8 s); `simctl status_bar override` (9:41,
  full battery); Mac window checked to be 1440×900, `-ApplePersistenceIgnoreState YES`, plain wallpaper.
- Thresholds: components `precision 1.0 / perceptual 0.98`; screens `0.995 / 0.98`; Mac `0.99 / 0.97`.

## What is snapshotted

- **Phase 1 (layer A):** posters (`ContentItemView`: 4K, both / one / no scores, every `CardStatusOverlay` state,
  long title), `TitleRatingsView`, filter chips and `CatalogFilterBar`, error / message / toast states,
  `ActivationQRView`, bookmark folders sheet, `ShelfHeader`, one `PosterShelf`, Continue and New-episode cards,
  `EpisodeCardView`, `CollectionCard`, `SearchResultRow`, `MediaItemHeaderView` (series / movie). Variants:
  `.pad` on the iPad simulator, `.phone` on the iPhone simulator, `.tv` on the TV (the Mac has no layer A: its
  test bundle is sandboxed; Duo shares the iPhone / iPad chrome, so it is covered by screens). Not the code step H
  deletes.
- **Phase 2 (layer B):** Home (top + scrolled), Discover, Library, Profile (date masked), series, movie, search,
  sign-in — on iPad Pro 11, iPhone 17 Pro, Mac, iPhone Duo (unfolded), Apple TV.

## Running and recording

- Runs one at a time (`-parallel-testing-enabled NO`), result bundles under `build/` (git-ignored).
- Record: `TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all xcodebuild test …` (`missing` by default). No `record:` in code.
- References: `SnapshotReferences/<Suite>/<device_WxH@scale_OS>/<test>.<name>.png`; `.gitattributes`:
  `SnapshotReferences/**/*.png binary -diff`. Budget ≈ 3–6 MB (phase 1) + 25–40 MB (phase 2); screen references
  may move to a branch after the round.
- Failure: the message has the reference and new image paths; `TEST_RUNNER_SNAPSHOT_ARTIFACTS=$PWD/build/snapshot-artifacts`;
  reference / failure / difference are also in the xcresult (`xcresulttool export attachments`).

## Phases

0. **Spike (0.5 day):** package + target; one glass component on iPhone and TV (layer A); Home in layer B on
   iPhone and Mac. Checks: glass visible, Mac can record, `otool` clean, two runs in a row → zero diff.
1. **Components (1.5–2 days):** `FixtureImages`, `-snapshotHost`, helpers, phase-1 tests, recorded on the iPad,
   then iPhone 17 Pro, then TV; three clean runs.
2. **Screens (2–3 days):** layer-B tests with settling, masks, status bar; iPad, iPhone, Mac, Duo, TV in that
   order, three clean runs; the
   round spec switches its baseline to `SnapshotReferences`.

All references are recorded before the round's first commit (step H).

## Risks

Runtime / Xcode updates repaint references (OS tag in the path makes it visible); Mac sandbox (spike); async
flicker (settling, fixture images); wallpaper under Mac glass; `Date()` on screens; transitive packages
(swift-syntax, custom-dump) cloned on first resolve, never linked into the app.
