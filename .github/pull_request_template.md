<!-- Pull requests go to `develop`; `main` holds releases only. Project rules: CLAUDE.md. -->

**What and why**

**Platforms touched**
- [ ] iPhone  - [ ] iPad  - [ ] foldable iPhone  - [ ] Apple TV  - [ ] Mac

**Checks**
- [ ] `swift test` in the packages I changed (Executed N tests, 0 failures)
- [ ] UI tests on the platforms I touched (schemes `KinoPubAppleClient`, `KinoPubTV`, `KinoPubMac`)
- [ ] Visual changes: before/after screenshots below, snapshot references re-recorded
- [ ] Tests stay read-only on a real account (`-readOnlyAccount YES`); no tokens in logs or screenshots
- [ ] No new third-party runtime dependencies; one screen for all platforms (adapters in `ChromeMetrics` /
      `PlatformAdapters`, no `#if os` in screen bodies)

**Screenshots (before / after)**
