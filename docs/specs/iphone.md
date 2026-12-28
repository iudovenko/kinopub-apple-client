# KinoPub — iPhone pass: implementation spec

Source of truth: the canvas «KinoPub — iPhone» (https://claude.ai/artifact/8WdLm83WB8HTDtKKHa9nvH).
Approved: every ★ variant, except the **player, where Б was chosen** (portrait allowed, episodes in a bottom sheet).
On iPhone the **whole app is portrait-only except the player**.
Status: **done, shipped in 1.1.** Kept as the record of decisions that code comments refer to; open polish is in [ROADMAP](../ROADMAP.md).

Scope rule: every change below applies only when `horizontalSizeClass == .compact` on an iPhone
(`UIDevice.current.userInterfaceIdiom == .phone`). **iPad and Mac behaviour is unchanged unless a line says otherwise.**
Frame used for every measurement: iPhone 17 Pro, 402 × 874 pt.

Global tokens (phone):
- Side margin 16 pt (`screenInset`, `Features/Root/ScreenInset.swift`). Shelf header: 20 pt bold, «Все ›» 15 pt semibold at 70 % white; 20–24 pt between shelves.
- Touch targets ≥ 44 pt. Round glass buttons are drawn 30–36 pt inside a 44 pt hit area.
- Bottom scroll inset under the floating tab bar: 100 pt (bar 60 + bottom 22 + 18). Under the bar, a 110 pt black scrim (0 → 78 %).
- Green (`Color.KinoPub.accent`) is only for progress and «watched». The accent is white.
- Ratings: КП first (orange), then IMDb (yellow). Comma decimal, one digit. Missing or zero scores are hidden, never «—».
- Truncation order for a one-line caption: the episode code «С2 · Э4» never truncates. The tail («· осталось …», the episode name) goes first, then the ratings.

---

## 0. Orientation (iPhone)

Files: `KinoPubAppleClient/App/AppDelegate.swift`, `Features/Player/PlayerView.swift` (lines ~87–139), `project.pbxproj` (`INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone`).

- Keep all three orientations in the plist, because the player still needs landscape.
- `AppDelegate.orientationLock` starts at `.portrait` on a phone and stays `.all` on iPad. Keep the DEBUG `forceLandscape` hook, which UI tests use for the player.
- `PlayerView.onAppear` (phone): set `orientationLock = .allButUpsideDown`. Do **not** call `requestOrientation(.landscape)` any more: the player opens in the current orientation, and the user rotates it freely.
- `PlayerView.onDisappear` (phone): set `orientationLock = .portrait` and call `requestOrientation(.portrait)`.
- Result: Home, Discover, Library, Profile and the title page never lay out in landscape on iPhone. Drop the landscape Home design (canvas board 9 А). It was not chosen.

## 1. Poster card (shared)

Files: `Packages/KinoPubUI/.../Content/ContentItemView.swift`, `TitleRatings.swift` (`TitleRatingsView`, `.poster` style), `CardStatusOverlay.swift`, `Modifiers/PosterStyle.swift`, `Features/Search/PosterShelf.swift` (`PosterShelfWidth.width`), `Features/Search/PosterGrid.swift`.

- **Shelf poster width on phone: 132 pt** (2:3 → 132 × 198). That gives 2.5 posters per row, with 98 pt of the third showing. Replace `PosterShelfWidth.width` for `.compact` (today `min(max(length / 3.2, 96), 130)`) with a fixed `132`. Regular stays 132 as well.
- **Rating badge: one line** (`posterLine`): «КП 8,0  IMDb 8,5». Font 11 pt bold, at 132 pt or more. Capsule height 20, horizontal padding 6, 6 pt between the two scores. Background black 62 % over `.ultraThinMaterial`. Inset 6 pt from left and bottom, plus 3 pt above a progress line.
- Narrower posters (the 116 pt grid): font 10 pt, gap 5. `ViewThatFits` falls back to **the КП score alone**. Remove the two-line `posterStack` fallback from the phone path; on iPad it is never reached anyway.
- Title: 14 pt semibold, 18 pt line, ≤ 2 lines. **The kind or progress line sits directly under the title**: one line under a one-line title, pushed down by a two-line title. This is already implemented in `ContentItemView` (the invisible "1\n2" sizer keeps card heights equal). Keep it.
- Subtitle: 13 pt, 62 % white, 1 line, tail truncation.
- ✓ watched: 22 pt dark circle, top-trailing, inset 6. Unchanged.
- «+N»: white pill, 20 pt high, top-leading. Unchanged.
- Hyphenation: turn off syllable hyphenation in poster titles (`Packages/KinoPubUI/.../Utils/Hyphenation.swift`). Wrap by words only, so «Американ-ская семейка» becomes «Американская / семейка».

### 1a. Adopted from kino.watch — quality badge «4K» (★ on)
- Show it only when `MediaItem.quality >= QualityFilter.uhd.minimumValue` (2160). `MediaItem.quality` is an `Int` decoded from `quality`.
- If the API also sends a `fourk` flag, it is **not decoded** in `Packages/KinoPubBackend/.../Models/MediaItem.swift`. Use `quality` unless you add `fourk` to `CodingKeys`.
- Look: top-leading, 18 pt high, radius 6, horizontal padding 6. Black 62 % with a 1 pt white 22 % border. White 10.5 pt heavy text, tracking 0.3. **Not green.**
- Hidden when the card shows «+N» (same corner), and on «Новые серии».
- Show nothing for HD, Full HD or unknown quality (`QualityFilter.isKnown`).
- Fixtures (`Context/DesignFixtures.swift`) use `quality: 0`. Give «Одиссея», «Обитель зла» and «Сердце зверя» the value 2160 so screenshots show the badge.

### 1b. Adopted — original title as the second line (★ on)
- Where: catalog grids (`PagedItemsGridView`, `ShelfListView`, the genre and collection grids), Discover shelves, Search, Bookmarks grid.
- Rule: subtitle = `MediaItem.originalTitle` when it differs from `localizedTitle` (case-insensitive). Otherwise use the current kind («фильм» / «сериал»).
- Exceptions: if the card has a progress or status line («5 из 10», «Далее С3 · Э3», «просмотрен», «не начат»), that line wins. On Home shelves and in Library status the subtitle stays as it is today.
- Both helpers exist in `MediaItem` (`originalTitle` and `localizedTitle` split `title` on «/»).

### Rejected from kino.watch (do not implement)
- kino.pub likes on posters. They go to the title page meta line (§4).
- CC and AC3 chips on posters. They go to the title page (§4).
- A ✓ centred on the poster.
- IMDb on a second row inside the badge.

## 2. Home

Files: `Features/Main/MainView.swift`, `MainShelvesHeader.swift`, `Continue/ContinueWatchingView.swift`, `Shelves/NewEpisodesShelf.swift`, `Shelves/RecommendedForYouShelf.swift`, `Features/Search/ShelfLoader.swift` (`ShelfHeader`).

- Large title «Главная» 34 pt heavy. **Remove the black band** under the large title: the blurred hero art (Пацаны backdrop) starts at the very top, under the status bar, and fades to black between 160 and 420 pt.
- Continue card: 354 × 199 (16:9), radius 20, 12 pt gap, 20 pt of the next card showing. Title 20 pt heavy. Caption 13 pt «С2 · Э4 · осталось 24 мин» with the ratings trailing. Truncation follows the global rule: the ratings drop before the episode text is cut, as in `textFirst: true` of `TitleRatingsView`. Progress line 3 pt, 9 pt above the bottom. «···» circle 30 pt in a 44 pt hit area, top-trailing, inset 7.
- Shelves «Сейчас смотрят» and «Новые серии»: 132 pt posters (§1). «Новые серии» subtitle is always «Далее С5 · Э13», never «Новые серии».
- **«Вам может понравиться»** (`RecommendedForYouShelf`): the title gets its own row (20 pt bold, never truncated), with «Все ›» trailing. The kind chips Всё / Фильмы / Сериалы move to the row below: 34 pt high, horizontal padding 14, 15 pt semibold, 8 pt apart, 44 pt hit area. The selected chip is white with black text; the others are `rgba(118,118,128,0.28)`. Today they render as empty «…» pills because they don't fit on the title row. Use plain buttons on phone, not a segmented `Picker`. iPad keeps the chips on the title row.
- Bottom content inset 100 pt.

## 3. Continue › Все

File: `Features/Main/Continue/ContinueAllView.swift` (`ContinueAllRow`).

- Header: large title «Продолжить». The counter «7 фильмов и сериалов» goes **on its own line** below the title (15 pt, 62 % white) instead of sharing a row with the segment. The segment Все / Сериалы / Фильмы spans the full 370 pt width, 36 pt high.
- Row (★А): 88 pt high, radius 18, padding 8 / 4 / 8 / 8. Thumbnail **128 × 72** (today 112 × 63), radius 10, with a 3 pt progress line inside and a 30 pt ▶ glyph centred on it. **The whole row plays on tap.** Remove the white ▶ button on phone; keep «···» (32 pt circle, 44 pt hit area). iPad keeps its «Смотреть» button.
- Text column (~170 pt):
  - Title: 16 pt semibold, 1 line.
  - Line 1, 13 pt: «С2 · Э4 · Чужие берега». The code is whole; the episode name truncates.
  - Line 2, 13 pt: «осталось 24 мин» / «осталось 1 ч 05 мин» / «новая серия».
  - No ratings in this list.
- Swipe left: «Убрать из «Продолжить»». This duplicates the «···» action.
- Bottom inset 100 pt.

## 4. Title page

Files: `Features/MediaItem/MediaItemView.swift`, `Subviews/MediaItemHeaderView.swift` (`MediaItemBackdropView`), `Subviews/MediaItemDescriptionCard.swift` (`metaLine`, `qualityBadge`, `MediaItemResumeBar`), `Subviews/MediaItemInfoCard.swift`, `Season/MediaItemEpisodesShelf.swift`, `Season/EpisodeCardView.swift`.

- Backdrop: 402 × 290 **from the very top** (ignore the top safe area). Today there is a black band above it. Fade to black from 150 pt. «Назад» is a 44 pt glass circle over the art.
- Title 30 pt heavy.
- Meta line (15 pt, 62 % white, 1 line): «2019 · 2 сезона  КП 8,0  IMDb 8,5  [thumbs-up] 8,9». The last item is kino.pub's own rating (`MediaItem.rating`, or `ratingPercentage` if that is the score shown on the site). Draw it with an SF Symbol `hand.thumbsup`, not an emoji.
- **New second line** of 11 pt outlined chips (1 pt border at 50 % white, radius 5, horizontal padding 5): quality («1080p» / «4K», from `quality`), «CC» if the title has subtitles, «AC3» if `MediaItem.ac3 > 0`.
  - Item-level subtitles are **not decoded** today. `Episode.subtitles` exists, `MediaItem` has nothing. Either decode the item's `subtitles` field, or derive CC from the first episode or video. Hide the chip when unknown.
- Primary button: 370 × 50, radius 25, white. Label «▶ Продолжить · С2 · Э4» (shorter than «Продолжить: сезон 2, серия 4»). Secondary row: «Смотрю ▾» capsule 44, download 44, «···» 44, 10 pt apart.
- Plot: 16 / 22 pt, 3 lines, then «ещё».
- Scrolled state: a 108 pt material nav bar (`rgba(10,10,12,0.74)` + blur) with «Назад» inside it and the title 17 pt semibold centred. Today «Назад» floats over the text without a backing, and «Серии» shows through under the clock.
- **Resume bar (★А)**, `MediaItemResumeBar`:
  - Shows only when the primary button is scrolled under the nav bar (already gated by `primaryHidden && scrolledDown`).
  - Size: 370 × 64, radius 32, 22 pt from the bottom, glass.
  - Text: «Продолжить · С2 · Э4» 15 pt bold, then «Чужие берега · осталось 24 мин» 13 pt.
  - Play button: white circle 48 pt (today 30 pt).
  - Add a 150 pt black scrim under the bar (0 → 90 %).
  - **Bottom content inset = 64 + 22 + 12 = 98 pt** while the bar is visible, so the end of the page is never covered.
- Episodes: row 79 pt, thumbnail 112 × 63, title 16 pt semibold 1 line, duration 13 pt. On the current episode, «осталось» is green and the row has a 1.5 pt white border. Green ✓ on watched rows. Season chips are 36 pt high.
- Facts card: localized countries and genres («США, Франция и ещё 2»; «Комедия, боевик, …», only the first letter capitalized).

## 5. Discover

Files: `Features/Search/SearchView.swift`, `DiscoverTypeBar.swift`, `ItemsShelfView.swift`, `CollectionsShelfView.swift`, `GenresShelfView.swift`, `RecommendationShelvesView.swift`, `KinoPubUI/.../Filter/CatalogFilterBar.swift`.

- Large title «Обзор». «Случайный» is a 44 pt glass button beside it.
- Category chips (`DiscoverTypeBar`): 36 pt high (today `minHeight: 32`), scrolling horizontally. A **32 pt fade** at the trailing edge, so «Документальные» slides under the edge instead of being cut to «Документа». The filter button (44 pt glass) is pinned at the trailing end, outside the scroll.
- Scrolled: the bar becomes a pinned 152 pt material header holding the inline «Обзор» (17 pt semibold) and the chip row.
- Shelves use the 132 pt poster with the original-title line (§1b).
- Collections: card 300 × 88, thumbnail 112 × 63, title 16 pt semibold, 58 pt of the next card showing.
- «Подобрано для вас» subtitle: «Ваши жанры: драма и детектив» (genres lowercase).
- **Genres** (`GenresShelfView`): on compact, **2 columns** (was 3), 48 pt tiles, radius 14, 16 pt semibold text, never truncated (today «Фантасти…»). Show 6 tiles. Regular stays at 6 columns.

### 5a. Adopted — catalog «Все ›» with sort segment and «Фильтр»
File: `Features/Search/ShelfListView.swift` (+ `PagedItemsGridView`, `MediaShortcut`).
- Screen title = the content type: «Фильмы» / «Сериалы», a 34 pt large title. The Movies / Series switch moves into a title menu («Фильмы ▾»). The stored `shelfList.<shortcut>.type` stays.
- Under the title, a row with a 36 pt segment plus a «Фильтр» button:
  - **Сегмент «Популярные | Свежие | Горячие»** maps to `MediaShortcut.popular / .fresh / .hot`, so the screen switches shortcut instead of being fixed to one.
  - Size **each segment to its label**: 12 pt horizontal padding each side, 14 pt semibold, `fixedSize`. Do **not** use equal-width segments: «Популярные» must fit inside its selected white pill. Track padding 3, height 36.
  - «Фильтр»: capsule 36 pt (44 pt hit area), icon + label, glass, white text (not green), trailing. Opens the existing `CatalogFilterSheet`. On these lists the criteria apply client-side through `CatalogFilter.apply(to:)`, because `/v1/items/hot|fresh|popular` take only `type`.
- Grid: **3 columns × 116 pt** on phone, 11 pt column gap, 16 pt row gap (§6 grid).

## 6. Library

Files: `Features/Library/LibraryView.swift`, `Bookmarks/List/BookmarksView.swift`, `Downloads/DownloadsView.swift`, `DownloadedItemView.swift`, `Search/PosterGrid.swift`.

- Закладки / Скачанное: a **full-width 370 × 36 segment**. Today it is two capsules on the left.
- Folder chips: 36 pt, count at 55 % opacity, horizontal scroll. «По порядку ▾» 17 pt bold menu with a 44 pt hit area, then «9 тайтлов» 15 pt.
- **Grid (`PosterGrid.columns`, compact)**: exactly 3 flexible columns, spacing 11 (`GridItem(.flexible(), spacing: 11)` × 3), so posters are ~116 pt. Row spacing 16. Today it is `.adaptive(minimum: 96)` with spacing 14. Badge rules from §1 (10 pt, КП-only fallback). Regular is unchanged (`.adaptive(minimum: 180)`).
- Downloads:
  - Storage line on **one line**: «KinoPub — 13,3 ГБ · свободно 41 ГБ» (13 pt), then a 4 pt bar.
  - Active downloads get their own «Загружается» section above «Скачано». Row 76 pt: poster 40 × 60, title, 4 pt progress, «1,3 из 2,1 ГБ · 4 мин». Pause 44. On error: «Ошибка загрузки · 40 %» in red, and a «Повторить» capsule 44.
  - Downloaded row: 88 pt, poster 48 × 72, title 17 pt semibold 1 line, caption «3 серии · 6,4 ГБ» plus ratings. Ratings drop first when the caption doesn't fit.
  - «Выбрать» and «···» stay as 44 pt glass buttons beside the title.

## 7. Profile

File: `Features/Profile/ProfileView.swift` (+ `KinoPubUI/.../Profile/ProfileSettings.swift`).

- Use a **large title** «Профиль» 34 pt on phone, like the other tabs. Today there is only a small inline title.
- Account card: 84 pt, avatar 56. One-line caption «Подписка: ещё 62 дня · до 17.02.2027» (short date, no «г.»).
- «История просмотров»: a normal 52 pt row with a chevron at the top of the list, not a separate capsule.
- Rows ≥ 52 pt with one-line labels: «Следующая серия автоматически» becomes «Автозапуск следующей серии». «Скрытые тайтлы» becomes a chevron row with «Нет ›», not a grey pill.
- The last group and «KinoPub 1.0» scroll above the tab bar (bottom inset 100).

## 8. Player — variant Б (approved)

Files: `Features/Player/PlayerView.swift` (`topTrailingControls`, `episodesButton`, `episodesPanelOverlay`), `PlayerEpisodesPanel.swift`, `NativePlayerView.swift`. AVKit owns the transport, scrubber, ✕ and PiP: do not restyle them.

- Orientation: see §0.
- **Portrait (compact width):** the video is 16:9, centred. In `topTrailingControls`, «Серии» becomes **icon-only**: `list.bullet` in a 44 pt glass circle, label kept as `accessibilityLabel`. The sleep-timer badge (moon + «25:00», only while a timer is running) and the settings button (44 pt circle) follow it. 8 pt apart, 16 pt from the trailing edge, top under the status bar. This must not collide with AVKit's ✕ / PiP on the leading side.
- **Episodes in portrait: bottom sheet** instead of the side panel. Height ~57 % of the screen (≈ 494 pt on 874). Radius 28 on top, glass `rgba(28,28,32,0.94)`, 36 × 5 grabber. The video stays visible above it.
  - Header: show title 20 pt bold, plus «Открыть сериал ›».
  - Season chips 36 pt.
  - Rows 64 pt: thumbnail 96 × 54, title 15 pt semibold, duration 13 pt. The current row has a 10 % white background and green «сейчас · осталось 24 мин». ✓ on watched rows.
  - Close by swiping down or tapping the video. It pauses and resumes like the panel does today (`openEpisodes` / `closeEpisodes`). Use `.presentationDetents([.fraction(0.57), .large])` or an overlay. Keep the accessibility identifiers.
- **Landscape:** «Серии» keeps its label (capsule). The control group and AVKit chrome stay **62 pt clear of the left and right edges** (Dynamic Island). Episodes stay in the right-hand panel (`min(370, 90 %)`) as today.
- **Rotate button (user request, like YouTube):** in portrait, a 44 pt glass circle with `arrow.up.left.and.arrow.down.right` (or `rectangle.landscape.rotate`) at the bottom-trailing corner of the video, next to AVKit's chrome. Tap → `requestOrientation(.landscapeRight)` with `orientationLock = .landscape`, which works even with the system rotation lock on. In landscape reached this way, the same button (`arrow.down.right.and.arrow.up.left`) returns to portrait. While forced, rotating the phone physically does not undo it; after returning to portrait the lock goes back to `.allButUpsideDown`. Shown with the other controls (hides with them). accessibilityLabel «Повернуть экран».
- iPad: unchanged (side panel, labelled button).

## 9. Tab bar

File: `Features/Root/TabsNavigationView.swift`. Four tabs (Главная · Обзор · Библиотека · Профиль) plus the separate search circle, as today. Capsule ~290 × 60, search 60 × 60, 22 pt above the bottom. Only the content insets (100 pt) and the 110 pt scrim beneath are new.

## Verification

- Unit: `PosterShelfWidth.width(…, .compact) == 132`; `PosterGrid.columns(.compact).count == 3`; the subtitle rule (original vs kind vs progress); 4K badge only for `quality >= 2160`.
- UI tests (iPhone 17 Pro, fixtures):
  - Recommended chips have non-empty labels.
  - The Continue › Все caption contains «С2 · Э4».
  - On the title page, after scrolling to the end, the last view's frame is above the resume bar.
  - Genres show «Фантастика» untruncated.
  - Home cannot rotate on iPhone; the player can.
  - In portrait, the player's episodes open as a sheet.
- Screenshots: compare each against canvas boards 1–8. Use a timeout on every run, check `Executed N > 0`, and take a screenshot on failure.
