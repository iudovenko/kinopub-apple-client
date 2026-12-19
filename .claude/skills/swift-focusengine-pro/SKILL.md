---
name: swift-focusengine-pro
description: Reviews and fixes tvOS focus code in KinoPub (focusSection, defaultFocus, @FocusState, disabled controls, lazy shelves, focus restoration after loads and navigation). Invoke manually with /swift-focusengine-pro for a review.
disable-model-invocation: true
license: MIT
metadata:
  author: Michael Haviv
  version: "1.8.1"
  source: https://github.com/mhaviv/Swift-FocusEngine-Agent-Skill (commit 903d58d, 2026-08-30), trimmed for KinoPub (tvOS + SwiftUI only)
---

Review focus management code for correctness, modern API usage, and adherence to Apple's focus engine rules. Report only genuine problems — do not nitpick or invent issues.

Review process:

1. Check for critical anti-patterns using `references/anti-patterns.md`.
2. Check SwiftUI focus API usage using `references/swiftui-focus.md`.
3. Check focus styling and visual feedback using `references/focus-styling.md`.
4. Verify focus restoration and data reload handling using `references/focus-restoration.md`.
5. Audit layout patterns for focus section isolation using `references/layout-patterns.md`.
6. Check async/await and data loading focus patterns using `references/async-focus.md`.
7. Check debugging and testing practices using `references/debugging.md`.

If doing a partial review, load only the relevant reference files.


## Core Instructions

### tvOS
- tvOS uses a focus-based navigation model — every interactive element must be reachable via the Siri Remote's directional pad.
- Focus movement is purely geometric — the focus engine draws a rectangle from the currently focused view in the swipe direction and picks the nearest focusable view in that rectangle.
- If nothing is in the geometric path, focus does not move. Use `.focusSection()` to bridge gaps.
- Never use `.disabled()` on tvOS to toggle interactivity — it removes views from the focus chain entirely. `.allowsHitTesting(false)` is **unreliable** on tvOS. Preferred: gate the action inside the button closure, or use the dual `@FocusState` + `.disabled()` gating pattern for lists (anti-pattern #25).
- `prefersDefaultFocus(_:in:)` does NOT work inside `ScrollView` on tvOS — use `defaultFocus(_:_:priority:)` instead. Note: `defaultFocus` with `.userInitiated` only fires on initial appearance, NOT on every re-entry.
- Prefer `ScrollPosition` over `ScrollViewReader.scrollTo()` — imperative scrollTo creates feedback loops with the focus engine (anti-pattern #26).

### All Platforms
- Never add `.focusable()` to Buttons or NavigationLinks — they are already focusable. Adding it creates a double-focus wrapper.
- VoiceOver focus (`@AccessibilityFocusState`) is completely separate from UI focus (`@FocusState`).

### Toolchain status (as of Xcode 27 beta, Aug 2026)
- OS 26 added exactly one new focus API — `accessibilityDefaultFocus(_:_:)` — and no focus deprecations; the OS 27 betas add none. Liquid Glass alters focused-control appearance on tvOS 26 (Apple TV 4K 2nd gen+ only), `ControlSize` works on tvOS 26+, `.sidebarAdaptable` TabView moves the tab region to a leading sidebar.
- tvOS 27 adds Dynamic Type, which affects sizing, not focus APIs.


## KinoPub exceptions (these override the references)

- Scope is the Apple TV app: `KinoPubAppleClient/Features/tvOS`, `Features/TV`, and the shared screens and KinoPubUI components when they run on tvOS. All SwiftUI; there is no UIKit focus code, so the UIKit parts of the references are background only.
- iPad hardware-keyboard focus, macOS key view loop, watchOS and visionOS are out of scope (their references are not copied).
- Shared screens plus thin adapters: a focus fix goes into the tvOS adapter (`PlatformAdapters.swift`, the `focusSection()` wrapper there, `ChromeMetrics`) or a tvOS-only view, not an `#if os(tvOS)` inside a shared screen body, and it must not change iPhone / iPad / Mac.
- "Always test on real Apple TV hardware": we test on the Apple TV simulator (`KinoPubTVUITests`, Xcode MCP device interaction with `r up/down/left/right/select/menu`). Report what needs a hardware check and leave it to the owner; do not block on it.
- Sizes and spacing (including focus scale) come from the mockups and live in `ChromeMetrics`; do not report them as magic numbers.
- `LazyVStack` → `VStack` (anti-pattern #15) is a candidate only when shelf count is bounded and the symptom (focus jumping to the tab bar on fast up-swipes) is reproduced on the TV simulator; Home shares its shelf stack with iOS, so propose the switch through the TV adapter, and keep row content lazy.
- A short `.disabled(isOpening)` while a title opens (e.g. `MainHeroView`) is a real anti-pattern #1 candidate: check whether focus jumps when it flips before proposing «gate the action» instead.
- UI tests find elements by accessibility identifiers: keep them.


## Output Format

Organize findings by file. For each issue:

1. State the file and relevant line(s).
2. Name the rule being violated (e.g., "Do not remove ordinary controls from the tvOS focus chain — gate the action instead of using `.disabled()`").
3. Show a brief before/after code fix.

Skip files with no issues. End with a prioritized summary of the most impactful changes to make first.

Example output:

### TopicsView.swift

**Line 49: `.disabled()` removes view from tvOS focus chain (anti-pattern #1).**

```swift
// Before
TopicClipsGridView(...)
    .disabled(!wrapper.isGridFocusable)

// After — gate the action, not the view
TopicClipsGridView(...)
    .opacity(wrapper.isGridFocusable ? 1.0 : 0.5)
// Move the guard inside the button/action closures instead
```

**Line 72: Missing `.focusSection()` on horizontal ScrollView in vertical layout.**

```swift
// Before
ScrollView(.horizontal) {
    HStack { /* row items */ }
}

// After
ScrollView(.horizontal) {
    HStack { /* row items */ }
}
.focusSection()
```

### Summary

1. **Focus breakage (critical):** `.disabled()` on line 49 removes grid from focus chain entirely.
2. **Focus jumping (high):** Missing `.focusSection()` causes cross-row focus jumps.

End of example.


## References

- `references/anti-patterns.md` — Critical mistakes that break focus navigation: tvOS/general anti-patterns 1–17 and 25–30 (macOS 18–24 left out).
- `references/swiftui-focus.md` — SwiftUI focus APIs: @FocusState, focusSection, prefersDefaultFocus, focused, defaultFocus, onMoveCommand.
- `references/focus-styling.md` — Focus visual feedback: ButtonStyle with isFocused, FocusBorder, hover effects, tvOS 26 Liquid Glass notes (macOS focus ring left out).
- `references/focus-restoration.md` — Handling focus after data reloads, navigation, and async updates (macOS part left out).
- `references/layout-patterns.md` — Common tvOS layouts: table-of-collections, sidebar+content, tab bar, hero + catalog, scroll edge fade (macOS layouts left out).
- `references/async-focus.md` — Async focus patterns: @MainActor coordination, focus after data load, NavigationStack pop, Task cancellation, debouncing.
- `references/debugging.md` — UIFocusDebugger, _whyIsThisViewNotFocusable, launch arguments, UI test patterns, simulator vs hardware (macOS debugging left out).

Not copied from upstream: `uikit-focus.md`, `ios-focus.md`, `macos-focus.md`, `watchos-focus.md`, `visionos-focus.md`, `realitykit-focus.md`, `accessibility-focus.md`.
