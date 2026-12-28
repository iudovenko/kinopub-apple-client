# KinoPub для Mac: архитектура реализации

Основа: утверждённый дизайн `docs/specs/mac.md` и канвас «KinoPub — Mac» (доски 0–9).
Цель: родное Mac-приложение, причём большая часть кода общая с iPad и iPhone. Никаких форков экранов.

Дата исследования: 2026-12-16. Сборка macOS запускалась (см. §5).
Статус: **сделано.** Модель «общие экраны + тонкие адаптеры» из этого документа — правило всего проекта (CLAUDE.md), не только Mac.

---

## 1. Подход: нативный SwiftUI-таргет macOS (тот же таргет, что iOS)

**Решение.** Собираем существующий мультиплатформенный таргет `KinoPubAppleClient` под `macosx` как
нативное macOS-приложение на SwiftUI (AppKit под капотом). Отдельного таргета или проекта не будет. Catalyst
и «Designed for iPad» не используем.

Почему:

| Критерий | Нативный SwiftUI (выбран) | Catalyst | Designed for iPad |
|---|---|---|---|
| Таргет уже готов | Да: `SDKROOT = auto`, `SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx"`, `LD_RUNPATH_SEARCH_PATHS[sdk=macosx*]`, sandbox-entitlements. Пакеты объявляют `.macOS(.v26)` и **уже компилируются под macOS** (проверено). | Нужно включать `SUPPORTS_MACCATALYST`, пакеты пересобираются как `ios-macabi`. | Ноль кода. |
| Ощущение Mac из спеки (меню, `Settings`, отдельное окно плеера, `.searchable` в тулбаре, hover, ⌘-команды, плавающий сайдбар Tahoe) | Всё это родные API SwiftUI на macOS: `Settings {}`, `.commands`, `WindowGroup(id:for:)`, `openWindow`, `.onHover`, `.onKeyPress`, `FocusedValue`. | Часть есть (меню через `UIMenuBuilder`), но `Settings`-сцена, `NSWindow`-уровни, `AVPlayerView`, `NSOpenPanel` идут через мосты и выглядят «айпадно». Плюс idiom `.mac` ломает iPad-раскладки. | Нет меню, нет ресайза, плеер внутри окна. Спека это прямо отвергает (вариант B). |
| Переиспользование | Весь SwiftUI-код общий. Отличия закрываются тонкими адаптерами (§3). | Тоже высокое, но UIKit-код (жесты `NativePlayerView`, `UIApplication`) «работает», хотя на Mac нелеп. | 100 %, но это не Mac. |
| Существующий задел | `Features/macOS/*`, `NSApplicationDelegateAdaptor`, `WindowSettings`, ветки `#if os(macOS)` уже есть. | Задел пришлось бы выбросить. | — |

Важная находка: `EnvironmentValues.horizontalSizeClass` есть в macOS SDK (`@available(macOS 10.15)`,
get/set, back-deployed). Поэтому около 20 общих экранов с `sizeClass == .regular ? … : …` компилируются под Mac.
Но значение по умолчанию на Mac не гарантировано (вероятно `nil`, тогда экраны свалились бы в телефонные
ветки), поэтому задаём его явно. Одна строка в
корне Mac-окна, `.environment(\.horizontalSizeClass, .regular)`, переводит их все на iPad-раскладку, а её
спека и требует («как на iPad»). Это главный рычаг переиспользования (§3.1).

---

## 2. Карта переиспользования

Обозначения:
- **О**: общий как есть;
- **А**: общий, с маленьким адаптером (модификатор или ветка ≤10 строк);
- **M**: только Mac (новый файл, целиком под `#if os(macOS)`).

### 2.1 Пакеты

| Модуль | Статус | Что делать |
|---|---|---|
| `KinoPubBackend` (API, модели, плагины, сервисы) | **О** | Ничего. Компилируется под macOS. |
| `KinoPubLogging` | **О** | Ничего. |
| `KinoPubKit`: `DownloadManager`, HLS-загрузка, `LocalHLSServer`, `DownloadedFilesDatabase` | **А** | Вынести корень хранения в один провайдер `DownloadsLocation` (сейчас `documentDirectory` захардкожен в `FileSaver.swift:33`, `DownloadedFileInfo.swift:37`, `LocalHLSServer.swift:17`, `DownloadsCatalog.swift:145,166`). На Mac он даёт контейнер по умолчанию или выбранную пользователем папку (security-scoped bookmark). `backgroundCompletionHandler` на Mac просто не вызывается; фоновая сессия работает, пока приложение запущено (§4.10). |
| `KinoPubUI`: компоненты, фильтры, `ContentItemView`, `CachedImage`, цвета | **А** | Сюда же новый файл `Platform/PlatformAdapters.swift` (§3.2): `PlatformFont`, `.inlineNavigationTitle()`, `.hidesNavigationBar()`, плейсменты тулбара, `.posterHover(...)`. `ImagePipeline.swift:63` уже под `canImport(UIKit)`: на Mac добавить сброс памяти по `NSApplication.didResignActiveNotification` (необязательно). |
| `KinoPubPlayer` (политики: таймер сна, математика жестов) | **О** + новое | Сюда кладём новую чистую логику Mac-плеера: таблицу клавиш `PlayerKeyMap` (клавиша → `PlayerCommand`) и политику автоскрытия контролов. Тестируется `swift test` на Mac. |

### 2.2 Слой приложения: состояние, сервисы

| Файл | Статус | Примечание |
|---|---|---|
| `Context/AppContext.swift`, `Services/*` (Auth, AccessToken, User, Configuration, Download/Providers) | **О** | |
| `Services/KeychainStorage/KeychainStorageImpl.swift` | **А** | На macOS добавить `kSecUseDataProtectionKeychain: true` в запрос. Иначе используется legacy login keychain с ACL-диалогами при пересборке debug-билда. Вход и токен остаются общими. |
| `States/Auth/AuthState.swift`, `States/Error/*` | **О** | |
| `States/Navigation/NavigationState.swift` | **А** | Добавить `.history`, `.folder(id)`. Убрать Mac-ветки `PlayerLink` и `divertPlayer`: плеер одинаково открывается через `player` (§3.4). Переносится из `App` в корень окна (по одному на окно, §3.5). |
| `States/Navigation/NavigationTabs.swift` | **А** | Новые кейсы `history`, `folder(Int)` (iOS их не использует). |
| `States/Navigation/RouteDestinations.swift`, `AppRoute.swift` | **А** | `pushedPlayer` → везде `EmptyView` (плеер никогда не пушится). `#if` уходит. |
| `Custom/LogExport.swift` | **А** | На Mac `ShareLink(item: file.url)` или `NSSharingServicePicker`. Шапка: `ProcessInfo.operatingSystemVersionString`. События: `NSApplication.*Notification`. |
| `Custom/BestVideoQualityFinder.swift` | **А** | Размер экрана: `NSScreen.main?.frame` × `backingScaleFactor`. Убрать отдельную Mac-ветку «первый файл». |
| `Custom/WindowSettings.swift` | **M** (переписать) | `alwaysOnTop` только для окон плеера (по `NSWindow.identifier`, §4.6). |
| `Custom/NetworkMonitor`, `LazyModel`, `ChipFlow`, `String+Localization`, `Bundle+Data` | **О** | |

### 2.3 Экраны

| Экран и файлы | Статус | Адаптер |
|---|---|---|
| Главная: `Features/Main/MainView.swift`, `MainShelvesHeader`, `Shelves/*`, `Continue/*` | **А** | `.toolbar(..., for: .navigationBar)` → `.hidesNavigationBar(_:)`. `UIFont` в `ContinueWatchingView` (`scoresThatFit`, `fullCaptionsFit`) → `PlatformFont`. `Color(uiColor: .secondarySystemFill)` → `Color.KinoPub.skeleton`. Pull-to-refresh остаётся. На Mac добавляется ⌘R, который через `FocusedValue` вызывает тот же `reload`. Haze: `.backgroundExtensionEffect()` (доступен на обеих ОС, полезен и iPad). |
| Обзор: `Features/Search/SearchView.swift`, `DiscoverTypeBar`, `ShelfListView`, `GenresListView`, `Recommendation*`, `PagedItemsGridView`, `Collections/*` | **А** | `.topBarTrailing` → `.primaryTrailing`. `navigationBarTitleDisplayMode(.inline)` → `.inlineNavigationTitle()`. Фильтры ★А: та же `CatalogFilterBar` из KinoPubUI. На iPad чип открывает `.sheet`, на Mac `.popover`, через модификатор `.filterPresentation(item:)` (§3.2). Содержимое секций общее. |
| Поиск: `SearchModel`, `SearchResultRow`, `RecentSearches`, `PosterGrid` | **О** + **M** шов | Модель и выдача общие. Различается только место: iOS — вкладка `role: .search`, Mac — `.searchable(placement: .toolbar)` на детали `NavigationSplitView` в `MacMainWindow` (§4.3). Экран выдачи — тот же `SearchView(role: .search)`. |
| Страница тайтла: `Features/MediaItem/*` (View, Model+, Subviews, Season, Download) | **А** | Уже `isRegular = true` на Mac. Убрать `playRequest`/`navigationDestination` → `navigationState.player = …` как на iOS. `PhoneTitleBar` остаётся iOS-only. `menuActionDismissBehavior(.disabled)` (ошибка сборки) → под `#if os(iOS)`. Hover и двойной клик по серии: модификатор `.episodeRowInteractions(...)` в `EpisodeCardView`, на iOS no-op. `PlotTruncation` переходит на `PlatformFont`. |
| Плеер: `Features/Player/PlayerManager*.swift` (7 файлов, ~1,4 тыс. строк) | **О/А** | Вся логика общая: метки, Up Next, медиа-выбор, журнал, таймер сна. Ошибки сборки: `usesExternalPlaybackWhileExternalScreenIsActive`, `externalMetadata` → `#if os(iOS)`. На Mac Now Playing через `MPNowPlayingInfoCenter` (есть на macOS). |
| Плеер: `PlayerView.swift` | **А** | Оверлеи (статус, конечная карточка, следующая серия, «Начать сначала», HUD, панель серий) общие. Различаются только поверхность видео, транспорт и окно: `videoPlayer` → `PlayerVideoSurface` (iOS: `NativePlayerView`, Mac: `MacPlayerSurface`). Логика `onDisappear` (stop + сохранение позиции) становится общей, сейчас она только iOS. Ориентация и idle-таймер вынесены в `.playerSystemIntegration(isPlaying:)` (iOS: `isIdleTimerDisabled` + ориентация, Mac: `IOPMAssertion`). |
| Плеер: `NativePlayerView.swift` | iOS-only | Не трогаем. |
| Плеер: `PlayerEpisodesPanel`, `PlayerContinueWatchingView` | **О** | Панель — trailing-оверлей 368 pt (ветка «не телефон»), уже есть. |
| Плеер Mac: транспорт, окно, клавиши | **M** | `Features/macOS/Player/MacPlayerSurface.swift`, `MacPlayerControls.swift`, `MacPlayerWindow.swift` (§4.5). |
| Закладки: `Features/Bookmarks/List/*` | **А** | `BookmarksView` получает необязательный `folderId` (папка из сайдбара). Остальное общее. |
| Загрузки: `Features/Downloads/*` | **А** | `EditMode` и `listRowSpacing` (ошибки сборки) → модификатор `.downloadsListStyle(editing:)`. На Mac выбор в `List(selection:)` есть всегда, без режима правки. Строки 82 pt и обложка 44×66 — параметры `DownloadedItemView`, на iPad по умолчанию те же. Тулбар: `.primaryTrailing`. «Показать в Finder» — Mac-пункт в том же `ToolbarItemGroup` под `#if`. |
| Библиотека: `Features/Library/LibraryView.swift` | iOS (на Mac не используется, ★А) | |
| История: `Features/Profile/HistoryView.swift` | **О** | `Color(uiColor:)` → `Color.KinoPub.fill`. На Mac — строка сайдбара. |
| Профиль: `Features/Profile/ProfileView.swift` | iOS. Группы общие (**А**) | Тела `SettingsGroup` (Просмотр, Загрузки, Главная, Приложение, Аккаунт) выносятся в `Features/Settings/SettingsSections.swift`: `PlaybackSettingsRows`, `DownloadSettingsRows`, `HomeSettingsRows`, `AccountSettingsRows`. `ProfileView` (iPad, iPhone) и `MacSettingsView` (вкладки) собирают их каждый в свой контейнер. Ключи `@AppStorage` одни и те же. |
| Персона: `PersonFilmographyView` | **А** | `.inlineNavigationTitle()`. |
| Вход: `Features/Auth/*` | **А** | `AuthModel.openActivationURL` на Mac ничего не делает. Перенести открытие во View через `@Environment(\.openURL)` (одинаково на обеих ОС, `UIApplication` из модели уходит). |
| ТВ: `Features/TV/*` | **А** | `LiveVideoView` (UIKit) → общий `PlayerVideoSurface` (Mac: `AVPlayerView` со стилем `.floating`). ТВ за фичефлагом, поэтому минимально. |
| Оболочка iOS: `Features/Root/TabsNavigationView.swift` | iOS-only | Обернуть файл в `#if os(iOS)` (ошибка `onScrollDown`). |
| Оболочка Mac: `Features/macOS/Sidebar/*`, `Settings/*` | **M** | Переписываются (§4.1, §4.7). |
| `App/KinoPubAppleClientApp.swift`, `App/AppDelegate.swift` | **А** | Сцены по платформам (§3.5). |

**Оценка доли.** Сейчас в приложении ~14,8 тыс. строк фич плюс пакеты. Новое Mac-only: оболочка, сайдбар,
Settings, команды, окно и контролы плеера — порядка 1,5–2 тыс. строк. Адаптеры — ~300 строк. Итого общего
кода **около 90 %**.

---

## 3. Паттерн адаптеров

Правило: **экран один, разница живёт в адаптере**. В экране допустим только вызов модификатора или
environment-значения, а `#if os` внутри `body` экрана не допускается. `#if` пишется в трёх местах:
1. в файлах адаптеров (`KinoPubUI/Platform/PlatformAdapters.swift`, `KinoPubAppleClient/Platform/*.swift`);
2. в Mac-only файлах (`Features/macOS/**`, целиком под `#if os(macOS)`, как сейчас);
3. в сценах `App`.

Проект на `PBXFileSystemSynchronizedRootGroup`: новый файл сам попадает в таргет на обеих платформах. Поэтому
Mac-only файлы оборачиваются в `#if os(macOS)` целиком.

### 3.1 Корневые environment-значения (одна точка на окно)

```swift
// Features/macOS/Shell/MacMainWindow.swift
MacMainWindow()
  .environment(\.horizontalSizeClass, .regular)   // все общие экраны берут iPad-раскладку
  .environment(\.screenInset, 20)
  .environment(\.platformChrome, .mac)            // для редких мест, где нужен не размер, а «это Mac»
```

`platformChrome` (`enum PlatformChrome { case phone, pad, mac }`) живёт в KinoPubUI. На iOS он выводится в
корне `TabsNavigationView` из `horizontalSizeClass`. Экраны используют его вместо `#if`, например для
«‹» на странице тайтла: `if chrome != .mac { floatingBack }`.

### 3.2 Платформенные модификаторы (KinoPubUI/Platform/PlatformAdapters.swift)

```swift
#if canImport(UIKit)
public typealias PlatformFont = UIFont
#else
public typealias PlatformFont = NSFont
#endif

public extension ToolbarItemPlacement {
  /// Правый край навбара на iOS, основной слот тулбара окна на Mac.
  static var primaryTrailing: ToolbarItemPlacement {
    #if os(iOS)
    .topBarTrailing
    #else
    .primaryAction
    #endif
  }
  static var secondaryLeading: ToolbarItemPlacement {
    #if os(iOS)
    .topBarLeading
    #else
    .navigation
    #endif
  }
}

public extension View {
  /// Маленький заголовок в навбаре (на Mac заголовок всегда в тулбаре).
  func inlineNavigationTitle() -> some View {
    #if os(iOS)
    navigationBarTitleDisplayMode(.inline)
    #else
    self
    #endif
  }

  /// Спрятать навбар (iPad-главная). На Mac тулбар окна остаётся: там кнопки назад и поиск.
  func hidesNavigationBar(_ hidden: Bool) -> some View {
    #if os(iOS)
    toolbar(hidden ? .hidden : .automatic, for: .navigationBar)
    #else
    self
    #endif
  }

  /// Шит на iOS, поповер на Mac (чипы фильтров, выбор папки закладок).
  func adaptivePresentation<Item: Identifiable, C: View>(item: Binding<Item?>,
                                                        @ViewBuilder content: @escaping (Item) -> C) -> some View {
    #if os(iOS)
    sheet(item: item, content: content)
    #else
    popover(item: item, arrowEdge: .bottom, content: content)
    #endif
  }

  /// Hover-оверлей постера на Mac (▶, «···», подъём, тень). На iOS ничего не делает.
  func posterHover(play: (() -> Void)?, menu: (() -> Void)?) -> some View {
    modifier(PosterHoverModifier(play: play, menu: menu))   // тело модификатора — под #if os(macOS)
  }
}
```

`posterHover` ставится один раз внутри `ContentItemView`, это общая ячейка `PosterShelf` и `PosterGrid`. Так
hover получают все сетки и полки. ▶ берётся из environment-действия `\.playTitle` (§3.4), «···» из того же
`PosterContextMenu`.

### 3.3 Обёртки над системными видами (один тип, две реализации)

```swift
// Features/Player/PlayerVideoSurface.swift (общий файл, один из немногих с #if)
struct PlayerVideoSurface: View {
  @ObservedObject var manager: PlayerManager
  var onInteraction: () -> Void
  var onClose: () -> Void
  var body: some View {
    #if os(iOS)
    NativePlayerView(manager: manager, onInteraction: onInteraction, onSwipeDown: onClose)
    #else
    MacPlayerSurface(manager: manager, onInteraction: onInteraction)   // AVPlayerLayer + PiP + наши контролы
    #endif
  }
}
```

Так же устроены `PlayerSystemIntegration` (idle-таймер / `IOPMAssertion`, ориентация) и `ShareFileButton`
(`ActivityView` / `ShareLink`).

### 3.4 Действия через environment вместо `#if` в местах вызова

Сейчас плеер на Mac открывается тремя разными способами: push в `PlayerLink`, `playRequest` в `MediaItemView`
и `pushedPlayer`. Это сводится к одному каналу.

```swift
// Каждый вызывающий код — один и тот же на всех ОС:
navigationState.player = PlayerPresentation(item: item, watchMode: .media)

// Корень окна — платформенный презентер (один модификатор):
extension View {
  func playerPresentation() -> some View { modifier(PlayerPresenter()) }
}
struct PlayerPresenter: ViewModifier {
  @Environment(NavigationState.self) var nav
  #if os(macOS)
  @Environment(\.openWindow) var openWindow
  @Environment(PlayerSessions.self) var sessions
  #endif
  func body(content: Content) -> some View {
    #if os(iOS)
    content.fullScreenCover(item: $nav.player, onDismiss: nav.playerDidDismiss) { PlayerScene($0) }
    #else
    content.onChange(of: nav.player?.id) { _, id in
      guard let p = nav.player else { return }
      openWindow(id: "player", value: sessions.register(p))   // UUID → presentation
      nav.player = nil
    }
    #endif
  }
}
```

- **Окна без `NavigationState`.** `@Environment(NavigationState.self)` без объекта — фатальная ошибка SwiftUI.
  Он есть в 13 файлах фич. Из них в окне плеера рисуется только `PlayerView` (`PlayerEpisodesPanel` его не читает),
  и `PlayerView` переходит на `PlayerHost`. В `Settings` рисуются только общие `SettingsSections`: они
  `NavigationState` не читают, строка «История» идёт через `MainWindowRouter`. `ProfileView` на Mac не
  используется. Правило: в этих двух сценах — ни одного вида, читающего `NavigationState`. Mac UI-тест открывает
  обе сцены и этим ловит нарушение.
- `PlayerPresentation` содержит `any PlayableItem`, поэтому он не `Codable` и не может быть значением
  `WindowGroup(for:)`. Окно получает `UUID`, а app-level `PlayerSessions` (`@Observable`) хранит
  `UUID → PlayerPresentation`. Если окно восстановлено после перезапуска с неизвестным id, оно закрывается само.
- Из `PlayerView` выносится зависимость от `NavigationState` в действие `\.playerHost: PlayerHost`:
  `close()`, `openShow(id:)`, `isClosing`. iOS реализует его через `navigationState.player = nil` + `push`,
  Mac — через `dismissWindow` + `MainWindowRouter.open(.episodes(id))`.
- ▶ на постере (hover, Space, меню «Смотреть») использует `\.playTitle`, а оно ставит `navigationState.player`.

### 3.5 Контейнер навигации на платформу и сцены

```swift
@main struct KinoPubAppleClientApp: App {
  // app-level, общее для всех окон:
  @State var authState = …; @State var errorHandler = …; @State var network = NetworkMonitor.shared
  #if os(macOS)
  @State var playerSessions = PlayerSessions(); @State var router = MainWindowRouter()
  #endif

  var body: some Scene {
    WindowGroup(id: "main") {
      AppWindowRoot()            // создаёт СВОЙ NavigationState (@State) — по одному на окно
        .appEnvironment(...)     // appContext, auth, errors, network — одним модификатором
    }
    #if os(macOS)
    .defaultSize(width: 1440, height: 900)
    .windowResizability(.automatic)
    .commands { KinoPubCommands() }                 // §4.4

    WindowGroup(id: "player", for: UUID.self) { $id in
      MacPlayerWindow(sessionId: id).appEnvironment(...)
    }
    .windowStyle(.hiddenTitleBar)
    .windowToolbarStyle(.unifiedCompact)
    .defaultSize(width: 1280, height: 720)

    Settings { MacSettingsView().appEnvironment(...) }
    #endif
  }
}

struct AppWindowRoot: View {
  @State private var navigationState = NavigationState()
  var body: some View {
    #if os(iOS)
    TabsNavigationView()
    #else
    MacMainWindow()
    #endif
  }   // + .environment(navigationState).playerPresentation().focusedSceneValue(\.navigationState, navigationState)
}
```

- `NavigationState` переезжает из `App` в окно. Тогда ⌘N на Mac и мультиоконность iPad не делят общий выбор.
  Логика iOS не меняется.
- Общие модификаторы корня (`titleNavigation`, `standardPosterContextActions`, `watchStatus`,
  `WatchStatusStore.reload`, офлайн-баннер, auth-шит, `authState.check()`) сейчас дублируются в
  `TabsNavigationView` и `SidebarView`. Их выносим в один `.appChrome()` и применяем в обоих контейнерах.
- Тёмная тема: `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` на Mac не действует. Нужно
  `NSApp.appearance = NSAppearance(named: .darkAqua)` в `applicationDidFinishLaunching`. Это покрывает и
  `Settings`, и меню.

---

## 4. Mac-only части: что и где

Все новые файлы лежат в `KinoPubAppleClient/Features/macOS/`, каждый целиком под `#if os(macOS)`.

| # | Часть (раздел спеки) | Файл | Суть |
|---|---|---|---|
| 4.1 | Окно и сайдбар (§1) | `Shell/MacMainWindow.swift` (вместо `SidebarView`), `Sidebar/Sidebar.swift` (переписать), `Sidebar/SidebarDetail.swift` (вместо `SidebarNavigationDetail`) | `NavigationSplitView(columnVisibility:)`, колонка 200/232/280. `List(selection:)`: Главная, Обзор, ТВ (по флагу), «Библиотека» (Закладки с бейджем загрузок, Загрузки, История), «Папки» с `.dropDestination`. Внизу `.safeAreaInset(edge: .bottom)` с «Аккаунтом» → `openSettings()`. Каждая секция в своём `NavigationStack(path:)` с `.appRouteDestinations` (как на iPad). Каталоги (`BookmarksCatalog`, `DownloadsCatalog`) хранятся в `@State` контейнера, а не создаются в `body`, как сейчас. Узкое окно: `onGeometryChange` < 1100 → `.detailOnly`, если пользователь не переключал вручную (флаг в `NavigationState`). |
| 4.2 | Hover и фокус постеров (§2) | `KinoPubUI/Platform/PosterHover.swift` (+ `PosterFocus`) | Hover: подъём, тень, ▶, «···». Фокус: `.focusable()` + своё кольцо, `.onMoveCommand`, Return / Space. ‹ › у полки — `.shelfPaging()` в `PosterShelf`, на iOS no-op. |
| 4.3 | Поиск в тулбаре (§4) | `Shell/MacMainWindow.swift` | `.searchable(text: $search.query, placement: .toolbar)` + `.searchFocused($focused)`. Если запрос не пуст, деталь показывает общий `SearchView(role: .search)` с той же `SearchModel`, что во вкладке поиска iOS. Esc очищает поле, ⌘F фокусирует его (из команды через `FocusedValue`). |
| 4.4 | Меню и шорткаты (§7) | `Commands/KinoPubCommands.swift`, `Commands/FocusedValues.swift` | `CommandGroup(replacing: .newItem)`, «Файл» (действия над тайтлом через `@FocusedValue(\.selectedTitle)`), `SidebarCommands()` + «Вид» ⌘1–⌘5 / ⌘F / ⌘R / ⌘[ ⌘], `CommandMenu("Воспроизведение")` через `@FocusedObject PlayerManager`, «Окно» (поверх всех окон, ⌘0), «Справка». `focusedSceneValue` ставят: окно (`navigationState`, `reload`), постер и страница тайтла (`selectedTitle`), окно плеера (`PlayerManager`). Команды вызывают те же методы моделей, что и кнопки. |
| 4.5 | Окно плеера (§5) | `Player/MacPlayerWindow.swift`, `Player/MacPlayerSurface.swift`, `Player/MacPlayerControls.swift`, `Player/WindowAccessor.swift` | **Видео:** `NSViewRepresentable` с `AVPlayerLayer`. **PiP:** `AVPictureInPictureController(playerLayer:)` (на macOS есть, проверено по SDK). У `AVPlayerView` в заголовках нет метода программного старта PiP, только `allowsPictureInPicturePlayback` и делегат, поэтому план — слой. Проверить в начале шага 7; если `AVPlayerView(.none)` всё же позволяет, взять его. **Транспорт:** своя стеклянная панель (время, скраб с превью, ±10, следующая серия, Серии, аудио/субтитры/скорость/качество — те же `Menu`, что `settingsMenu` в `PlayerView`, вынесенные в общий `PlayerSettingsMenu`). AirPlay — `AVRoutePickerView` в `NSViewRepresentable`. Полный экран — `window.toggleFullScreen`. **Окно:** `WindowAccessor` задаёт `contentAspectRatio` 16:9, `identifier = "player"`, уровень по `alwaysOnTop`. Автоскрытие через 3 с вместе со светофором (`standardWindowButton(...).alphaValue`) и `NSCursor.setHiddenUntilMouseMoves`. **Клавиши:** `.onKeyPress` → `PlayerKeyMap` (в `KinoPubPlayer`, тестируемо) → методы `PlayerManager`. **Сон:** `IOPMAssertionCreateWithName(kIOPMAssertionTypeNoDisplaySleep)` в `PlayerSystemIntegration`. **Закрытие:** ⌘W → `onDisappear` → общий `stop()` → `PlayerManager+WatchMarks` сохраняет позицию. Затем `PlayerSessions.remove(id)` и `playerDismissals += 1` у главного окна (чтобы обновились метки). |
| 4.6 | «Плеер поверх всех окон» | `Custom/WindowSettings.swift` (переписать) | `NSApp.windows.filter { $0.identifier?.rawValue == "player" }`. Применяется при смене значения и при открытии нового окна плеера. Хранение — `@AppStorage("alwaysOnTop")` (ключ тот же). |
| 4.7 | Settings, 5 вкладок (§6) | `Settings/MacSettingsView.swift` (вместо `SettingsView`) | `TabView` + `.tabItem`, ширина 720, `Form{}.formStyle(.grouped)`, `.tint(.white)`. Строки берутся из общих `SettingsSections.swift` (§2.3). Mac-only строки: «Окно плеера», «Папка загрузок» (`NSOpenPanel` + bookmark через `DownloadsLocation`), «Язык» (`x-apple.systempreferences:com.apple.Localization-Settings.extension`). |
| 4.8 | «Аккаунт» → Settings | `Sidebar/SidebarAccountRow.swift` + `MacSettingsView` | Строка: `@Environment(\.openSettings)` + `@AppStorage("mac.settings.tab") = "account"` (вкладка привязана к этому ключу). «История просмотров» во вкладке → `MainWindowRouter.select(.history)` + `openWindow(id: "main")`. Главное окно читает `router.pending` и сбрасывает. Подписка — тот же `ProfileModel`. «Выйти…» — та же confirmation с ключами `Profile_Logout_*`. |
| 4.9 | Список загрузок (§8) | общий `DownloadsView` + `.downloadsListStyle` | Двойной клик: `.onTapGesture(count: 2)` в строке через `\.playTitle`. ⌘⌫ — `.onDeleteCommand` (есть только на Mac, тоже через адаптер). «Показать в Finder»: `NSWorkspace.shared.activateFileViewerSelecting`. |
| 4.10 | Загрузки на macOS | `KinoPubKit/Downloading/DownloadsLocation.swift` | Фоновая `URLSession` работает в процессе. Обработчик `handleEventsForBackgroundURLSession` и `sessionSendsLaunchEvents` на Mac не нужны. При запуске `getAllTasks` подхватывает задачи, которые система докачала за предыдущий сеанс; это то же, что делает iOS-путь. «Только по Wi‑Fi» на Mac → `allowsExpensiveNetworkAccess` (как сейчас). |
| 4.11 | `AppDelegate` (macOS) | `App/AppDelegate.swift` | Тёмная тема, `applicationShouldTerminateAfterLastWindowClosed = false`, `application(_:open:)` для ссылок `kino.pub` (→ `MainWindowRouter`). |
| 4.12 | Обои под сайдбаром | общие `MainView` / `MediaItemHeaderView` | `.backgroundExtensionEffect()` на haze и бэкдропе. API общее: на iPad тоже ничего не ломает. |

---

## 5. Сборка macOS: что упало и как чинить

Команда из задачи (с `timeout 900`) отработала до конца: **BUILD FAILED, exit 65**. Ошибки проявляются цепочкой:
пока не исправлена ошибка уровня проекта, Swift-файлы не компилируются. Поэтому я пересобирал с override'ами в
командной строке. Код не менялся.

**Уровень проекта (2 блокера):**

1. `Launch Screen.storyboard: error: iOS storyboards do not support target device type "mac".`
   Исправление: в target build settings добавить
   `EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*] = *.storyboard`, а ключ
   `INFOPLIST_KEY_UILaunchStoryboardName` сделать `[sdk=iphone*]`. Проверено: override `*.storyboard` убирает
   ошибку. Буквальное `Launch Screen.storyboard` **не работает**: настройка — список через пробел, и она
   распалась на `Launch` и `Screen.storyboard`. Если имя нужно буквально, пробел экранируется
   (`Launch\ Screen.storyboard`).
2. `compiling for macOS 13.0, but module 'KinoPubBackend' has a minimum deployment target of macOS 26.0`.
   Исправление: `MACOSX_DEPLOYMENT_TARGET = 26.0` в Debug и Release таргета и проекта (сейчас 13.0 в 4 местах
   `project.pbxproj`).

**Swift: 38 ошибок в 16 файлах** (после двух override'ов). Пакеты компилируются чисто.

| Группа | Файлы | Адаптер |
|---|---|---|
| `navigationBarTitleDisplayMode` unavailable (×6) | `RecommendedForYouShelf:142`, `PersonFilmographyView:35`, `CollectionDetailView:41,97`, `CollectionsView:47`, `GenresListView:48` | `.inlineNavigationTitle()` |
| `topBarTrailing` / `topBarLeading` (×6) | `DownloadsView:99,111,120`, `CollectionDetailView:99`, `CollectionsView:50`, `SearchView:116` | `.primaryTrailing` / `.secondaryLeading` |
| `.navigationBar` placement | `MainView:149` | `.hidesNavigationBar(_:)` |
| `EditMode`, `editMode`, `listRowSpacing` | `DownloadsView:22,160,163` | `.downloadsListStyle(editing:)` |
| `UIFont` (×4), `Color(uiColor:)` (×2) | `ContinueWatchingView:441,714–734`, `HistoryView:75` | `PlatformFont`, `Color.KinoPub.skeleton/fill` |
| `menuActionDismissBehavior(.disabled)` | `MediaItemDescriptionCard:552` | под `#if os(iOS)` (на Mac меню и так закрывается) |
| `usesExternalPlaybackWhileExternalScreenIsActive`, `externalMetadata` | `PlayerManager:155,476,482`, `LivePlayerView:137` | `#if os(iOS)`. На Mac метаданные идут через `MPNowPlayingInfoCenter`. |
| `UIInterfaceOrientationMask`, `isPhone` вне `#if` | `PlayerView:34,347` | состояние ориентации → в `PlayerSystemIntegration` (iOS) |
| `UIViewControllerRepresentable`/`AVPlayerViewController` | `LivePlayerView:70–141` | общий `PlayerVideoSurface` |
| `tabBarMinimizeBehavior(.onScrollDown)` | `TabsNavigationView:47` | весь файл под `#if os(iOS)` |
| `switch must be exhaustive` (нет `.tv`) | `SidebarNavigationDetail:21` | файл переписывается (`SidebarDetail`) |

Ожидаемо после этих правок вылезет ещё одна волна ошибок. Часть файлов не дошла до type-check'а. Кандидаты:
`presentationDetents`/`.sheet` в `PosterContextActions` (на Mac доступно), `sensoryFeedback` (доступно с macOS
14), `.refreshable` (доступно). Функциональные дыры, которые компилируются, но не работают на Mac:
- `AuthModel.openActivationURL` ничего не делает;
- `LogExport` не показывает шеринг;
- `PlayerView.onDisappear` не останавливает плеер — позиция не сохранилась бы;
- `BestVideoQualityFinder` берёт первый файл;
- `AppDelegate` пустой, тёмная тема не включена.

---

## 6. План реализации

Каждый шаг — отдельный коммит, который собирается на трёх направлениях и проходит тесты.

**Ворота каждого шага** (всегда с `timeout`, проверять `Executed N>0`, снимать скриншот при падении):
- `timeout 900 xcodebuild build … -destination 'platform=macOS,arch=arm64'`
- `timeout 900 xcodebuild build … -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)'` и iPhone
- `swift test` в каждом пакете (`timeout 600`, нативно на Mac). Это и есть «macOS unit tests»: новая чистая
  логика кладётся в пакеты.
- После шагов, затрагивающих общие экраны: существующий iOS UI-набор (iPad + iPhone) и визуальные
  смоук-тесты.

**Тесты для Mac, которые надо создать (шаг 2):**
- В таргете приложения нет unit-тестов, поэтому чистая Mac-логика живёт в пакетах и тестируется `swift test`:
  - `PlayerKeyMap` и политика автоскрытия → `KinoPubPlayer`;
  - `SessionRegistry<Value>` (база `PlayerSessions`: регистрация, удаление, неизвестный id) → `KinoPubKit`;
  - `DownloadsLocation` → `KinoPubKit`;
  - `SidebarCollapsePolicy` (ширина < 1100 и ручное переключение) → `KinoPubUI`.

  В приложении остаются только тонкие обёртки над ними.
- Новый таргет **`KinoPubMacUITests`** в **отдельной папке** `KinoPubMacUITests/`: `SDKROOT = macosx`, команда
  R5SC799T8X (у iOS UI-тестов сейчас `Z9BGBYPL8S`). Подключать целиком synchronized-группу
  `KinoPubAppleClientUITests` нельзя: она притянет `PhoneLayoutTests` и прочие iOS-only тесты. Общий только
  `KinoPubAppleClientUITests/Support/*.swift`, через membership exception. В `KinoPubUITestCase` строка
  `XCUIDevice.shared.orientation` уходит под `#if os(iOS)`. Отдельная схема `KinoPubMac`, чтобы iOS-прогоны не
  менялись.
- Данные: `DesignFixtures` (запуск с fixture-аргументами, без сети). Скриншоты окна 1440×900 и 1024×700 сверять с
  досками канваса.

| # | Шаг | Готово, когда | Как проверить |
|---|---|---|---|
| 1 | **Mac компилируется.** Настройки проекта (§5: storyboard, 26.0). `PlatformAdapters.swift` в KinoPubUI. Замена 38 ошибок адаптерами. `TabsNavigationView` под `#if os(iOS)`, кейс `.tv` в старом detail. Поведение iOS не меняется. | Mac BUILD SUCCEEDED, приложение запускается со старым сайдбаром. | Сборки на 3 направлениях. Полный iOS UI-набор зелёный. Скриншоты iPad и iPhone совпадают с текущими. |
| 2 | **Тестовая инфраструктура Mac.** Таргет `KinoPubMacUITests`, схема, общий `Support`. Один смоук: запуск → окно → сайдбар есть. Тёмная тема в `AppDelegate`. | Смоук проходит, `Executed 1`. | `xcodebuild test -scheme KinoPubMac -destination 'platform=macOS'`. |
| 3 | **Общий корень окна.** `AppWindowRoot`, `NavigationState` на окно, `.appChrome()`, `.appEnvironment()`. На Mac `horizontalSizeClass = .regular`, `platformChrome`. | iOS как был. На Mac Главная в iPad-раскладке. | iOS UI-набор. Mac-скриншот Главной против доски 1. |
| 4 | **Сайдбар и детали (§1, §8 ★А).** Новые `Sidebar`, `SidebarDetail`, `MacMainWindow`. `.history`, папки, бейдж загрузок, «Аккаунт» (пока без Settings), окно 1440×900 / минимум 960×640, автосворачивание < 1100. | Все разделы открываются, назад работает. | Mac UI: клики по разделам, переход в тайтл и назад. Скриншоты 1440×900 и 1024×700 против досок 1–2. |
| 5 | **Единый канал плеера** (§3.4) **на iOS.** `PlayerPresenter`, `PlayerHost`, общий `onDisappear`. Удалить `playRequest`, Mac-ветки `PlayerLink`/`pushedPlayer`/`divertPlayer`. | iOS-поведение плеера не изменилось. На Mac между шагами 5 и 6 плеер не открывается (презентера ещё нет). Это допустимо: Mac пока не выпускается. | iOS UI-тесты плеера (iPad + iPhone): открыть, закрыть, позиция сохранилась, панель серий. |
| 6 | **Окно плеера MVP на Mac.** `WindowGroup(id:"player", for: UUID.self)`, `PlayerSessions`, `MacPlayerSurface` с `AVPlayerView(.floating)` как временный транспорт, idle-assertion, ⌘W сохраняет позицию, `alwaysOnTop` только для плеера. | Видео играет в отдельном окне, закрытие сохраняет позицию. | Mac UI: открыть с постера → окно существует → ⌘W → метка обновилась. `swift test` KinoPubKit: `SessionRegistry` (регистрация, неизвестный id). |
| 7 | **Свой транспорт и клавиши.** `AVPlayerLayer` + PiP, `MacPlayerControls`, общий `PlayerSettingsMenu`, `PlayerKeyMap` в `KinoPubPlayer`, автоскрытие вместе со светофором и курсором, панель серий 368 pt, AirPlay. | Все клавиши §5 работают. | `swift test` для `PlayerKeyMap`. Mac UI: Space, стрелки, E, ⌘W. Скриншот против доски 7. |
| 8 | **Поиск в тулбаре** (§4) и ⌘F. | Ввод в тулбаре показывает выдачу, Esc возвращает назад. | Mac UI: ⌘F → ввод → есть результаты. Скриншот против доски 4. |
| 9 | **Hover, фокус, листание полок** (§2). `posterHover`, кольцо фокуса, ‹ ›. | Hover показывает ▶. Стрелки двигают фокус. | Mac UI: `hover()` → кнопка ▶ существует. iOS-скриншоты без изменений. |
| 10 | **Обзор: фильтры-поповеры** (§3 ★А) через `adaptivePresentation`. ⌥⌘1…8, ⇧⌘⌫. | Фильтры применяются сразу. | Mac UI + скриншот против доски 3. На iPad фильтры остаются в шитах (iOS UI). |
| 11 | **Общие секции настроек** (вынести из `ProfileView`) → **`MacSettingsView`** с 5 вкладками, «Аккаунт» → Settings, `MainWindowRouter`. | ⌘, открывает настройки. Тумблер в настройках и тумблер в Профиле iPad пишут один ключ. | Mac UI: ⌘, → тумблер → `UserDefaults`. iOS UI: Профиль без визуальных изменений (скриншот). Скриншот против доски 8. |
| 12 | **Меню** (§7). `KinoPubCommands`, `FocusedValues`. | Все пункты есть. Без фокуса на тайтле они disabled. | Mac UI: ⌘1–⌘5, ⌘R, ⌘D на сфокусированном постере. Скриншот меню против доски 9. |
| 13 | **Загрузки на Mac** (§8). `DownloadsLocation`, список 82 pt, «Показать в Finder», двойной клик, ⌘⌫, выбор папки (bookmark), entitlements. | Загрузка доходит до конца и играет офлайн. Смена папки переживает перезапуск. | `swift test` KinoPubKit (`DownloadsLocation`). Ручная проверка загрузки одной серии. iOS-загрузки: существующие тесты KinoPubKit + iOS UI. |
| 14 | **Страница тайтла на Mac** (§9 ★А). Hover и двойной клик по серии, правый клик, шорткаты, без «‹». Хвосты: `openURL` во входе, `LogExport` → `ShareLink`, `BestVideoQualityFinder` на `NSScreen`, keychain `DataProtection`. | Вход и логи работают на Mac. | Mac UI: вход (fixture), страница тайтла. Скриншот против доски 6. Финальный полный прогон iOS. |

Шаги 1–5 обязательны и идут по порядку. Шаги 8–14 почти независимы, их можно переставлять.

---

## 7. Риски и вопросы

**Риски**
- **Вторая волна ошибок компиляции** после шага 1 (§5). Обычно мелочи того же рода. Закладываю их в шаг 1.
- **Keychain на Mac.** Без `kSecUseDataProtectionKeychain` debug-сборки, подписанные заново, могут спрашивать
  доступ к связке или терять токен. С флагом нужна подпись с командой. Она есть (R5SC799T8X), но после
  включения флага существующий токен со старого Mac-билда не найдётся: пользователь войдёт один раз заново.
- **Sandbox и папка загрузок.** `~/Movies/KinoPub` по умолчанию требует entitlement
  `com.apple.security.assets.movies.read-write`. «Изменить…» требует `files.user-selected.read-write`
  (сейчас read-only) и `files.bookmarks.app-scope`. Без них по умолчанию остаётся контейнер приложения.
- **Свой транспорт плеера** — самый большой Mac-only кусок (~600 строк). Шаг 6 даёт рабочий плеер на системных
  контролах раньше, чем шаг 7, так что риск не блокирует остальное.
- **Перенос `NavigationState` в окно** (шаг 3) трогает iOS. Покрыто полным iOS UI-набором. Логика состояния не
  меняется.

**Вопросы пользователю**
1. **Несколько главных окон (⌘N).** Спека их включает, архитектура (`NavigationState` на окно) их держит. Нужны ли
   они в первой версии, или достаточно одного главного окна (`Window`), а ⌘N отложить?
2. **Папка загрузок по умолчанию.** Контейнер приложения (проще, без новых entitlements, но файлы «спрятаны»)
   или `~/Movies/KinoPub`, как в спеке (нужен entitlement Movies)?
3. **Варианты А/Б в спеке** ещё помечены «открыты». План идёт по ★А: фильтры-чипы, отдельные строки «Закладки» и
   «Загрузки», страница тайтла как на iPad, панель серий справа. Подтвердите или назовите, где Б.
