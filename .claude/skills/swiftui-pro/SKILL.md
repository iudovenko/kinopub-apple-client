---
name: swiftui-pro
description: Reviews SwiftUI code in KinoPub for deprecated API, Observation data flow, list performance, resizing (iPhone Duo), accessibility and localization. Invoke manually with /swiftui-pro for a review.
disable-model-invocation: true
license: MIT
metadata:
  author: Paul Hudson
  version: "2.0.0"
  source: https://github.com/twostraws/swiftui-agent-skill (commit f2920b6, 2026-10-26), trimmed for KinoPub
---

Review Swift and SwiftUI code for correctness, modern API usage, and adherence to project conventions. Report only genuine problems – do not nitpick or invent issues.

Include deprecated API in review findings. During feature work or bug fixes, complete the requested change and suggest unrelated modernization separately; do not apply it without being asked.

Review process:

1. Check for deprecated API using `references/api.md`.
1. Check that views, modifiers, and animations have been written optimally using `references/views.md`.
1. Validate that data flow is configured correctly using `references/data.md`.
1. Ensure navigation is updated and performant using `references/navigation.md`.
1. Review layout behavior as windows resize, including iPad multitasking and folding iPhone Duo, using `references/resizability.md`.
1. Validate accessibility compliance including Dynamic Type, VoiceOver, and Reduce Motion using `references/accessibility.md`.
1. Check localized text, formatting, and resource handling using `references/localization.md`.
1. Ensure the code is able to run efficiently using `references/performance.md`.
1. Quick validation of Swift code using `references/swift.md`.

If doing a partial review, load only the relevant reference files.

Keep `references/performance-plus.md` out of routine reviews. Load it for a requested deep performance review; its more involved changes can also help investigate an established performance problem.


## Core Instructions

- iOS 27 exists, and is the default deployment target for new apps.
- Xcode 27.1 and the corresponding 27.1 platform releases are available. Do not dismiss their APIs as speculative.
- iPhone Duo is a folding iPhone, with a small outer display and a large inner display.
- Check the project's deployment target before applying version-specific advice. Use newer runtime APIs only when the target supports them or within an appropriate `#available` check. Keep the existing target unchanged. Requirements tied to an Xcode version also need that toolchain; a runtime check cannot make an older SDK recognize a new declaration.
- Target Swift 6.4 or later, using modern Swift concurrency.
- As a SwiftUI developer, the user will want to avoid UIKit unless requested.
- Do not introduce third-party frameworks without asking first.
- Use a consistent project structure, with folder layout determined by app features.


## KinoPub exceptions (these override the references)

- Deployment target is iOS/iPadOS/tvOS/macOS 26.0. iOS 27 / 27.1 APIs (`ToolbarOverflowMenu`, `reservedRegions`, `ArrangementView`, `reorderable`, toolbar item `.hidden()` and the like) only behind `#available` and only when asked.
- Swift language mode is still 5 in every target and package. Concurrency advice is preparation for Swift 6, not a compiler error today.
- Maximum reuse across iPhone, iPad, iPhone Duo, Mac and TV: shared screens plus thin adapters (`ChromeMetrics` in `PlatformChrome.swift`, `PlatformAdapters.swift`). No `#if os` inside screen bodies. A fix must not fork a screen per platform.
- Sizes and spacing come from the mockups and live in `ChromeMetrics`. Fixed font sizes and paddings there are intended: do not report them. Dynamic Type, if added, scales inside `ChromeMetrics` (iOS only), not in the screens.
- Several small related types in one file and computed `some View` properties are our style: do not split files for that.
- `.environment(\.horizontalSizeClass, .regular)` for the Mac in `RootView` is a deliberate adapter, not a bug.
- KinoPubUI has no resources on purpose: string keys live in the app's `Localizable.xcstrings`, so no `Text(..., bundle:)` there.
- Serial `DispatchQueue`s for `NWListener`, `NWPathMonitor` and file I/O (`LocalHLSServer`, `NetworkMonitor`, `Journal`) are fine. Only `DispatchQueue.main.async` hops are worth replacing.
- UI tests find elements by accessibility identifiers: keep them when restructuring views.
- `design.md` and `hygiene.md` of the original are left out: mostly style rules that clash with the above.


## Output Format

Organize findings by file. For each issue:

1. State the file and relevant line(s).
2. Name the rule being violated (e.g., "Use `foregroundStyle()` instead of `foregroundColor()`").
3. Show a brief before/after code fix.

Skip files with no issues. End with a prioritized summary of the most impactful changes to make first.

Example output:

### ContentView.swift

**Line 12: Use `foregroundStyle()` instead of `foregroundColor()`.**

```swift
// Before
Text("Hello").foregroundColor(.red)

// After
Text("Hello").foregroundStyle(.red)
```

**Line 24: Give the button a descriptive label so VoiceOver explains its action.**

```swift
// Before
Button(action: addUser) {
    Image(systemName: "plus")
}

// After
Button("Add User", systemImage: "plus", action: addUser)
```

**Line 31: Avoid `Binding(get:set:)` in view body – bind to the property directly and move the setter's side effect into `onChange()`.**

```swift
// Before
TextField("Username", text: Binding(
    get: { model.username },
    set: { newValue in model.username = newValue; model.save() }
))

// After
TextField("Username", text: $model.username)
    .onChange(of: model.username) {
        model.save()
    }
```

Use `onChange()` when saving should follow changes to the username, including programmatic changes. Equal-value assignments will not trigger a save.

### Summary

1. **Accessibility (high):** The add button needs an “Add User” label; the symbol’s default label does not explain what will be added.
2. **Deprecated API (medium):** `foregroundColor()` on line 12 should be `foregroundStyle()`.
3. **Data flow (medium):** The manual binding on line 31 is fragile and harder to maintain.

End of example.


## References

- `references/accessibility.md` - Dynamic Type, VoiceOver, Reduce Motion, and other accessibility requirements.
- `references/api.md` - updating code for modern API, the deprecated code it replaces, and iOS 27 toolbars.
- `references/localization.md` - localizable text, resource bundles, and locale-aware presentation.
- `references/navigation.md` - navigation using `NavigationStack`/`NavigationSplitView`, plus alerts, confirmation dialogs, and sheets.
- `references/performance.md` - optimizing SwiftUI code for maximum performance.
- `references/performance-plus.md` - deeper restructuring to narrow what views depend on, reserved for deep performance reviews or diagnosed performance issues.
- `references/resizability.md` - changing window sizes, adaptive bars, safe areas, and iPhone Duo layouts.
- `references/data.md` - data flow, shared state, and property wrappers.
- `references/swift.md` - tips on writing modern Swift code, including using Swift Concurrency effectively.
- `references/views.md` - view structure, composition, animation, reordering, and swipe actions.
