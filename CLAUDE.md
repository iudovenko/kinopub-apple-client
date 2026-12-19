# KinoPub — notes for coding agents

SwiftUI client for kino.pub (kino.watch): iOS / iPadOS (incl. foldable iPhone Duo), tvOS and macOS 26, Liquid Glass,
dark only. Plans and status: `docs/ROADMAP.md`, specs in `docs/specs/`.

## Project rules (they win over any skill, Apple's included)

- **Deployment target 26.0** on every platform. iOS 27 / 27.x APIs only behind `#available` and only when asked.
- **Swift 5 language mode** in every target and package (no default actor isolation, no upcoming features).
  Swift 6 advice is preparation, not a compiler error today; the Swift 6 move is postponed.
- **Maximum reuse across platforms:** shared screens plus thin adapters — `ChromeMetrics` / `PlatformChrome`
  (`KinoPubUI`) and `PlatformAdapters.swift`. No `#if os` inside screen bodies; never fork a screen per platform.
- **Mockups decide sizes and look.** Fixed font sizes, paddings and glass placement in `ChromeMetrics` are intended.
  Dynamic Type, if added, scales inside `ChromeMetrics` (iOS only).
- **KinoPubUI has no resources:** string keys live in the app's `Localizable.xcstrings`; no `Text(..., bundle:)`.
  `Localizable.xcstrings`: keys are not sorted — insert new keys next to related ones, keep the file's formatting
  (2-space JSON, no trailing newline).
- **No third-party runtime dependencies.** Test-only ones need the owner's OK.
- Serial `DispatchQueue`s for networking and files (`LocalHLSServer`, `NetworkMonitor`, `Journal`) are fine.
- Several small related types per file and computed `some View` properties are our style.
- `.environment(\.horizontalSizeClass, .regular)` for the Mac in `RootView` is a deliberate adapter.
- UI tests find elements by accessibility identifiers: keep them when restructuring views.

## Working

- Branches: `main` = releases (tags `vX.Y`), all work on `develop`. Never push `main` or tags without the owner.
- Bundle id `com.iudovenko.kinopub`, team `R5SC799T8X`.
- Tests: package tests with `swift test`; UI tests on simulators (schemes `KinoPubAppleClient`, `KinoPubTV`,
  `KinoPubMac`). Always with a timeout; check that tests actually executed. Tests against the real account are
  read-only (`-readOnlyAccount YES`): no watch marks, bookmark changes, logout or deletes.
- Logs never show tokens or secrets (`Redactor`); do not paste them anywhere.

## Skills

Manual only, invoke by name: `/swiftui-pro`, `/swift-concurrency-pro`, `/swift-focusengine-pro` (tvOS focus),
`/swiftui-liquid-glass`. Apple's Xcode skills (`swiftui-specialist`, `swiftui-whats-new-27`, `xctrace`,
`device-interaction`, `app-resizability`) are exported locally into `.claude/skills/apple-*` (git-ignored):
`xcrun agent skills export --output-dir <dir>`, then mark them `disable-model-invocation: true`; redo after an Xcode
update.
