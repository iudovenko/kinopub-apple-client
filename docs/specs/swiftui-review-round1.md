# SwiftUI review, round 1: what changes and how we test it

Status: **done (20–21.12.2026).** Kept as the record; perf scripts and code comments refer to it.

Source: a review against `.claude/skills/swiftui-pro` (its «KinoPub exceptions» win). The player
(`PlayerManager` → `@Observable`) and the Swift 6 move are out of this round.

Ground rule for every step: **nothing changes on screen**. So each step is checked for (1) its own
behaviour and (2) no visual change, by comparing screenshots taken before and after.

## Shared checks

**Baseline before the first commit**, on offline fixtures (no account), kept in the scratchpad:
- iPhone 17 Pro and iPad Pro 11: `ReviewShotsTests` (`testScreens`, `testTitles`, `testSearchAndSignIn`)
- iPhone Duo: the same, inner screen
- Mac: `KinoPubMacUITests` (`testSidebarSectionsOpen`, `testTitlePagesOpen`)
- Apple TV: `KinoPubTVUITests` (their own attachments)

**After each commit:** the same shots, compared with the baseline pixel by pixel (a small script prints
the share of changed pixels per pair; above ~0.5% the pair is opened and looked at). Plus:
- package tests: `swift test` in KinoPubBackend, KinoPubUI, KinoPubKit, KinoPubLogging
- UI suites: iPad (full), iPhone (`PhoneLayoutTests` + auth), TV (full), Mac (full, with the fixture video)
- every run with a timeout, Executed N > 0 checked, failures screenshotted

**Performance proof:** see Step 0.5.

## Step 0.5 — performance baseline

Steps B, E and G are about redraws; this step makes them measurable. One commit before step H, after the
snapshot baseline (it needs `-fixtureImages YES`); its own check is a screenshot diff of 0. The baseline is
recorded on that commit, so before and after run the same instrumented code.

**What the commit adds (nothing on screen changes):**
- `KinoPubLogging`: `Perf.signposter` (`OSSignposter`, subsystem = bundle id, category `perf`), always on.
  Intervals `home.firstShelves`, `shelf.load` (message = shelf kind), `title.open`, `player.open` (only with
  `FIXTURE_VIDEO`); event `downloads.regroup` in `DownloadsCatalog.libraryEntries`.
- DEBUG fixtures: `-fixtureScale N` (catalog, bookmark folder and downloads repeated to N × 12 items, marks by
  `id % 12`); `-fixtureDownloadProgress YES` — one fake active download inside `DownloadsCatalog` that moves 1%
  every 0.3 s and bumps `progressTick`, i.e. the real progress path (step G reuses it).
- `KinoPubAppleClientUITests/PerformanceTests.swift` (XCTest metrics), `PerfTraceScenarios.swift` (scenarios for
  xctrace, start on the Darwin notification `com.iudovenko.kinopub.perf.go`), `KinoPubTVUITests/TVPerformanceTests.swift`,
  `KinoPubMacUITests/MacPerformanceTests.swift`; `scripts/perf-run.sh`, `scripts/perf-trace.sh`,
  `scripts/perf-compare.swift`; `build/` in `.gitignore`.

**Build:** Debug (the fixtures are DEBUG-only) with `SWIFT_OPTIMIZATION_LEVEL=-O` on the xcodebuild command
line, own `-derivedDataPath build/perf/dd` (spike: does it reach the SwiftPM packages). Main device: iPad
simulator (iOS 27.2); iPhone 17 Pro (iOS 26.0) is its own series. All runs offline: `-seedFixtures YES
-simulateHTTPStatus 500 -fixtureCatalog YES -fixtureImages YES -fixtureScale 20`; every run asserts the same
`main.reco.source.*`.

**Primary metrics are counts** (deterministic on a simulator):
- SwiftUI body updates of `ContentItemView`, `PosterShelf`, `AppChrome`, Downloads rows — `xctrace record
  --template SwiftUI`, read with `xctrace show --track SwiftUI --summary "Summary: All Updates"` (names taken
  from `xctrace toc` of the first trace), 3 traces per scenario;
- `downloads.regroup` events per 15 s of the fake download; `-LogForEachSlowPath YES` warnings on Discover,
  Library, Downloads.

**Secondary (times):** scrolling / hitches (`XCTOSSignpostMetric.scrollingAndDecelerationMetric`,
`XCTHitchMetric` — on a simulator only if populated), launch (`XCTApplicationLaunchMetric`), CPU / memory,
our intervals (`XCTOSSignpostMetric(subsystem:category:name:)`). 5 iterations (+1 warm-up) × 3 runs.

**Scenarios:** launch; Home scroll; Discover scroll; catalog grid; series page scroll; Bookmarks grid;
Downloads with the fake download (15 s idle); **title push / pop ×10 and tab switch ×10 — the B scenarios**
(`AppChrome` rebuilding the environment closures); «Метки на постерах» off / on ×3 — reference only (it
legitimately redraws every poster, before and after B). TV: launch, memory, intervals, SwiftUI trace of focus
moves along shelves. Mac (real hardware): launch, CPU, memory, intervals, SwiftUI trace on the host.

**Noise:** same simulator, erased and booted before a series, one warm-up launch, status bar overridden, no
parallel tests, Mac on power and idle, no Xcode / runtime updates during the round. Reported as median
[min–max]. Real difference: counts > 5% with the same sign in all traces; times > 10% between medians and
non-overlapping ranges; otherwise noise. Performance tests never fail on numbers (no `.xcbaseline`).

**Storage:** raw `.xcresult` / `.trace` in `build/perf/<label>/` (git-ignored); per-label JSON
(`xcresulttool get test-results metrics`) and the comparison table in `docs/perf/round1/`.

**When:** `before-H` on the step 0.5 commit; after E (ForEach warnings, Bookmarks, catalog grid); after B
(push / pop, tab switch, Home scroll, TV focus); after G (Downloads); full set at the end on iPad, iPhone, TV,
Mac. One device run at the end only with the owner's OK. Effort ≈ 3.5–4 days.

| Metric (iPad sim, -O) | before-H | after-E | after-B | after-G | final |
|---|---|---|---|---|---|
| `ContentItemView` body, push / pop ×10 | | | | | |
| `AppChrome` body, tab switch ×10 | | | | | |
| ForEach slow-path warnings | | | | | |
| `downloads.regroup` / 15 s | | | | | |
| CPU, Downloads 15 s | | | | | |
| Home scroll: duration / hitch ratio | | | | | |
| Launch → `home.firstShelves` | | | | | |

## Per step

| Step | Change | How it is tested |
|---|---|---|
| H | Dead code out of KinoPubUI (`KinoPubButton*`, `ProgressButton`, `Image+CenterCropped`, `PosterStyle` modifier) | All four platforms build; KinoPubUI tests; screenshot diff 0. |
| A | ё = е in local filters only (recent-search suggestions, genre / country lists of the filter, collections filter). Only ё is folded (not й/и). | **First** the API: what `/v1/genres`, countries and collections return, and whether a local filter actually misses «Ёлки» for «елки». If nothing is missed, the step is dropped. Then `TextMatchTests` (Backend): ё/е both ways, case, й ≠ и, empty query; iPhone UI test: type «елки» in the genre filter search → the «ё» entry is listed. |
| C | `motionTransition` (KinoPubUI): a fade instead of a slide / zoom when Reduce Motion is on | DEBUG launch argument `-forceReduceMotion YES` (sets the environment value at the root). UI test: the offline banner and the resume bar still appear and disappear with it on and off. The look of the motion is checked by eye on the iPad simulator, once, with a screen recording. |
| I | Deprecated API replaced 1:1 (`foregroundStyle`, `Task.sleep(for:)`, `#Preview`, `scrollIndicators`, overlay closures, `@Entry`, `toolbarVisibility`, `Text` interpolation, History ids) | Screenshot diff 0 on all platforms. Mac: scroll bars on shelves with a mouse attached and «Show scroll bars: Always» (if they show, `.never`). VoiceOver label of the sign-in code (`auth.code`) unchanged — the auth UI test reads it. The `Localizable.xcstrings` diff after a build is empty. |
| D | `@MainActor` on `NavigationState`, `ErrorHandler`, `MainHazeScroll`, `PlayerSessions` | Builds with no new warnings; full UI suites; Mac player windows open and close (`sessions`). |
| E | Constant row shape in lazy lists: `PosterShelf` (hoisted `if`), Bookmarks grid, Downloads grid (`VStack` cell). The Downloads `List` waits. | `-LogForEachSlowPath YES` warnings gone; Bookmarks / Downloads UI tests (identifiers unchanged); screenshot diff 0. |
| B | `watchStatus`, `titleNavigation`, `posterContextActions` in the environment become Equatable values (no closures) | KinoPubUI tests: equality (same source equal, different not), `hidingWatched`, menus with and without a handler; `TitleActionsTests` with a spy navigator. UI: poster marks shown and spoken, «Новые серии» without ✓, long-press menus on Home / Bookmarks / Downloads / a pushed screen, «В закладки» opens the folder sheet. By hand: «Метки на постерах» off → marks gone, on → back. Perf: xctrace run above. |
| G | Downloads: the grouped library is stored, not rebuilt on every progress tick | DEBUG fixture `-fixtureDownloadProgress YES`: an active fixture download that moves 1% every 0.3 s with no network. UI test: its progress text changes, «Приостановить все» stays right, the storage line updates. Perf: xctrace on the Downloads screen during the fake download. One real download on the iPhone at the end, with your OK. |

## Results (2026-12-20)

- **H** done (bd2f0c9): dead code out, all platforms build. Screenshot diff still to run.
- **A** done (2900db8): API check (read-only probe) — genres 0/115 and countries 0/102 have «ё», collections 32/500
  do («режиссёр», «Чёрные», «Бёртон»): the fold is needed. `TextMatch` + 6 tests. UI test still to run.
- **C** done (746a3b7): `motionTransition`, `@ReducesMotion`, `-forceReduceMotion YES`; UI test written, not run.
- **I** done (854974c); xcstrings unchanged after a build. `.never` for scroll indicators (1:1 with
  `showsIndicators: false`, also on a Mac with «always show scroll bars»).
- **D** done (591da0a): no new warnings.
- **E** dropped: `-LogForEachSlowPath YES` printed nothing (console and unified log) on Home, Bookmarks and
  Downloads with fixtures on the iPad simulator; the rows already make one view each (`if/else`, `switch`), so the
  change would only risk a visual difference.
- **G** done (20bd06f): the grouped library is stored; on the iPad simulator with `-fixtureDownloadProgress YES`
  `downloads.regroup` fired 0 times in 15 s of ticks (2 at launch) while the row and the storage line moved.
  UI test written, not run.
- **B** done: `WatchStatusMarks` (source + `hidingWatched`), `TitleNavigation` (weak `TitleNavigator`),
  `PosterContextActions` (`PosterBookmarking`; the unused `additional` / `PosterContextAction` removed) — Equatable
  by object identity. KinoPubUITests 84 pass (new: WatchStatusMarksTests 3, PosterContextActionsTests 3,
  TitleActionsTests +2 with a spy navigator). Home with fixtures: 0 changed pixels below the tab bar against the
  shot taken before. The 3 closures left (`continueOpen`, `openShowFromPlayer`, `closePlayer`) went in a follow-up
  (design on Opus): readers call `NavigationState.play(_:content:)` (a «Продолжить» item), the Mac player window's ✕
  calls its own `dismissWindow`, and «Страница сериала» pushes onto the player window's own `NavigationState`, which
  `MacPlayerWindow` watches and hands to the main window (`pendingShow`). New UI tests: iPad «Все» row ▶, TV hero
  «Продолжить», Mac ✕ and «Страница сериала» (fails when the hand-over is taken out). No unit tests: no app-hosted
  logic target sees these types.
- **Checks after the round (20.12.2026, evening):**
  - Perf: `docs/perf/round1/README.md` — before (`d200d78`) vs after on the iPad simulator, 3 runs each: Downloads
    idle with a moving download −47 % CPU instructions, −25 % cycles (G); launch, first shelves, Home scroll, title
    open unchanged.
  - UI suites with the 50-min fixture video: iPad DesignFixtureTests all pass (C's and G's new tests included);
    iPhone 17 Pro PhoneLayoutTests + DesignFixtureTests 50 pass, the 2 left fixed and passing alone; TV 32 pass;
    Mac KinoPubMacUITests 6/6, the «Продолжить с X» player-window test included. Snapshots: iPad 9/9 ×3,
    iPhone / Duo / TV / Mac all pass.
  - The failures found were in the tests, and the ones checked on `d200d78` failed there too: index-based Back taps
    (the iPad's first bar button is the sidebar toggle), the iPhone suite run with the device on its side, a stale
    label read after `Thread.sleep`, the TV resume test without its video, Mac smoke tests restoring a state with no
    window, a stored «Вам может понравиться» filter in the iPad reference. No app code changed for them.
  - Before vs after: the code before H (`d200d78`) with today's tests and references passes ScreenSnapshotTests on the
    iPad 9/9, iPhone 9/9, Duo 9/9 and TVScreenSnapshotTests 8/8 (precision 0.99, perceptual 0.97): the round changed
    nothing visible. The Mac is not comparable this way: the old code opens the window 14 px (2x) lower, so the
    references do not match by size.
  - After the follow-up (21:30–23:30): iPad DesignFixtureTests + ScreenSnapshotTests 64/64; Mac KinoPubMacUITests +
    MacScreenSnapshotTests 15/15; TV suite 34 passed, 1 skipped (live tour); Duo snapshots 9/9 (third clean run);
    iPhone 17 Pro PhoneLayoutTests + DesignFixtureTests + ScreenSnapshotTests 62 passed, 6 skipped, 2 failed — both
    fail on `d69cb22` and the second on `d200d78` too, so not from the round: `testSeeAllListFitsTheScreen` reads the
    account (now skips when the session expired, as does `testDiscoverFirstShelfStartsBelowTheKindsBar`); `testResumeOfferGoesAwayOnItsOwn` — on the iPhone 17 Pro simulator
    (iOS 26.0) the fixture video stays black, so the 8 s of playback the offer waits for never come (passes on the iPad
    and the Mac; on fe1496f it also passes on the iPhone Duo simulator, so it is this simulator, not the phone
    layout). Cause found: the fixture video was H.264 High 4:4:4 (yuv444p), which the iOS 26.0 simulator's decoder
    refuses (`VRP signalled err=-12852`); the iOS 27.2 runtimes (iPad, Duo) decode it. Real kino.pub streams are
    4:2:0, so this is not an app bug. Make the fixture 4:2:0:
    `ffmpeg -i in.mp4 -c:v libx264 -pix_fmt yuv420p -profile:v high -c:a copy -movflags +faststart fixture.mp4`;
    with it the test passes on the iPhone 17 Pro (iOS 26.0); PhoneLayout + DesignFixture + Snapshots there: 61 passed,
    9 skipped (live-account tests, session expired), 0 failed. Closed.
  - Also open: `-openURL kinopub://play/990001?season=2&episode=1` at launch opens nothing with the fixtures (Home on
    the iPhone, no player window on the Mac), while `kinopub://item/…` works.
  - Reviews before the release (21.12.2026, Opus): code review of the round — no app bugs; test gaps closed (the Mac
    «Страница сериала» test now also checks the push in the main window, verified by breaking it; the iPad episodes
    panel must have «Готово»; `-forceReduceMotion` reaches the Mac player window). Step A note: «ё» folding only acts
    on recent searches and 1–2-letter collection filters; longer queries go to the server as typed. Design review:
    fixed before the release — one «Продолжить · С2 · Э4» label on every device (VoiceOver keeps «сезон 2, серия 4»),
    the phone Home bar backed once scrolled («Главная» over the shelf titles), the Duo Continue shelf clipped at the
    tab rail, black icons on focused TV header buttons (the bookmark vanished), a smaller TV Home hero (450 pt, the
    Continue row on screen at launch). The Mac is left out of the release (no search, sidebar accent, «KinoPub» in
    the toolbar: Mac plan steps not done).
  - The iPhone simulator's session has expired (live tests skip there).

## Order

Snapshots (step 0) → performance baseline (step 0.5) → H → A (after the API check) → C → I → D → E → B → G. One commit per step, each pushed to `develop`
after its checks pass. Release only after the whole round and a screenshot review by you.
