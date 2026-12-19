# SwiftUI review, round 1: what changes and how we test it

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

**Performance proof** (steps B, E, G are about redraws, a screenshot cannot show them):
- `xcrun xctrace record --template SwiftUI` on the iPad simulator over one scripted run
  (a UI test: open Home, open Discover, toggle «Отметки на постерах», open a title, back), before and
  after; we compare the number of body updates of `ContentItemView` / `PosterShelf` rows.
- `-LogForEachSlowPath YES` on Discover, Library and Downloads: the slow-path warnings for the changed
  `ForEach`es must disappear.

## Per step

| Step | Change | How it is tested |
|---|---|---|
| H | Dead code out of KinoPubUI (`KinoPubButton*`, `ProgressButton`, `Image+CenterCropped`, `PosterStyle` modifier) | All four platforms build; KinoPubUI tests; screenshot diff 0. |
| A | ё = е in local filters only (recent-search suggestions, genre / country lists of the filter, collections filter). Only ё is folded (not й/и). | **First** the API: what `/v1/genres`, countries and collections return, and whether a local filter actually misses «Ёлки» for «елки». If nothing is missed, the step is dropped. Then `TextMatchTests` (Backend): ё/е both ways, case, й ≠ и, empty query; iPhone UI test: type «елки» in the genre filter search → the «ё» entry is listed. |
| C | `motionTransition` (KinoPubUI): a fade instead of a slide / zoom when Reduce Motion is on | DEBUG launch argument `-forceReduceMotion YES` (sets the environment value at the root). UI test: the offline banner and the resume bar still appear and disappear with it on and off. The look of the motion is checked by eye on the iPad simulator, once, with a screen recording. |
| I | Deprecated API replaced 1:1 (`foregroundStyle`, `Task.sleep(for:)`, `#Preview`, `scrollIndicators`, overlay closures, `@Entry`, `toolbarVisibility`, `Text` interpolation, History ids) | Screenshot diff 0 on all platforms. Mac: scroll bars on shelves with a mouse attached and «Show scroll bars: Always» (if they show, `.never`). VoiceOver label of the sign-in code (`auth.code`) unchanged — the auth UI test reads it. The `Localizable.xcstrings` diff after a build is empty. |
| D | `@MainActor` on `NavigationState`, `ErrorHandler`, `MainHazeScroll`, `PlayerSessions` | Builds with no new warnings; full UI suites; Mac player windows open and close (`sessions`). |
| E | Constant row shape in lazy lists: `PosterShelf` (hoisted `if`), Bookmarks grid, Downloads grid (`VStack` cell). The Downloads `List` waits. | `-LogForEachSlowPath YES` warnings gone; Bookmarks / Downloads UI tests (identifiers unchanged); screenshot diff 0. |
| B | `watchStatus`, `titleNavigation`, `posterContextActions` in the environment become Equatable values (no closures) | KinoPubUI tests: equality (same source equal, different not), `hidingWatched`, menus with and without a handler; `TitleActionsTests` with a spy navigator. UI: poster marks shown and spoken, «Новые серии» without ✓, long-press menus on Home / Bookmarks / Downloads / a pushed screen, «В закладки» opens the folder sheet. By hand: «Отметки на постерах» off → marks gone, on → back. Perf: xctrace run above. |
| G | Downloads: the grouped library is stored, not rebuilt on every progress tick | DEBUG fixture `-fixtureDownloadProgress YES`: an active fixture download that moves 1% every 0.3 s with no network. UI test: its progress text changes, «Приостановить все» stays right, the storage line updates. Perf: xctrace on the Downloads screen during the fake download. One real download on the iPhone at the end, with your OK. |

## Order

H → A (after the API check) → C → I → D → E → B → G. One commit per step, each pushed to `develop`
after its checks pass. Release only after the whole round and a screenshot review by you.
