---
name: swiftui-liquid-glass
description: Reviews and implements Liquid Glass in KinoPub (glass button styles, glassEffect, GlassEffectContainer, safeAreaBar, toolbar shared backgrounds, enclosed SF Symbols). Invoke manually with /swiftui-liquid-glass.
disable-model-invocation: true
license: MIT
metadata:
  author: Florian Schweizer (FloWritesCode)
  source: https://github.com/FloWritesCode/fwc-swiftui-skills (commit 37a2923, 2026-12-19), skills/swiftui-liquid-glass, trimmed for KinoPub
---

# SwiftUI Liquid Glass

Use native Liquid Glass APIs. Do not recreate the effect with materials, blurs, or shadows.

## Core rules

1. **Don't build custom Liquid Glass** through adding backgrounds, outlines, blurs and shadows.
2. **Buttons — style**: use `.buttonStyle(.glass)` for non-colored buttons, and `.buttonStyle(.glassProminent)` for tinted buttons. `.glassProminent` supports `.tint()`, but this can only be a color (not a gradient).
3. **Buttons — shape**: use `.buttonBorderShape()` instead of applying a shape to the button label by hand.
4. **Buttons — padding**: the glass button styles add internal padding inside the glass shape (upstream measures roughly 13pt); keep this in mind when matching designs.
5. **Custom views**: use `.glassEffect(.regular, in: ...)` to embed custom Views inside liquid glass containers.
6. **Grouped glass**: use `GlassEffectContainer` when multiple liquid glass elements are next to each other. It adds a liquid merge effect when the elements grow / touch each other.
7. **Scrolling**: be careful with liquid glass inside ScrollView and List (anything that scrolls) — see the KinoPub exceptions.
8. **Bottom bars**: when anchoring a liquid glass View to the bottom of the screen, prefer `.safeAreaBar(edge: .bottom)` over a VStack or `.overlay()`. safeAreaBar adds a subtle blur effect behind its content.
9. **Toolbar items — no glass**: navigation bar and window toolbar items get a shared Liquid Glass background by default. For items that should **not** show the glass capsule (plain icons, custom labels, status text, logos), apply `.sharedBackgroundVisibility(.hidden)` on the **`ToolbarItem`**, not on the inner view.
10. **SF Symbols — no pre-enclosed symbols**: do not use pre-enclosed SF Symbol variants (such as `plus.circle`, `xmark.circle.fill`, or `trash.circle`) inside Liquid Glass buttons or containers. The glass shape already acts as the container. Use base symbols (`plus`, `xmark`, `trash`) and let `.buttonBorderShape()` or the glass container define the enclosing shape.

## Decision tree

```
Need a button?
├─ Neutral / secondary → .buttonStyle(.glass)
└─ Tinted / primary    → .buttonStyle(.glassProminent).tint(someColor)

Icon in a glass button / surface?
└─ Plain unenclosed symbol (e.g. "plus", not "plus.circle") — glass provides enclosure

Need a custom non-button surface (chip, badge, card)?
└─ .glassEffect(.regular, in: shape) on the view content

Multiple glass elements nearby?
└─ Wrap in GlassEffectContainer(spacing: ...) { ... }

Fixed bottom toolbar / action bar?
└─ .safeAreaBar(edge: .bottom) { ... }  — not VStack + overlay

Toolbar item without glass background?
└─ ToolbarItem { ... }.sharedBackgroundVisibility(.hidden)
```

## Review checklist

- [ ] No hand-rolled blur/material glass imitations
- [ ] Buttons use `.glass` or `.glassProminent` with `.buttonBorderShape()`
- [ ] Design spacing accounts for the internal button padding
- [ ] Custom surfaces use `.glassEffect(.regular, in: ...)` (`.interactive()` when tappable)
- [ ] Adjacent glass wrapped in `GlassEffectContainer`
- [ ] Bottom chrome uses `.safeAreaBar(edge: .bottom)`
- [ ] Toolbar items without glass use `.sharedBackgroundVisibility(.hidden)` on `ToolbarItem`
- [ ] No pre-enclosed SF Symbols in glass buttons

Patterns, morphing transitions (`glassEffectID`, `glassEffectUnion`), container spacing and toolbar details: [reference.md](reference.md).


## KinoPub exceptions (these override the rules and reference.md)

- Deployment target is 26.0 on every platform: no `#available(iOS 26, *)` checks and no pre-26 fallbacks (the upstream fallback section is left out).
- The mockups win. Where a mockup puts glass on scrolling content (poster / episode / Continue cards, chips in shelves, search pills), keep it; rule 7 is a performance note — report glass in scrolling rows only with evidence (xctrace, visible shimmer), not as a rule violation.
- Sizes, radii and paddings come from the mockups and live in `ChromeMetrics`; do not report them, and do not "fix" a matched design to the ~13pt padding.
- Dark only. Accent is white with a little green; «+N» badges are not green. Do not introduce colored `.tint()` beyond the mockups.
- Shared screens plus thin adapters: glass differences per platform (tvOS focus glass, Mac window toolbars) go into `ChromeMetrics` / `PlatformAdapters.swift`, not `#if os` inside screen bodies. On tvOS, focused controls already render with glass (see swift-focusengine-pro); on Apple TV 4K 1st gen and older the glass look is not carried forward.
- `.material` backgrounds that a mockup asks for (non-glass surfaces) are fine; rule 1 is about faking glass, not every material.
- Changes in a review round must not change the screen: compare screenshots before and after.
- Overlap: `swiftui-pro` covers deprecated API and data flow; this skill covers glass only.
