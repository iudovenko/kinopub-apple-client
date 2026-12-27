# KinoPub for Mac: implementation spec (native variant A)

Mockups: https://claude.ai/artifact/HRhMX7sJZQmYVnkgyNpgJZ (canvas «KinoPub — Mac», boards 0–9).
Target: macOS 26 Tahoe, SwiftUI, Liquid Glass, dark only, Russian UI. Same app target as iOS
(`SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx"` already set for the app target in project.pbxproj).
Status: **approved 16.12.2026, built (steps 1–7, 11 of [mac-architecture.md](mac-architecture.md)); not in a release yet.** Section 0 describes the code as it was before the Mac work.

The А/Б choices are still open until the user picks. Defaults below follow the ★ options.

## 0. State of the macOS code today (what has to change)

| File | Today | Problem |
|---|---|---|
| `App/KinoPubAppleClientApp.swift` | `WindowGroup` + `.frame(minWidth: WindowSize.macos…)` (1280×720) + `.windowResizability(.contentSize)`; `Settings { SettingsView() }` | Minimum too large (board 2 needs 1024×700). `.contentSize` fights free resizing. There is no player window scene and no `.commands`. |
| `App/AppDelegate.swift` (macOS block) | empty `NSApplicationDelegate` | Needs nothing yet. Possibly `applicationShouldTerminateAfterLastWindowClosed = false` and the open-URL handler for kino.pub links. |
| `Features/macOS/Sidebar/Sidebar.swift` | English labels ("Main", "Bookmarks"…); `listRowBackground(Color.KinoPub.accent)` | Labels are not localized. The accent-colored selection breaks the white-accent rule. There is no Обзор / История / folders. |
| `Features/macOS/Sidebar/SidebarNavigationDetail.swift` | `switch` over `NavigationTabs` with `.search, .find → main`, `.profile → ProfileView`, no `.tv` case | Обзор shows Home. **Check that the macOS build compiles at all** (`.tv` is missing from an exhaustive switch). |
| `Features/macOS/Sidebar/SidebarView.swift` | `NavigationSplitView(columnVisibility:)`, `.accentColor(Color.KinoPub.accent)`, auth sheet 600×600 | Mostly fine. Drop `.accentColor` and add `.searchable` + toolbar. |
| `Features/macOS/Settings/SettingsView.swift` | 300×200 `Form` with a single `AlwaysOnTop` toggle | Replace it with the 5-tab Settings (§6). |
| `Custom/WindowSettings.swift` | `alwaysOnTop` sets `.floating` on **all** `NSApp.windows` | It should apply only to player windows (§5). |
| `Features/Player/PlayerView.swift` | `#if os(iOS)` episodes sheet, idle timer, orientation | The macOS window, keyboard and idle assertion are missing (§5). |
| `Features/Root/TabsNavigationView.swift` | `.fullScreenCover(item: $navigationState.player)` is iOS-only | macOS has no player presentation at all. Use `openWindow` (§5). |

## 1. App shell (boards 1, 2)

- `RootView` → `SidebarView` on macOS (already the case).
- `NavigationSplitView` sidebar: column width `min 200, ideal 232, max 280`. Drawn as Tahoe's floating glass sidebar (system default; inset 8, radius ~18).
- Sidebar content (rewrite `Sidebar.swift`, `List(selection:)` with `Section`s):
  - Главная (`house`) → `.main`
  - Обзор (`square.grid.2x2`) → `.search`
  - ТВ (`tv`) → `.tv`, only if `AppFeatureFlags.showTVTabKey`
  - Section «Библиотека»:
    - Закладки → `.bookmarks`
    - Загрузки → `.downloads`, with a `.badge(activeCount)`
    - История → new case `.history` (shows `HistoryView`)
  - Section «Папки»: one row per bookmark folder (`BookmarksCatalog` folders). Selecting one opens that folder. Rows are `.dropDestination(for: MediaItem.ID)` = add to the folder.
  - Bottom (`.safeAreaInset(edge: .bottom)`): «Аккаунт» row with the subscription line (same text as `ProfileView` subscription: `Profile_SubscriptionDaysLeft`). Click → `openSettings()` and select the Аккаунт tab.
  - Selection: system selection, white text on `white.opacity(0.16)`. No accent color. Remove `listRowBackground`.
  - Labels: localized keys (`Home`, `Discover`, `Bookmarks`, `Downloads`, `History`…). Reuse existing tab keys.
- `NavigationTabs`: add `.history`. `.profile` and `.find` are unused on macOS (search lives in the toolbar).
- Detail: each section in its own `NavigationStack` (keep per-section paths in `NavigationState`, as iPad does). Content extends under the sidebar: `.backgroundExtensionEffect()` on Home's haze (`MainHaze`) and on the title page's backdrop.
- Toolbar (per detail): `.navigationTitle` (shown at 15 bold in the toolbar), back/forward via the NavigationStack (⌘[ / ⌘]). Search is global (§4).
- Window: `.defaultSize(1440, 900)`, minimum `960×640`. Change `WindowSize.macos` and drop `.windowResizability(.contentSize)` (use `.automatic`).
- Narrow behavior: below 1100 pt width, set `columnVisibility = .detailOnly` unless the user toggled it manually (track with a flag in `NavigationState`). ⌃⌘S toggles.
- Haze, offline banner and refresh capsule reuse `MainView` as-is. On Mac, pull-to-refresh becomes ⌘R (Вид → Обновить) calling the same reload (`reloadToken`).

## 2. Posters, hover, focus (all grids and shelves)

- Shared poster cell (the one `PosterShelf` / `PosterGrid` use): add `#if os(macOS)` `.onHover`:
  - `scaleEffect(1.04)` + `offset(y: -4)` + shadow (black 55 %, radius 15, y 14), animation `.easeOut(0.15)`.
  - Overlay: black 34 %, centered ▶ button 46 pt (plays immediately through the same path as the «Смотреть» context action), «···» 26 pt top-right opening the same menu as `.standardPosterContextActions` (right-click already gets it through `contextMenu`).
- Keyboard: `.focusable()` + `.focusEffectDisabled()` with our own ring: 3 pt white 90 %, offset 3, radius 15. ←/→ within a shelf, ↑/↓ between shelves (`.onMoveCommand`). Return or ⌘↓ opens; Space plays.
- Shelf scrolling: horizontal `ScrollView` stays. Add ‹ › glass buttons that appear on hovering the shelf's edges (page by the visible width).
- Sizes: poster 146×219, spacing 20, ratings badge as on iPad. `PosterGrid` columns `GridItem(.adaptive(minimum: 140, maximum: 170), spacing: 20)`, row spacing 24.

## 3. Discover (board 3)

- `SearchView` / the Discover screen as on iPad. `DiscoverTypeBar` unchanged. On Mac all 8 segments fit, so disable the scroll mask (it is already only compact).
- Filters ★А: a row of chips under the type bar, one per filter (Жанры, Рейтинг, Год, Страна, Качество). Each chip is a `Button` + `.popover` containing the existing filter section view (the same views the iPad filter sheet uses: genre list with search `Filter_FindGenre`, rating `Filter_KPMin`/`Filter_IMDbMin`, decades `Filter_Decade`, countries, quality). Active chip is white with a short value («Жанры: Драма +1» via `Filter_FirstAndMore`). Changes apply immediately; the trailing «Сбросить (N)» uses `Filter_ResetCount`. Sorting: `Menu` on the right (`Sort_*` keys).
- Б: a single toolbar button «Фильтры · N» (`Discover_FiltersCount`) → one popover holding the whole iPad filter form.
- Shortcuts: ⌥⌘1…⌥⌘8 types (Всё + 7 `MediaType.discoverOrder`), ⇧⌘⌫ reset filters, Esc closes the popover.

## 4. Search (board 4)

- `.searchable(text:, placement: .toolbar, prompt: "Поиск")` attached once to the `NavigationSplitView` detail. While the text is non-empty, the detail shows search results (the existing `SearchModel` + `SearchResultRow`/grid), and the sidebar selection is cleared visually. Esc clears the field. A second Esc / ‹ returns to the previous section.
- ⌘F → `searchFocused = true` (`.searchFocused($isSearchFocused)`, Вид → Найти).
- Empty field: `RecentSearches` chips + the «Сейчас смотрят» shelf.
- Results: type segment (Всё/Фильмы/Сериалы), «Тайтлы» grid (`PosterGrid`), «Люди» chips (→ `PersonFilmographyView`).
- ↓ from the field moves focus to the first result.

## 5. Player window (board 7)

- New scene: `WindowGroup(id: "player", for: PlayerPresentation.ID.self)`, or make `PlayerPresentation` `Codable & Hashable` and use `for: PlayerPresentation.self`. On macOS, `NavigationState.player` setter → `openWindow(id: "player", value: …)` instead of `fullScreenCover` (keep the `playerDidDismiss()` call on window close).
- Window: `.windowStyle(.hiddenTitleBar)`, `.windowToolbarStyle(.unifiedCompact)`, aspect ratio 16:9 (`NSWindow.contentAspectRatio`), size restored per window (`.defaultSize(1280, 720)`). Traffic lights and the centered title (show name + `Player_SeasonEpisode`) fade with the controls after 3 s without mouse movement, and the cursor hides too (`NSCursor.setHiddenUntilMouseMoves`).
- Controls: our glass bar (same model as the iPad overlay, not `AVPlayerView`'s floating controls):
  - time, scrub bar with a thumbnail preview on hover
  - ±10 s, next episode
  - «Серии» button
  - audio/subtitles menu (`Player_Settings_Audio` / `_Subtitles`)
  - speed/quality menu
  - AirPlay (`AVRoutePickerView` in `NSViewRepresentable`)
  - PiP (`AVPictureInPictureController`)
  - full screen (`window.toggleFullScreen`)
- Episodes ★А: `PlayerEpisodesPanel` as a trailing overlay 368 pt wide, glass (`Color(28,28,32).opacity(0.86)`), video keeps playing and is not resized. Б: a horizontal strip above the scrub bar.
- Keyboard (`.onKeyPress` on the player root, plus menu commands):
  - Space play/pause
  - ←/→ ±10 s, ⇧←/⇧→ ±30 s
  - ↑/↓ volume
  - F or ⌃⌘F full screen, Esc exits full screen
  - ⌥⌘P PiP
  - E episodes
  - ⌘→ / ⌘← next/previous episode
  - [ / ] speed
  - C subtitles
  - ⌘W close (position is saved by the existing `PlayerManager+WatchMarks` path)
- Overlays reused as-is: resume capsule (`Player_ResumedAt`), start over, next-episode card (`PlayerManager+UpNext`), sleep timer, end card.
- Sleep: replace `UIApplication.isIdleTimerDisabled` with an `IOPMAssertionCreateWithName(kIOPMAssertionTypeNoDisplaySleep…)` held while `isPlaying` (`#if os(macOS)` in `PlayerView`, next to the iOS line ~70).
- «Плеер поверх всех окон»: `WindowSettings.alwaysOnTop` applies `.floating` to player windows only (find them by scene id / a window identifier), not all `NSApp.windows`.

## 6. Settings window (board 8)

`Settings { MacSettingsView() }` replacing `SettingsView`. `TabView` with `.tabItem { Label(…, systemImage:) }`, fixed width 720, height by content, `Form { }.formStyle(.grouped)`. Toggles: `.tint(.white)` (on = white track; green stays reserved for progress/watched).

Share storage with `ProfileView` through the same `@AppStorage` keys:
- `StreamQualityPreference.defaultsKey`
- `PlayerManager.autoplayDefaultsKey`
- `WatchStatusStore.enabledKey`
- `DownloadQualityPreference.defaultsKey`
- `DownloadManager<DownloadMeta>.wifiOnlyDefaultsKey`
- `AppFeatureFlags.showNewEpisodesKey`
- `AppFeatureFlags.showTVTabKey`

Best approach: extract the bodies of `ProfileView`'s `SettingsGroup`s (Просмотр / Загрузки / Главная / Приложение) into small shared views, so iPad and Mac don't drift.

| Tab | Rows |
|---|---|
| Воспроизведение (`play.circle`) | Качество (picker + hint `Profile_Row_QualityHint`), Следующая серия автоматически, Метки на постерах. Mac-only section «Окно плеера»: Открывать плеер (В отдельном окне / На весь экран), Плеер поверх всех окон (`alwaysOnTop`), PiP при переходе в другое приложение. |
| Загрузки (`arrow.down.circle`) | Качество загрузок, Только по Wi‑Fi, Папка загрузок (`~/Movies/KinoPub`, «Изменить…» via `NSOpenPanel`, security-scoped bookmark), occupied/free (`Downloads_StorageUsage`). |
| Главная (`house`) | Полка «Новые серии», Раздел «ТВ» в панели, Скрытые тайтлы (`Profile_Row_HiddenRestore`). |
| Приложение (`macwindow`) | Язык (opens System Settings › Language for the app), version (`Bundle.main.appVersionLong`). |
| Аккаунт (`person.crop.circle`) | Subscription card (`ProfileModel`), История просмотров (selects `.history` in the main window), Отправить логи (`LogExport`), Выйти из аккаунта… (same confirmation as `Profile_Logout_*`). |

On Mac the «Профиль» section disappears from the sidebar. iPad keeps `ProfileView` unchanged.

## 7. Menu bar (board 9)

`.commands { … }` on the main `WindowGroup`:
- `CommandGroup(replacing: .newItem)`: Новое окно ⌘N, Открыть ссылку kino.pub… ⇧⌘O.
- `CommandGroup(after: .newItem)` «Файл» title actions, through a `@FocusedValue(\.selectedTitle)` set by the focused poster, the title page and the player:
  - Смотреть (Space)
  - Добавить в закладки ⌘D (submenu of folders)
  - Скачать ⇧⌘D
  - Отметить просмотренным ⌘K
  - Скрыть с Главной ⌘⌫
  - Копировать ссылку ⇧⌘C
  - Поделиться (`ShareLink`)
  - Disabled when there is no focused title.
- `CommandGroup(replacing: .sidebar)` / `SidebarCommands()` «Вид»:
  - toggle sidebar ⌃⌘S
  - Главная ⌘1, Обзор ⌘2, Закладки ⌘3, Загрузки ⌘4, История ⌘5
  - Найти ⌘F, Назад ⌘[, Вперёд ⌘], Обновить ⌘R
  - full screen (system ⌃⌘F)
- `CommandMenu("Воспроизведение")`, driven by `@FocusedObject PlayerManager` from the key player window:
  - Пауза Space, ±10 с ←/→, Следующая/Предыдущая серия ⌘→/⌘←
  - Серии E
  - Озвучка / Субтитры / Скорость / Качество submenus
  - Картинка в картинке ⌥⌘P, AirPlay…, Таймер сна
  - Bare keys are handled in the player view. The menu only shows them.
- «Окно»: `CommandGroup(after: .windowArrangement)` Плеер поверх всех окон (no shortcut: ⌥⌘T is AppKit's Hide Toolbar, ⌥⌘D is the system Dock toggle). Главное окно ⌘0 (`openWindow(id: "main")`).
- «Справка»: Сайт kino.pub.

## 8. Library and Downloads (board 5)

- ★А: separate sidebar rows (above). `BookmarksView` shows all bookmarks or one folder (pass the folder id). `DownloadsView` on Mac uses a list layout: row height 82, cover 44×66, 4 pt bar (green running, white 45 % paused, red failed). Toolbar: Приостановить все (`Downloads_PauseAll`), Показать в Finder (`NSWorkspace.activateFileViewerSelecting`). Double-click a finished episode to play. ⌘⌫ deletes, with the existing confirmations.
- Б: one «Библиотека» row with `LibraryView` (`LibrarySegment`) as on iPad.
- Downloads on macOS: the background URLSession behaves differently (no `backgroundCompletionHandler`). Check `DownloadManager` under `#if os(macOS)`. The default folder is in the app container; a user-chosen folder needs a security-scoped bookmark.

## 9. Title page (board 6)

- ★А: `MediaItemView` unchanged (iPad regular layout). Below 1100 pt width the episodes grid goes to 1 column. Remove the floating «‹» overlay on macOS (the toolbar has back).
- Б: a two-column variant (360 pt fixed left: poster, buttons, facts; right: plot, seasons, episode list in its own scroll). This would be a new layout branch in `MediaItemView`.
- Mac behavior (both):
  - episode row hover lightens the background and shows ▶ on the still
  - double-click plays
  - right-click: Отметить просмотренной / Скачать / Копировать ссылку
- Shortcuts: Space = Продолжить, ⌘D bookmarks, ⇧⌘D download, ⌘K mark episode, ⌃⌘←/→ season.

## 10. Test plan

- Build the macOS destination (`xcodebuild -scheme KinoPubAppleClient -destination 'platform=macOS'`). Fix compile gaps first (`SidebarNavigationDetail` switch, iOS-only APIs).
- UI tests (macOS):
  - sidebar navigation ⌘1–⌘5
  - ⌘F focuses search, typing shows results
  - hover a poster shows the play button (`XCUIElement.hover()`)
  - open the player window, Space toggles, ⌘W closes and saves the position
  - ⌘, opens Settings, and the toggle state equals the iPad Profile toggle (same key)
- Screenshots at 1440×900 and 1024×700 compared with the canvas boards (DesignFixtures data).

## Variant B in one line

«Designed for iPad» on Apple silicon: zero code, the same iPad UI in a fixed-aspect window with the floating tab bar, no menu bar, no real resizing, the player inside the window. Only checks needed: keyboard ⌘-keys via `UIKeyCommand`, pointer hover, downloads sandbox.
