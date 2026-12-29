# KinoPub 1.3 для Apple TV: спека по вердиктам дизайнера

Статус: **проект, 28.12.2026, ждёт утверждения владельцем.**
Источники: PR #2 (head `35760dc`), наши скриншоты и скриншоты PR #2, [tvos.md](tvos.md), [mac-architecture.md](mac-architecture.md).
Правила CLAUDE.md главнее этой спеки.

Общие правила для всех пунктов:
- Из PR #2 переносим идеи и куски кода, но не файлы целиком: develop ушёл вперёд (WatchedThreshold/isMovie, свои сериалы в «Новых сериях», AudioVoice, пагинация закладок, профиль PR #1, сортировка и фильтр в ShelfListView/GenreItemsView).
- Все размеры живут в `ChromeMetrics`.
- Все новые анимации идут через `ReducesMotion` / `motionTransition` (KinoPubUI).
- Чистая логика лежит в пакетах: у приложения нет unit-таргета, тесты гоняются через `swift test`.

**Из PR #2 НЕ берём**, даже внутри переносимых хунков:
- белые ✓ и прогресс, `Color.KinoPub.watchProgress`: остаётся `Color.KinoPub.accent`;
- удаление полей `searchStartShowsPopular`, `searchOffersRefinements`, `searchKeepsSystemBackdrop`, `opaqueTypeBar`, `collectionCardHeight`, `collectionCoverSize`: поля только добавляем;
- `homeHoldsOwnTitles`, `continueShowsRatings = false`, `coversStart`/`isStarting`/StartCover, `profileIsSettings`, `offersTabsOnTop`/`sidebarAdaptableTabs(onTop:)`, `offersPlayerButtons`/`PlayerButtonFlags`, `playerListsTracks`/OwnMenusAsset, SubtitleSurvey;
- переименование вкладки в тестах («Настройки»);
- рестайл строк `EpisodeCardView` (режим iPhone/iPad);
- удаление оригинального названия в шапке тайтла.

---

## §0 Карта переиспользования

Если не сказано иное, на iPhone/iPad/Mac **ничего не меняется**: у новых полей нейтральные значения. Это фиксирует `ChromeMetricsTests`: по каждому новому полю проверяются `.phone/.pad/.mac`.

| § | Общий вид / модель | Новые/изменённые поля `ChromeMetrics` (TV / остальные) | Адаптеры | Вне ТВ |
|---|---|---|---|---|
| 1 | новый `ArtBackdrop`, `ArtWash` (KinoPubUI); `FocusedArt` (app, Root) | `focusedBackdropMaxLuminance: Double?` 0.04 / nil | `onButtonFocus` (новый, PlatformAdapters) | — |
| 2 | `MediaItemTVHeader` (tvOS), `TitleStage` (новый), `MediaItemModel.preview` | `titleAboutWidth: CGFloat?` 720 / nil; `titleHeaderHeight: CGFloat?` 940 / nil | — | — |
| 3 | `MainHeroView` (tvOS), `HeroPager`/`HeroPageDots`/`BannerPill` (app, Root/HeroParts); `HeroPages` (KinoPubUI, чистая) | `homeHeroHeight` 450→**462** / 0 | — | — |
| 4 | `ShelfHeader` (ShelfLoader.swift); `PageFocus` + `ShelfSeeAllPolicy` (KinoPubUI) | `seeAllFollowsFocus: Bool` true / false | `seeAllButtonStyle` (новый) | — |
| 5 | `MainShelvesHeader`, новый `LibraryShelves` | `homeShowsLibraryShelves: Bool` true / false | — | — |
| 6 | `SearchView` (лента Обзора), `DiscoverTypeBar`, новые `DiscoverHeroView`, `MoreKindsShelfView` | `discoverSplitsKinds: Bool` true / false | — | — |
| 7 | `GenresShelfView`, новый `DiscoverTile`; `DiscoverTilePalette` (KinoPubUI) | `tileHeight` 88→170; `tileWidth: CGFloat?` 300 / nil | `cardButtonStyle`, `artworkLift` | — |
| 8 | `CollectionCard`, `CollectionsShelfView` | `collectionCardWidth` 520→430; `collectionCoverSize` 256×144→430×242; `collectionCaptionBelow: Bool` true / false | те же | — |
| 9 | новый `WallPage` (app, Shared): `ShelfListView`, `GenreItemsView`, `HistoryView`; шапка `BookmarksView` | `wallTitleSize: CGFloat?` 64 / nil | `hidesNavigationBar` (есть) | — |
| 10 | `EpisodeCardView` (режим карточки работает только на ТВ), `MediaItemEpisodesShelf` | `episodeCardWidth` 360→420; `episodeEyebrowSize: CGFloat?` 23 / nil; `episodeTitleSize: CGFloat?` 28 / nil; `episodeMarkSize: CGFloat?` 22 / nil | `artworkLift` | — (строки iPhone/iPad не трогаем) |
| 11 | `SearchView` (вкладка Поиск), `SearchModel`; `SearchKindGroups` (KinoPubBackend, чистая) | `searchGroupsKinds: Bool` true / false | `chipButtonStyle` (фокус) | — |
| 12 | `ContentItemView`, `PosterShelf`, `PagedItemsGridView`, `BookmarksView`, сетка поиска, `RecommendedForYouShelf`, `NewEpisodesShelf` | `liftsArtwork: Bool` true / false | `cardButtonStyle` (на ТВ — без платтера, иначе `.plain`), `artworkLift` (на ТВ — `hoverEffect(.highlight)`) | — |
| 13 | `CardStatusOverlay`, `QualityBadge` | `posterMarkHeight: CGFloat?` 38 / nil; `posterMarkInset` 12 / 6 | — | — |
| 14 | `ZoomOpening` (app, Navigation), `appRouteDestinations` | `zoomsTitleOpen: Bool` true / false | `zoomsOpen(from:in:)`, `artworkZoomSource` | — |
| 15 | `TVPlayerSlots` (tvOS), новый `PlayerEpisodesTab` (tvOS), `PlayerManager+Info` | `playerEpisodesTabHeight: CGFloat?` 380 / nil; `playerEpisodeCardWidth: CGFloat?` 340 / nil | static `PlatformChrome.playerFillsInfoCard` (tvOS true) | — |
| 16 | `SearchView`, `LibraryView`, `WallPage`, `CollectionsView` | используется уже существующий `fullBleedFeed` | `fullBleedContent()` (ScreenInset.swift) | — |
| 17 | `EpisodeSchedule` (KinoPubKit), `MediaItemModel+Schedule`, шапки тайтла, `EpisodeCardView`, `PlaybackSettingsRows` | — | — | **да, все платформы**: строка выхода, даты серий, атрибуция, тумблер |

---

## §1 Фон по тайтлу в фокусе

- **Решение владельца (28.12.2026): «слишком».** Фон следит за фокусом **только на Главной и только у больших карточек**: баннер героя и широкие карточки «Продолжить». Постеры полок Главной фон не меняют. Обзор, Библиотека, стены «Все ›», История, Поиск, страница персоны и прочие страницы стоят на спокойном статичном фоне (`Color.KinoPub.background`; у Поиска — системный фон за клавиатурой). Ниже — прежнее описание механики, в силе для Главной.
- **Поведение.** На Главной за страницей лежит размытый арт большой карточки в фокусе. Смена фона ждёт 200 мс покоя фокуса и проявляется за 0,9 с без провала в чёрный. При Reduce Motion фон меняется сразу, без перехода. Если `focusedBackdropMaxLuminance == nil`, фона нет, а `\.focusedArt` равен nil.
- **Темнее, чем в PR #2.** Там стоит `opacity(0.42)`. У нас `ArtWash` масштабирует яркость уменьшенного кадра 192×108 так, чтобы **максимальная** относительная яркость пикселя была ≤ 0.04. Тогда `Color.KinoPub.subtitle` даёт контраст ≥ 4,5:1 в любой точке экрана, даже на самом светлом фикстурном постере (лайм).
- **Из PR #2:**
  - `KinoPubUI/Components/Content/ArtBackdrop.swift` (`ArtBackdrop`, `ArtWash.blurred`) плюс новая `ArtWash.capped(_:maxLuminance:)`;
  - `Features/Root/FocusedArt.swift` (`FocusedArt`, `showsArtInFocus`);
  - `onButtonFocus` из `PlatformAdapters`.
- **Риск.** Пробег по ряду не должен перерисовывать страницу. Фон читает только `FocusedArt` (отдельный `@Observable`).
- **Тесты.**
  - unit (`KinoPubUITests/ArtWashTests`): `capped` для белого кадра даёт яркость ≤ 0.04; контраст subtitle на нём ≥ 4,5; пустой кадр даёт nil.
  - UI: нет (только визуально).

## §2 Страница тайтла

> **Заменено** раскладкой в одну колонку: [tvos-title-header-redo.md](tvos-title-header-redo.md). Ниже — прежние
> две колонки, для истории; фокус и прочее в силе.

- **Раскладка.** Арт на весь экран (`TitleStage`) остаётся на месте при прокрутке и гаснет к сериям.
  - Слева: название 96 pt; **оригинальное название 29 pt** («The Boys», цвет subtitle); мета-строка; строка выхода (§17); кнопки; прогресс (зелёный).
  - Справа колонка `titleAboutWidth` 720: описание в 4 строки 27 pt (по нажатию — шторка с полным текстом, как сейчас); оценки **КП/IMDb** 25 pt и чипы качества.
  - Высота шапки `titleHeaderHeight` 940: снизу выглядывает «Серии».
- **Фокус.**
  - При открытии фокус на «▶ Продолжить»; если смотреть нечего, на закладках.
  - Вправо: С начала → Закладки → Трейлер.
  - Вверх с кнопок ведёт к описанию справа (`focusSection` на колонке).
  - Вниз ведёт к капсулам сезонов «Серии».
  - Вверх из серий возвращает всю шапку (`scrollTo(headerAnchor)`).
- **Из PR #2:**
  - `Features/tvOS/MediaItemTVHeader.swift` (`titleColumn`, `aboutColumn`, `PlotButtonStyle`) — без удаления `originalTitle`;
  - `Features/MediaItem/TitleStage.swift`;
  - `MediaItemModel.preview`/`knownItem` (арт и название видны сразу, нужно и для §14);
  - `TitleEntrance` при Reduce Motion отключается.
- **id:** сохраняются `title.ratings`, `title.techChips`, `title.plot.more`, `title.playFromStart`, `title.trailer`, `title.plot.sheet`. Новые: `title.originalTitle`, `title.release`.
- **Тесты.** Правится `testTitlePlotOpensFullText`: описание теперь справа, путь Вверх. Новый UI-тест: «The Boys» существует; Вверх с «Продолжить» даёт фокус на `title.plot.more`.

## §3 Главная: листаемые баннеры

- **Страницы.** До 8 тайтлов из «Продолжить». Если «Продолжить» пусто, берём «Сейчас смотрят» с wide-артом.
  - Каждая страница: подпись «Продолжить просмотр» / «Сейчас смотрят», название, строка «С2 · Э4 · осталось 24 мин» **+ КП/IMDb**, зелёный прогресс 520 pt, кнопки «▶ Продолжить С2 · Э4» и «О сериале».
  - Под кнопками точки (`HeroPageDots`: 10 pt, текущая 28 pt).
- **Фокус.**
  - При запуске фокус на `main.hero.continue` первой страницы. Работает существующий цикл `.task`, `NavigationState.isStarting` не берём.
  - Вправо: «О сериале». Ещё раз вправо: страница 2, её главная кнопка (листание 0,4 с; при Reduce Motion — без анимации).
  - Влево на первой странице ничего не делает.
  - Вниз ведёт к первой карточке «Продолжить» (`focusSection` на всю ширину).
  - Вверх ведёт к вкладкам.
  - Долгое нажатие открывает меню тайтла (как сейчас).
- **Ниже, не выше.** Высоту PR #2 (740) не берём: из первой полки виден только заголовок.
  - Сейчас низ карточек «Продолжить» на 1014 pt.
  - Точки займут +12 pt: `homeHeroHeight` 462, нижний отступ кнопок 32→44, точки на 14 pt от низа.
  - Низ карточек станет 1026, с подъёмом фокуса ×1,1 около 1038 ≤ 1080 − 42. Полка видна целиком.
- **Из PR #2:**
  - `Features/Root/HeroParts.swift` (`HeroPager` без `isStarting`, `HeroPageDots`, `BannerPill`, `BannerButtonStyle`, `HeroArtFades`);
  - `Features/tvOS/MainHeroView.swift` (`pages`, `banner`, `lastPill`) — с нашими оценками и подписью.
  - Выбор страниц выносится в чистую обобщённую `HeroPages.make<Resume, Hot>(resume:hot:hasWideArt:resumePending:limit:)` в KinoPubUI: `ContinueItem` живёт в приложении, в пакет он не попадает.
  - Страницы не на экране — `accessibilityHidden`, иначе VoiceOver читает 8 баннеров. Тесты героя уже используют `.firstMatch`.
- **id:** сохраняются `main.hero`, `main.hero.continue`, `main.hero.about`, `main.hero.watch`, `main.hero.loading`. Новый: `main.hero.page` со значением «1 из N».
- **Тесты.**
  - unit `HeroPagesTests`: лимит 8; запасной вариант «Сейчас смотрят» только после первой загрузки; без wide-арта берётся 1 страница.
  - UI: `testHeroHasDefaultFocus`, `testHeroAboutOpensTitle`, `testHeroFallsBackToWatchingNow` должны пройти без правок. Новый `testHeroPagesTurnWithRemote`: Вправо×2, `main.hero.page` = «2 из N»; Вниз — фокус на карточке «Продолжить», и её рамка целиком в экране.

## §4 «Все ›» только у полки в фокусе

- **Поведение.**
  - Пока фокус в карточках полки X, у X видно «Все ›»; у остальных полок оно скрыто: opacity 0, disabled и `accessibilityHidden`, место в раскладке сохраняется.
  - Пока фокус на баннере, «Все ›» скрыто везде.
  - Вниз из полки попадает на карточки следующей, а не на её «Все ›».
  - Вверх из первой карточки ведёт на «Все ›» своей полки; если ряд короче, через `focusGroup` строки заголовка (`ShelfHeader.cardsWidth`).
  - В фокусе «Все ›» — белая капсула с тёмным текстом.
- **Из PR #2:** `Features/Root/PageFocus.swift` (переносится в KinoPubUI), хунк `ShelfHeader` в `ShelfLoader.swift`, `TVSeeAllButtonStyle`. Мы скрываем, PR #2 только выключал.
- **id:** сохраняются `shelf.all` и `seeAllIdentifier`.
- **Тесты.**
  - unit `ShelfSeeAllPolicyTests`: hero даёт false; своя полка — true; чужая — false; полка не определена — true.
  - UI `testSeeAllFollowsFocus`: Вниз из «Продолжить» даёт фокус на карточке «Сейчас смотрят». `main.shelf.all.hot` существует, а «Все ›» у «Продолжить» и у полок ниже — **нет**. Вверх даёт фокус на `main.shelf.all.hot`.
  - Правится `testHomeShelvesTakeFocus`.

## §5 Полки Библиотеки на Главной

- **Поведение.**
  - Наш порядок остаётся: Продолжить → Сейчас смотрят → Новые серии → Вам может понравиться.
  - **Ниже** добавляются до 4 папок закладок по 20 тайтлов (`PosterShelf`, «Все ›» открывает папку). Play/Pause на постере запускает тайтл.
  - Кэш-снимок `main.library`; данные обновляются при возврате на Главную.
- **Из PR #2:** `Features/Main/Shelves/LibraryShelves.swift` — **загрузку переписать** на нашу пагинацию закладок (`BookmarkItemsRequest`/`BookmarksCatalog` develop), не на код PR #2. Хунк `onPlay` в `PosterShelf`.
- **Риск.** N+1 запросов: берём только первую страницу каждой папки.
- **id:** `main.library.shelf`.
- **UI-тест:** вниз до `main.library.shelf`, у неё ≥1 постер (фикстура `bookmarks()`).

## §6 Обзор: Фильмы | Сериалы с баннером

- **Поведение.**
  - Наверху сегменты «Фильмы | Сериалы» (по умолчанию «Фильмы»), справа «Фильтры» и «Что посмотреть?». Кнопки «Всё» на ТВ нет, поэтому ряд чипов больше не обрезается.
  - Под ними баннеры «Новинки» выбранного типа: `HeroPager`, wide-арт, до 8 страниц.
  - Дальше полки: Новинки, Популярное, Подборки (§8), Жанры (§7) и «Ещё» — плитки остальных типов, каждая открывает свой каталог.
  - Строка типов на ТВ прокручивается вместе с лентой (`opaqueTypeBar` при разделении не используется).
- **Фокус.** Вкладка → Вниз → «Фильмы» → Вниз → кнопка баннера → Вниз → Новинки. При входе на вкладку баннер фокус не забирает.
- **Из PR #2:** `DiscoverHeroView.swift`, `MoreKindsShelfView.swift`, хунки `SearchView` (`splitsKinds`), `DiscoverTypeBar.mainKinds`.
- **Риск.** `SearchView` общий с Обзором iPad и с вкладкой Поиск. Каждая новая ветка идёт только под `discoverSplitsKinds`. `opaqueTypeBar` и `searchKeepsSystemBackdrop` PR #1 не трогаем.
- **id:**
  - на ТВ исчезает `discover.type.all`;
  - сохраняются `discover.type.movie`/`.serial`, `discover.filters`, `discover.random`, `discover.genre`, `discover.collections`;
  - новые: `discover.hero`, `discover.kind.<raw>`.
- **Тесты.**
  - Правятся `testDiscoverBaseline` и `testKindChipOpensCatalog`: каталог теперь открывается через `discover.kind.documovie`.
  - Новый: «Сериалы» меняет первый баннер.

## §7 Цветные плитки жанров

- **Раскладка.** Один горизонтальный ряд плиток 300×170, радиус 16. Название 28 pt bold внизу слева (`tileTitleSize`), символ 56 pt (`tileSymbolSize`; при 76 длинное
название в две строки, «Документальные сериалы», заходило на него) белым с прозрачностью 0.18 вверху справа. Фокус — подъём (§12).
- **Приглушённые цвета.** Градиент: насыщенность 0.35→0.45, яркость 0.42→0.20. Оттенки в зелёной полосе 0.22–0.45 исключены, чтобы плитки не спорили с зелёным акцентом.
- **Из PR #2:** `DiscoverTile.swift` (`card`, `GenreGroup.symbol`, `MediaType.symbol`) с новой палитрой `DiscoverTilePalette` в KinoPubUI. Ветка `tile` для iPad остаётся как есть.
- **Тесты.**
  - unit: ни один оттенок не попадает в 0.22–0.45; соседние плитки разного цвета.
  - UI: `discover.genre` в фокусе открывает жанр.

## §8 Подборки 16:9

- **Раскладка.** Обложка 430×242 (16:9) с подъёмом в фокусе. Под ней название 26 pt и строка «👁 12 тыс.» 20 pt (`views`, `.number.notation(.compactName)`, ru).
- **Обложка — веер (решение владельца 29.12.2026).** Из вариантов «одна картинка / веер / мозаика / полоса» (временный аргумент `-collectionCoverStyle`, удалён) выбран веер: картинка подборки размыта и затемнена, поверх неё три первых постера подборки — средний впереди, два по бокам наклонены назад (`CollectionCover`). Постеры грузятся только для карточек на экране, один `/v1/collections/view` на подборку, и хранятся до конца сессии (`CollectionPosters`). Пока они грузятся или если в подборке меньше трёх тайтлов, обложка — сама картинка подборки того же размера; веер проявляется поверх неё, карточка не прыгает. Только ТВ (полка Обзора и «Подборки › Все»); на iPhone, iPad и Mac остаётся картинка в `CollectionRowCard`.
- **Из PR #2:** хунки `CollectionCard.swift`, `CollectionsShelfView.swift`. Поле `collectionCardHeight` остаётся, на ТВ оно становится 320: обложка 242 + 10 + две строки подписи.
- **id:** `discover.collections`; новый `collection.card`.
- **Тест:** unit для `ViewCountText` в KinoPubUI: «12 тыс.», «7,5 тыс.», nil → строки нет.

## §9 Страницы-стены

- **Где.** «Все ›» (`ShelfListView`), жанр (`GenreItemsView`), «История просмотров» (`HistoryView`).
- **Раскладка.**
  - Слева крупное название 64 pt и под ним «N тайтлов» 26 pt.
  - Справа **существующие** контролы сортировки и фильтра develop (`shelfList.sort.*`, `shelfList.filter`, `shelfList.type`), не код PR #2.
  - Ниже сетка, фон — §1.
- **Фокус.** Вверх из первого ряда ведёт к контролам (`focusGroup` на строке заголовка).
- **Библиотека без дубля.** Крупного «Смотрю» нет: в одной строке чипы папок слева и «По порядку ⌄» справа.
- **Из PR #2:** `Features/Shared/WallPage.swift` (`WallPage`, `WallMenuLabel`), но условие `libraryTitleSize` заменяется на `wallTitleSize`.
- **Риск.** В develop сортировка и фильтр в `ShelfListView`/`GenreItemsView` устроены по-новому (замена модели, фокус не сбивается). `WallPage` только оборачивает их контролы и ничего не заменяет.
- **id:** сохраняются все `shelfList.*`, `bookmarks.sort`, `bookmarks.folder`. Новый: `wall.title`.
- **UI:** «Все ›» у «Сейчас смотрят» → `wall.title` = «Сейчас смотрят»; Вверх с первой карточки — фокус на `shelfList.sort.*`.

## §10 Серии на странице тайтла

- **Оставляем** наш заголовок «Серии» с капсулами сезонов и ряд одного сезона. Rail PR #2 «все сезоны в одном ряду» не берём.
- **Карточка** 420 pt (16:9):
  - на картинке снизу ▶ или зелёный ✓, **зелёный** прогресс и «осталось 19 мин» 22 pt;
  - у серии «к просмотру» вверху слева белая капсула «Продолжить» (если серия начата) или «Далее», 38 pt, текст чёрный;
  - у просмотренной картинка затемнена (`black 0.45`), а метка остаётся яркой;
  - под картинкой подпись «Серия 6 · 26 авг.» 23 pt и название 28 pt.
  - Белая рамка «к просмотру» на ТВ заменяется капсулой.
- **Фокус.** Как сейчас: вход в ряд попадает на серию к просмотру.
- **Из PR #2:** `EpisodeCardView.cardMarks` и `cardEyebrow` — только режим карточки, `ProgressLine` с `accent`. `UpcomingEpisodeCard` из `EpisodesRail.swift` идёт в §17.
- **Риск.** `EpisodeCardView` общий с `PlayerEpisodesPanel` (iOS/Mac, режим строк) и с §15. Меняется только режим карточки, а размеры берутся из метрик.
- **id:** `episode.card`, `mediaItem.seasonTab`, `title.randomEpisode`. Новый: `episode.badge`.
- **UI:** правится `testTitleEpisodesRowIsCards`; новый тест — `episode.badge` = «Продолжить» у С2·Э4.

## §11 Поиск по типам

- **Поведение.**
  - Под клавиатурой чипы «Всё · Сериалы 3 · Фильмы 12 · Другое 2»: пустые типы не показываются, первым идёт тип с лучшим совпадением.
  - В режиме «Всё» — секция на каждый тип: заголовок и первый ряд.
  - Чип типа показывает сетку только этого типа с подгрузкой страниц.
  - Чип в фокусе — белая заливка, чёрный текст, ×1.05, тень. Выбранный без фокуса — заливка white 0.24 и жирный шрифт. Состояния хорошо различимы.
- **Данные.**
  - Наш `SearchModel` (отдельный `KindSearchModel` PR #2 не берём).
  - На ТВ параллельно идут запросы `movie` и `serial`, их `totalItems` дают N.
  - «Другое» выбирается из общего ответа.
  - Группировка — чистая `SearchKindGroups` (KinoPubBackend/Discovery).
  - `searchInset` 40 и системный фон PR #1 сохраняются.
- **Из PR #2:** идеи `KindSearchModel.Group`, раскладка `SearchHubView.section`/`kindTab`.
- **Риск.** На каждый запрос идут два лишних запроса (с тем же debounce 300 мс, отменяются вместе). `SearchView` общий с Обзором: новое только под `searchGroupsKinds`.
- **id:** сохраняются `search.result`, `search.start`, `search.summary`. Новые: `search.kind.all`, `search.kind.<raw>`, `search.section.<raw>`.
- **Тесты.**
  - unit `SearchKindGroupsTests`: порядок, «Другое», пустые типы скрыты.
  - UI: «пац» даёт `search.kind.serial` с «1»; правится `testSearchResultFocusAndOpen`.

## §12 Библиотека: 6 в ряд, фокус-подъём

- **6 в ряд** получается само после §16. Сейчас поля 160 pt, и при `posterGridMinimum` 248 и зазоре 40 помещаются 5. С полями 80: 6·248 + 5·40 = 1688 ≤ 1760.
- **Фокус.** Вместо белого платтера tvOS `.plain` поднимается только картинка (×1,1, блик, тень, `hoverEffect(.highlight)`). Подпись остаётся под ней и светлеет. Метки ✓, 4K и прогресс поднимаются вместе с картинкой.
  - Это один адаптер для **всех** постеров ТВ: полки, сетки, библиотека. Иначе фокус выглядел бы по-разному.
  - Статус просмотра («5 из 10», ✓) сохраняется.
- **Риск VoiceOver.** При `liftsArtwork` бейдж КП/IMDb уезжает внутрь поднятой картинки. В develop он нарочно стоит вне элемента: VoiceOver читал оценки раньше названия. Внутри он будет `accessibilityHidden`, оценки остаются в `accessibilityValue`.
- **Из PR #2:** `cardButtonStyle`, `artworkLift`, `TVCardButtonStyle`, `TVArtworkLift` (PlatformAdapters), хунки `ContentItemView`.
- **id:** сохраняются `bookmarks.poster`, `card.status.watched`.
- **UI:**
  - у `bookmarks.poster` первого ряда 6 разных `frame.minX`;
  - label постера начинается с названия.

### §12a Все карточки ТВ: подъём вместо платтера (28.12.2026)

Владелец заметил на Главной: карточка «Продолжить» в фокусе лежит на толстой светлой плашке (системный платтер
`.plain`, кнопка на 34 pt шире карточки с каждой стороны), и плашка залезает на заголовок полки.

**Аудит фокусируемых карточек ТВ:**

| Карточка | Было | Стало |
|---|---|---|
| Постеры: полки, сетки, Библиотека, «Новые серии», рекомендации, поиск (`ContentItemView`) | подъём (§12) | — |
| **«Продолжить» на Главной** (`ContinueWatchingView`) | **платтер `.plain`, без места над рядом** | подъём, `cardFocusRoom` над рядом и над скелетом |
| **Сетка «Все ›» у «Подборок»** (`CollectionsView`, `CollectionCard`) | **платтер `.plain`** | подъём всей карточки, `cardFocusRoom` над первым рядом |
| Подборки 16:9 на Обзоре (`CollectionCaptionCard`) | подъём | — |
| Серии на странице тайтла, вкладка «Серии» плеера (`EpisodeCardView`, режим карточки) | подъём | — |
| Расписание серий (`ScheduleViews`) | подъём | — |
| Кадры истории (`HistoryView`) | подъём | — |
| Плитки жанров и «Ещё» (`DiscoverTile`) | подъём | — |
| Баннер героя (`BannerButtonStyle`, белая пилюля) | свой стиль, без платтера | — |

Страница «Продолжить › Все» (`ContinueAllView`) на ТВ была списком строк с системным платтером. Теперь это наш
список, переложенный на ТВ (решение владельца 28.12.2026, вместо сетки карточек 6be284e): шапка стены (§9) — крупное
«Продолжить» и под ним «7 фильмов и сериалов · по дате просмотра», справа компактный переключатель «Все / Сериалы /
Фильмы» в фокусе чипов, его достигает Вверх с первой строки. Строки — общий `WallListRow` (кадр 288×162 с подъёмом,
название 30 pt, строки 23 pt, справа «вчера» и чип «▶ Смотреть», белый в фокусе). Строка в фокусе светлеет
(белый 0.14), белого платтера нет, «Смотреть» не перекрыт. Тот же ряд у «Новые серии › Все». `ContinueCard` остаётся
у Главной. На iPhone, iPad и Mac остаётся прежний список.

**Чипы и стеклянные кнопки ТВ (один стиль).** В покое — прозрачная капсула (белый 0.1; выбранный или с фильтром —
0.24), без стекла: белое стекло под белым фокусом сливалось. В фокусе — белая капсула, тёмный текст, ×1.06 и тень
(`chipButtonStyle` + `chipSelection` / `chipGlass`). Так у «Фильтры», «Что посмотреть?», «Случайная серия», сезонов,
типов Обзора, сортировок, «Смотреть» в строках и кнопок пустых и ошибочных состояний.

Вне решения: каналы вкладки «ТВ» (`TVChannelsView`) скрыты флагом, выключенным по умолчанию; `GenresListView` на ТВ
не открывается.

**Решение.**
- Все карточки ТВ берут один адаптер: `cardButtonStyle()` на кнопке и `artworkLift(cornerRadius:)` на её картинке
  (у «Продолжить» и у подборки сетки поднимается вся карточка с подписью на кадре). Платтера нет.
- Ряд карточек оставляет над собой `ChromeMetrics.cardFocusRoom` (30 pt на ТВ, 0 на остальных), чтобы поднятая
  карточка не заходила на заголовок полки. Карточка 430×242 вырастает примерно на 16 pt вверх.
- На iPhone, iPad и Mac ничего не меняется: там `cardButtonStyle` — это `.plain`, `artworkLift` ничего не делает,
  `cardFocusRoom` равен 0.
- **Тесты:** `testContinueAllIsTVList` (название, число, строка без платтера на поле 80, «Смотреть» справа берёт
  фокус, Вверх на переключатель, «Сериалы» фильтрует) и `testContinueCardLiftsWithoutPlatter`. Кнопка в фокусе той же ширины 430 и того же размера, что
  карточка в покое; поднятая карточка (минус 20 pt) ниже заголовка «Продолжить». Сетку подборок офлайн не
  проверить: фикстуры для полного списка подборок нет (она показывает ошибку сервера).

## §13 Крупные 4K и ✓

- **Раскладка.** На ТВ метка высотой 38, отступ 12. «4K»: шрифт 0.58·h, тёмная подложка. ✓ остаётся **зелёным** (`accent`) на тёмном круге.
- **Из PR #2:** хунки `CardStatusOverlay`/`QualityBadge` только про размер, без перекраски в белый.
- **id:** `card.status.watched`.
- **Тест:** unit в `ChromeMetricsTests`.

## §14 Тайтл раскрывается из постера

- **Поведение.**
  - Выбор постера: страница вырастает из него (`navigationTransition(.zoom)`).
  - «Назад»: страница складывается обратно в постер.
  - Тайтл, открытый кнопкой (например «О сериале»), появляется как обычно.
  - Арт и название видны сразу благодаря `preview`.
- **Скорость.** Системный zoom примерно 0,5 с. Замеряем записью симулятора и показываем владельцу. Если медленно, оставляем zoom только на «Назад» или отказываемся от пункта: длительность системного перехода не настраивается.
- **Reduce Motion:** `zoomNamespace = nil`, обычный переход.
- **Из PR #2:** `States/Navigation/ZoomOpening.swift`, хунк `AppRouteDestinations` в `RouteDestinations.swift`, `zoomsOpen`, `ArtworkZoomSource`.
- **Риск.** `matchedTransitionSource` обрезает подъём. Источник ставится под `hoverEffect`, как в PR #2.
- **UI:** открыть и закрыть тайтл; фокус вернулся на тот же постер.

## §15 Плеер: вкладка «Серии» и карточка «Инфо»

- **Поведение.**
  - Свайп вниз открывает системную «Инфо» (описание, год · жанры · страны, постер) и наши кнопки `infoViewActions`: «Следующая серия» (если есть) и «Начать сначала».
  - Рядом вкладка «Серии»: ряд карточек §10 по 340 pt, панель высотой 380. Фокус встаёт на текущую серию: это закрывает пункт ROADMAP про «Сезон 1».
  - Выбор серии переключает её, и панель закрывается.
  - **Скорость, PiP, таймер сна и пункт «Серии» в транспорт-баре остаются как сейчас.**
- **Из PR #2:**
  - `Features/tvOS/PlayerEpisodesTab.swift` (размеры из `ChromeMetrics`);
  - из `TVPlayerSlots`: только `episodesTab`, `infoActions`, `infoSymbol`, `closeInfo`;
  - `PlayerManager+Info.swift` (`itemMetadata`, `loadInfoPoster`) плюс поля `catalogItem`/`infoPoster` из хунка `PlayerManager.swift`. Условие — `PlatformChrome.playerFillsInfoCard` вместо `playerListsTracks`. Постер грузится через `ImagePipeline` (с фикстурами), а не через `URLSession.shared`. На iOS метаданные остаются прежними.
  - «Начать сначала» вызывает существующий `PlayerManager.startOver()`.
  - Хунки `install` про `PlayerButtonFlags` и speeds **не берём**.
- **Риск.** `customInfoViewControllers` ставим **один раз** в `install`: замена при открытых вкладках роняла AVKit (tvos.md §0).
- **id:** `player.episodesTab`, `player.episodesTab.card`.
- **UI** (фикстурное видео `-fixtureVideoURL`): Вниз → вкладка «Серии» существует → в фокусе карточка текущей серии.

## §16 Одинаковые поля во вкладках

- **Проблема.** Главная стоит на 80 pt (full-bleed), а Обзор и Библиотека на 160: системное поле 80 плюс наши 80.
- **Решение.** `fullBleedContent()` (хунк PR #2 в `ScreenInset.swift`) для ленты Обзора, Библиотеки, `WallPage` и `CollectionsView`. Профиль (PR #1) уже стоит на 80. Поиск оставляет `searchInset` 40 рядом с клавиатурой.
- **UI** `testTabsShareSideMargin`: `frame.minX` первой карточки на Главной, в Обзоре и Библиотеке = 80 ± 2.

## §17 Даты выхода серий (TVmaze) — все платформы

- **Тумблер** в «Просмотр» (`PlaybackSettingsRows`): «Даты выхода серий (TVmaze)», ключ `schedule.tvmaze`, id `profile.episodeSchedule`.
  - Пояснение: «Чтобы узнать даты, приложение отправляет в TVmaze номер сериала в IMDb (и, как любой запрос в интернет, ваш IP). Данные аккаунта не передаются. Даты: TVmaze, CC BY-SA».
  - Тумблер выключает **сам запрос**, а не только показ. Проверка сидит в `EpisodeScheduleLoader`: в `init` передаётся `isEnabled: @Sendable () -> Bool` (приложение читает ключ), и при `false` загрузчик сразу возвращает nil. При выключении кэш чистится.
- **Где видно** (страница тайтла общая):
  - строка выхода «Новая серия: среда, 30 декабря · С4 · Э11» / «Сериал завершён» под мета-строкой (ТВ — `MediaItemTVHeader`, iPhone/iPad/Mac — шапка/`MediaItemDescriptionCard`);
  - дата в подписи серии (ТВ — eyebrow карточки, iOS/Mac — `rowCaption` «52 мин · 26 авг.»);
  - будущие серии в конце ряда/списка, без нажатия (`UpcomingEpisodeCard` / строка с `isRow`);
  - атрибуция **«Даты: TVmaze»** мелким шрифтом цвета subtitle под строкой выхода, везде, где есть даты.
- **Из PR #2:**
  - `KinoPubKit/Schedule/EpisodeSchedule.swift` — как есть (`next`/`upcoming` уже принимают `now`) плюс `isEnabled`. User-Agent нейтральный, сессия ephemeral, кэш 6 ч в памяти;
  - `MediaItemModel+Schedule.swift` (`nextRelease`, `upcomingEpisodes`, `airDate`, `ReleaseText`);
  - тесты `EpisodeScheduleTests`.
- **Фикстура.**
  - `DesignFixtures.schedule(imdb:)` по образцу `details(id:)`: для фикстурного «Пацаны» следующая серия через 2 дня, одна вышедшая «ожидается», сериал продолжается.
  - Часы одни: `ScheduleClock.now` (app). При `-fixtureFixedDates` это фиксированная дата фикстур, иначе `Date()`.
  - Эти часы и их календарь передаются в `nextRelease`, `upcomingEpisodes`, в `ReleaseText.day/short` (вместо `isDateInToday`/`.now`) и в `UpcomingEpisodeCard` («ещё не вышла» / «скоро»). Иначе референсы `series-schedule` будут меняться каждый день.
  - Включается `-tvmazeSchedule YES`, сети в тестах нет.
- **Риск.** Это единственная правка раскладки вне ТВ: строка выхода, даты в строках серий и строки будущих серий на iPhone/iPad/Mac. Без данных (тумблер выключен) раскладка прежняя, кроме новой строки в настройках.
- **Умолчание.**
  - «Вкл.»: фичу увидят все, но приложение впервые без спроса сообщит третьей стороне, какие сериалы открывает пользователь (IMDb id + IP).
  - «Выкл.»: приватно, но фичу найдут немногие.
  - **Рекомендую «Выкл.»**: до сих пор приложение ходило только на kino.pub, и это обещание стоит сохранить. Строка в «Просмотре» с пояснением делает фичу находимой.
- **Тесты.**
  - unit (KinoPubKit): `parse`, `next` (airs/awaited/unknown/ended), «давно вышедшие не обещаем», `upcoming`. С `isEnabled = { false }` заглушка `URLProtocol` насчитывает 0 запросов.
  - UI ТВ: `title.release` и «Даты: TVmaze» существуют с флагом и отсутствуют без него.
  - iPad UI: то же.

---

## Тесты и снапшоты

- Аргументы всех ТВ UI-тестов: `-seedFixtures YES -simulateHTTPStatus 500 -readOnlyAccount YES -fixtureImages YES -fixtureFixedDates YES -mainRecoKind all -fixtureCatalog YES` (+ `-tvmazeSchedule YES` для §17).
- Каждый прогон с `timeout`, проверяем `Executed N>0`, при падении снимаем скриншот.
- **Ломаются и правятся:** `testHomeShelvesTakeFocus`, `testDiscoverBaseline`, `testKindChipOpensCatalog`, `testTitleEpisodesRowIsCards`, `testTitlePlotOpensFullText`, `testLibraryAndProfileTabs`, `testSearchResultFocusAndOpen`, `testProfileRowsWalkDownAndQualityMenuOpens` (новая строка §17 меняет число нажатий Вниз до «Выйти»).
- **Проверяются без правок:** тесты героя.
- **`TVScreenSnapshotTests`** (каждый перезапис — только после того, как владелец утвердит скриншоты «было/стало»):

| Пакет | Меняются референсы |
|---|---|
| 1 | home, discover, library, search, series, movie |
| 2 | home, discover, library (+ новые `wall`, `history`) |
| 3 | home, home-loading, discover |
| 4 | series, movie |
| 5 | search, series, profile (+ новые `series-schedule` на ТВ и iPad) |

Снапшоты iPhone/iPad/Mac не меняются в пакетах 1–4. В пакете 5 меняются референсы профиля/настроек на iPad, iPhone и Mac (строка тумблера §17) и добавляется `series-schedule` на iPad.

## Строки

- Все новые ключи — только в `Localizable.xcstrings` приложения, в KinoPubUI строк нет.
- Новые ключи:
  - `Schedule_*`, включая «Даты: TVmaze», заголовок и пояснение тумблера;
  - «N из M» для страниц героя;
  - `Shelf_MoreKinds`, `Player_StartOver`;
  - чипы типов поиска, просмотры подборки, «N тайтлов» на стене.
- Из хунка xcstrings PR #2 ключи переносятся по одному, файл целиком не берём.
- Ключ вставляется рядом с родственными, формат файла сохраняется: JSON с отступом 2 пробела, без перевода строки в конце.

## Порядок: 5 пакетов, маленькие коммиты

Каждый коммит собирается на iPad, iPhone, Mac и tvOS; проходят `swift test` и затронутые UI-тесты.

1. **Пакет 1 — дёшево и заметно.**
   - 1.1 Поля `ChromeMetrics` с нейтральными значениями + `ChromeMetricsTests`.
   - 1.2 §16 `fullBleedContent`.
   - 1.3 §12 `cardButtonStyle`/`artworkLift` + `liftsArtwork` в `ContentItemView`.
   - 1.4 §13 метки.
   - 1.5 §4 `PageFocus` + «Все ›».
2. **Пакет 2 — фон и стены.**
   - 2.1 §1 `ArtWash.capped` + тесты.
   - 2.2 §1 `FocusedArt` на Главной, в Обзоре и Библиотеке.
   - 2.3 §9 `WallPage` для «Все ›».
   - 2.4 §9 жанр и история.
   - 2.5 Шапка Библиотеки без дубля.
3. **Пакет 3 — Главная и Обзор.**
   - 3.1 §3 `HeroPages` + тесты.
   - 3.2 §3 `HeroPager` на Главной.
   - 3.3 §5 полки Библиотеки.
   - 3.4 §6 разделение и `DiscoverHeroView`.
   - 3.5 §6 «Ещё».
   - 3.6 §7 плитки.
   - 3.7 §8 подборки.
4. **Пакет 4 — тайтл.**
   - 4.1 §2 `preview` + `TitleStage`.
   - 4.2 §2 колонки шапки.
   - 4.3 §10 карточка серии.
   - 4.4 §14 zoom (с замером скорости).
5. **Пакет 5 — данные и плеер.**
   - 5.1 §17 `EpisodeSchedule` + тесты.
   - 5.2 §17 тумблер и фикстура.
   - 5.3 §17 вывод на всех платформах.
   - 5.4 §11 `SearchKindGroups` + чипы.
   - 5.5 §15 «Инфо».
   - 5.6 §15 вкладка «Серии».

## Вопросы владельцу

1. TVmaze по умолчанию **выключен** (рекомендация) или включён?
2. Подъём без платтера (§12) — для всех постеров ТВ (рекомендация) или только в Библиотеке?
3. «Все ›» у полок не в фокусе скрывать совсем (рекомендация) или показывать приглушённым?
4. Если системный zoom (§14) окажется медленным: оставить zoom только на «Назад» или убрать пункт?
5. В Обзоре на ТВ по умолчанию «Фильмы» или последний выбранный тип?

## Решения по открытым вопросам (28.12.2026)

Приняты по рекомендациям, финально подтверждает владелец на ревью скриншотов:
1. TVmaze по умолчанию **включён** (так владельцу было обещано без возражений; переключатель в «Просмотре» с пояснением, что номер IMDb сериала уходит в TVmaze). Легко поменять на выключенный.
2. Подъём без платтера — для всех постеров ТВ.
3. «Все ›» у полок не в фокусе скрыт совсем.
4. Если системный zoom медленный — zoom остаётся только на «Назад».
5. Обзор на ТВ открывается на последнем выбранном типе (по умолчанию «Фильмы»).
