# KinoPub Apple Client: план модернизации и фич (A + B)

Источник: чтение кода от 2026-12-14. Сборку и тесты не запускал, git не трогал.
Пути ниже даны относительно корня репозитория `kinopub-apple-client/`.

---

## 0. TL;DR

1. Архитектура в целом здоровая: логика уже вынесена в пакеты с тестами (Recommendations, UpNextResolver, CatalogFilter, HLS). Устарело немногое, но мешает:
   - (а) ручной `project.pbxproj`: это главная точка конфликтов;
   - (б) пять копий enum маршрутов с равенством по `hashValue`;
   - (в) `PlayerManager` на 930 строк;
   - (г) синглтоны `AppContext.shared`, `RecommendationsStore.shared`, `NetworkMonitor.shared`, к которым код обращается в обход DI;
   - (д) 21 `ObservableObject`.
2. AppDelegate устарел меньше, чем кажется. Из трёх его обязанностей одна мёртвая. Две другие (блокировка ориентации на iPhone и фоновый URLSession) без делегата чисто не делаются. Итог: оставить тонкий `@UIApplicationDelegateAdaptor`, см. §4.
3. Обязательный шаг 0 перед любыми фичами плеера и UI-тестами: DEBUG-режим `-readOnlyAccount`. Плеер сам пишет в аккаунт: `markWatch` каждые 10 с после 60 с, `toggleWatching` в конце. Без этого режима тесты фич 1/6/7/13 портят историю пользователя.
4. В моделях API нет меток интро и титров, и нет ID людей: `cast` и `director` приходят строками через запятую. Фича 1 делается запасным вариантом (+85 с), фича 9 делается через поиск и клиентский фильтр.
5. Порядок такой: инфраструктура (pbxproj → папки, read-only, протоколы сервисов в пакет, единый `AppRoute`), затем параллельные треки фич, затем миграция на `@Observable` и дробление крупных файлов.

---

## 1. Оценка текущей архитектуры

### 1.1 Самые большие и запутанные файлы (wc -l)

| Файл | Строк | Проблема |
|---|---|---|
| `KinoPubAppleClient/Views/Player/PlayerManager.swift` | 930 | Один класс делает всё: AVPlayer, KVO, восстановление, watch marks, next episode, загрузка каталога, память аудио/субтитров, актор `PlaybackAudioSession`. Сюда лягут фичи 1/6/7, поэтому сначала его нужно разделить. |
| `Packages/KinoPubKit/.../DownloadManager.swift` | 573 | Пакетный код с тестами, разделение не срочно. |
| `KinoPubAppleClientUITests/KinoPubAppleClientUITests.swift` | 537 | 12 тестов и хелперы в одном файле. Хелперы надо вынести, прежде чем добавлять тесты. |
| `KinoPubAppleClient/Views/Search/DiscoverShelves.swift` | 507 | В одном файле 6 типов: `ItemsShelfView`, `PosterShelf`, `RecommendationShelf`, `RecommendationsStore` (синглтон, ~210 строк fetch-логики), `RecommendationShelvesView`, `CollectionsShelfView`, `GenresShelfView`. |
| `Packages/KinoPubUI/.../CatalogFilterBar.swift` | 496 | Пакет, не трогать. |
| `KinoPubAppleClient/Views/MediaItem/Subviews/MediaItemDescriptionCard.swift` | 461 | Большой, но цельный. |
| `KinoPubAppleClient/Views/MediaItem/MediaItemModel.swift` | 458 | Загрузка, закладки, watch state, загрузки, сезон: можно разрезать позже. |
| `KinoPubAppleClient/Views/Search/SearchModel.swift` | 417 | Combine-подписки на `$published`. |
| `KinoPubAppleClient/Views/Player/PlayerView.swift` | 383 | В нём же `NativePlayerView` (UIViewControllerRepresentable + Coordinator). |
| `KinoPubAppleClient/Views/Search/SearchView.swift` | 369 | |

### 1.2 Что реально устарело или нарушено

1. **Ручной pbxproj, без `PBXFileSystemSynchronizedRootGroup`.** Каждый новый файл приложения нужно прописывать руками в 4 секциях. Для параллельной работы это гарантированный конфликт. Это главный устаревший элемент.
2. **Маршруты** (`States/Navigation/Routes.swift`, `NavigationLinkProvider.swift`, `NavigationState.swift`):
   - Пять почти одинаковых enum: `MainRoutes`, `SearchRoutes`, `BookmarksRoutes`, `DownloadsRoutes`, `ProfileRoutes`.
   - Четыре одинаковых `*RoutesLinkProvider`.
   - Пять расширений `PlayerRoute`.
   - `==` реализован через `hashValue` (`rhs.hashValue == lhs.hashValue`). Это некорректно: коллизия хэшей превращается в ложное равенство. Плюс `.details(MediaItem)` хэширует весь `MediaItem`.
   - Каждый новый экран (фича 9 «человек», фича 8) потребует правки во всех пяти местах.
3. **AppContext** (`Context/AppContext.swift`):
   - Сам по себе `struct` с протокольными полями нормален.
   - Плохо то, что `static let shared` используется в обход окружения: `AppContextKey.defaultValue = AppContext.shared` (превью и тесты ходят в сеть), дефолтный параметр `PlayerManager.init(... contentService: AppContext.shared.contentService)`, `AppDelegate`.
   - Composition из 10 `*Provider`-протоколов с `{ get set }` — бойлерплейт без пользы: мутировать сервисы никто не должен.
4. **Синглтоны состояния:**
   - `RecommendationsStore.shared` (`DiscoverShelves.swift:135`, используется в `MainView.swift:112`, `SearchView.swift:168`);
   - `NetworkMonitor.shared` (в т. ч. `MainActor.assumeIsolated { NetworkMonitor.shared.isOnline }` внутри `PlayerManager:724`);
   - `.networkRestored` через `NotificationCenter` (11 подписок).
5. **Протоколы сервисов в приложении:** `Services/VideoContent`, `UserActions`, `User`, `Authorization`, `AccessToken`, `KeychainStorage`, `Configuration`. Они зависят только от `KinoPubBackend`, но лежат в app target. Из-за этого никакую fetch-логику (RecommendationsStore, ContinueWatchingModel, будущие NewEpisodes и Tonight) нельзя вынести в пакет и покрыть `swift test`.
6. **ObservableObject повсюду**: 21 класс в app + `Download` в KinoPubKit; `@Observable` нет нигде. Тяжёлые случаи: Combine-`sink` на `$published` (`MediaCatalog.subscribe()`, `SearchModel`, `CollectionsModel`, `BookmarksCatalog`, `DownloadsCatalog`, `MediaItemModel`) и `@StateObject(wrappedValue: autoclosure)` для ленивого создания (`MainView`, `MediaItemView`, `PlayerView`).
7. **Дублирование:**
   - `ContinueWatchingModel.resolve(entry:watch:)` дублирует логику «следующей серии» из `UpNextResolver` и `PlayerManager.chainedEpisodes`;
   - `retry(...)` в `DiscoverShelves.swift:342` и ручной цикл ретраев в `ContinueWatchingModel.load` и `ShelfLoader`.
8. **Логика плеера лежит в KinoPubUI** (`Packages/KinoPubUI/Sources/KinoPubUI/Player/PlayerPreferences.swift`: `ResumePolicy`, `PlayerClosePolicy`, `NextEpisodeCountdown`, `MediaSelectionMemory`, `PlaybackSpeedPreference`). Это не UI; переносить срочно не нужно, но новые политики класть туда не стоит.
9. **macOS-код** (`Views/macOS`, `#if os(macOS)`, `WindowSettings`, macOS-`AppDelegate`) не собирается. Он засоряет файлы, но по условию его не расширяем. Решение: не удалять в этом раунде, кроме пустого macOS-`AppDelegate` (§4). Новый код писать iOS-only, без `#if os(macOS)`-веток.
10. **Пакеты** объявляют `.iOS(.v16)`, `.macOS(.v13)`, swift-tools 5.8/5.9. Приложение собирается с `IPHONEOS_DEPLOYMENT_TARGET = 26.0`, `SWIFT_VERSION = 5.0`. В KinoPubUI уже стоят `@available` вокруг glassEffect: это следствие расхождения.

### 1.3 Что НЕ сломано и трогать не надо

- Слой API (`APIClient`, `Endpoint`, плагины, `LossyDecoding`/`ItemsPage`).
- HLS-загрузки и `LocalHLSServer`.
- Политики плеера и их тесты.
- `Recommendations`/`TasteProfile`.
- `CatalogFilter`.
- Логика `NavigationState.divertPlayer` (полноэкранный плеер на iOS): переносить как есть.

---

## 2. Целевая архитектура

### 2.1 Пакеты и разрешённые зависимости

```
KinoPubLogging            (нет зависимостей)
KinoPubBackend   → Logging          модели, Endpoint'ы, + Services/ (протоколы и Impl сервисов), + Discovery/ (чистая логика фич)
KinoPubKit       → Logging          загрузки, HLS, БД (без изменений)
KinoPubUI        → Backend          компоненты, цвета, общие вьюхи полок/постеров
KinoPubPlayer    → Backend               НОВЫЙ, только Foundation: value-type политики плеера (SleepTimer, IntroSkip, жесты-логика, SeekClamp, SpeedBoostGuard)
App              → все
```

Правила:
- Пакеты не зависят от приложения.
- Backend не импортирует SwiftUI/UIKit.
- Kit не зависит от Backend (как сейчас).
- Player зависит только от Backend.
- Циклов нет.
- **Все пакеты должны собираться и тестироваться на Mac-хосте через `swift test`.** Поэтому KinoPubPlayer не импортирует UIKit/AVKit/AVFoundation и объявляет `.macOS(.v26)`, как остальные. `AVPlayer`, `UIGestureRecognizer`, `PlaybackAudioSession` и сам `PlayerManager` остаются в приложении. Перенос движка плеера в пакет не планируется: это потребовало бы `xcodebuild test` на симуляторе вместо `swift test`.

`KinoPubFeatures` отдельно **не заводить**. Чистая логика фич (рекомендации, новые серии, случайный выбор, парсинг людей) ложится в `KinoPubBackend/Sources/KinoPubBackend/Discovery/` рядом с `Recommendations`. Вьюхи фич остаются в приложении, но только после перехода на синхронизированные папки (шаг I-1), иначе каждая вьюха — правка pbxproj.

Новый пакет `KinoPubPlayer` один раз требует правки pbxproj: `PBXFileReference` (wrapper, как у `CC71E6EC...KinoPubKit`), `XCSwiftPackageProductDependency`, запись в Frameworks build phase и `packageProductDependencies` таргета. Если не хочется трогать pbxproj, есть запасной вариант: добавить таргет `KinoPubPlayer` внутрь пакета KinoPubUI и включить его в существующий продукт `.library(name: "KinoPubUI", targets: ["KinoPubUI", "KinoPubPlayer"])`. Тогда `import KinoPubPlayer` работает без правок проекта. Решение за исполнителем шага I-6. В обоих вариантах таргет остаётся Foundation-only (см. правило про `swift test` выше).

### 2.2 Слои приложения (после рефакторинга)

```
KinoPubAppleClient/
  App/            KinoPubAppleClientApp.swift, AppDelegate.swift (тонкий), AppDependencies.swift (бывш. AppContext)
  Navigation/     AppRoute.swift, NavigationState.swift, AppRouteDestinations.swift
  Shared/         NetworkMonitor, ErrorHandler, AuthState, BestVideoQualityFinder, ...
  Features/
    Main/  Search/  Bookmarks/  Downloads/  Profile/  MediaItem/  Player/  Person/ (новое)  Tonight/ (новое)
  Debug/          ReadOnlyUserActionsService, OfflineURLSession, (UI-test фикстуры)
```

Переименование папок делается только после перехода на синхронизированные папки и отдельным коммитом без изменений кода (раздел 3, R-6). Это не обязательно, и при нехватке времени шаг можно пропустить.

---

## 3. План миграции: шаги, порядок, риск

Каждый шаг — отдельный коммит, после которого:
- все 4 пакета проходят `swift test` (сейчас 75/69/35/1);
- приложение собирается;
- 12 UI-тестов не хуже прежнего (часть из них skip при 502, это норма).

### Фаза I. Инфраструктура (до фич, строго последовательно, один исполнитель)

| Шаг | Что | Файлы | Риск |
|---|---|---|---|
| **I-1** | Перевести группы `KinoPubAppleClient` и `KinoPubAppleClientUITests` на синхронизированные папки. В Xcode: группа → «Convert to Folder»; Xcode 16+ создаёт `PBXFileSystemSynchronizedRootGroup`. После этого новые файлы попадают в проект без правок pbxproj. Проверить, что `Info.plist`, entitlements и `Localizable.xcstrings` не дублируются в Copy Resources (добавить membership exceptions, если Xcode предложит). macOS-файлы (`SidebarView.swift`, `Sidebar.swift`, `SettingsView.swift`, `WindowSettings.swift`) уже входят в Sources-фазу iOS-таргета (pbxproj: строки 790/821/845/847) и компилируются пустыми за `#if os(macOS)`, так что конверсия их не «втянет». Но если в папке лежат файлы, которых сейчас нет в Sources (сверить `find KinoPubAppleClient -name '*.swift'` со списком `in Sources` в pbxproj), их надо добавить в membership exceptions. | `project.pbxproj` | Средний: одноразовая хирургия. Лучше делает сам пользователь в Xcode GUI, а не руками. Проверка: чистая сборка + UI-тесты. Если делать нельзя, все новые файлы приложения из плана регистрирует **один** исполнитель одним коммитом заранее (пустые заглушки), и треки фич pbxproj не трогают. |
| **I-2** | **Read-only режим для тестов.** DEBUG-аргумент `-readOnlyAccount YES`. Новый `KinoPubAppleClient/Debug/ReadOnlyGuards.swift`: `struct ReadOnlyUserActionsService: UserActionsService` оборачивает настоящий; `fetchWatchMark` проксирует, `markWatch`/`toggleWatching` — no-op + `Logger.app.info`. Для `VideoContentService` нужен декоратор, который no-op'ит `toggleBookmark` (возвращает `nil`, UI откатит состояние). Подключение в `AppContext.shared` по образцу `NetworkMonitor.isOfflineSimulated` (флаг `static var isReadOnlyAccount` из `UserDefaults`/`ProcessInfo`). Плюс аргумент `-sleepTimerSecondsPerMinute N` для теста таймера сна (только DEBUG). | `Context/AppContext.swift`, новый `Debug/ReadOnlyGuards.swift` | Низкий. В Release код не компилируется (`#if DEBUG`). |
| **I-3** | **UI-тесты: базовый класс.** Вынести хелперы (`launchApp`, `openTab`, `element`, `waitUntil`, `firstCatalogPoster`, player helpers) в `KinoPubAppleClientUITests/Support/KinoPubUITestCase.swift`; `launchApp` всегда добавляет `-readOnlyAccount YES`. Существующие 12 тестов только наследуются, логика не меняется. | `KinoPubAppleClientUITests/*` | Низкий. |
| **I-4** | **Протоколы и реализации сервисов → KinoPubBackend/Services/**: `VideoContentService(+Impl, +Mock)`, `UserActionsService(+Impl)`, `UserService`, `AuthorizationService`, `AccessTokenService(+Plugin)`, `Configuration`. Сделать `public`. `KeychainStorageImpl` можно тоже (он на Security.framework, без UIKit). `BundleConfiguration` оставить в app (читает Info.plist приложения). `*Provider`-протоколы удалить, `AppContextProtocol` заменить на `struct AppDependencies` с `let`-полями (имя `AppContext` можно сохранить, чтобы уменьшить дифф). | `Services/**` → `Packages/KinoPubBackend/Sources/KinoPubBackend/Services/**`; правки импорта по всему app | Средний: механический, много файлов. Компилятор ловит всё. Unit-тест `VideoContentServiceImpl` с `URLSessionMock` (уже есть в Backend/Tests/Mocks). |
| **I-5** | **Единый `AppRoute`**: `KinoPubAppleClient/States/Navigation/AppRoute.swift`. Подробности ниже. | `Routes.swift`, `NavigationLinkProvider.swift`, `NavigationState.swift`, `RouteDestinations.swift`, `MainView`, `SearchView`, `BookmarksView`, `ProfileView`/`HistoryView`, `DownloadsView`, `MediaItemModel` (поле `linkProvider`), `PosterContextMenu` (если принимает route) | Средний. Сценарии push-навигации покрыты `testSearchTypingOpensTitlePage`, `testGenreChipFiltersCatalog`, `testTitlePageBookmarkMenuListsFolders`, `testServerFiltersFromLaunchArguments`. |
| **I-6** | **Пакет `KinoPubPlayer`** (iOS 26 + macOS 26, только Foundation + KinoPubBackend). Пустой каркас + `Package.swift`, тест-таргет. Регистрация в pbxproj (или запасной вариант из §2.1). Новые политики плеера (фичи 1/6/7) кладутся сюда. Существующие политики из `KinoPubUI/Player/PlayerPreferences.swift` переносить не обязательно; если переносить, то отдельным коммитом вместе с `PlayerPreferencesTests`. | новый `Packages/KinoPubPlayer/` | Низкий–средний (pbxproj). |
| **I-7** | **Разделить `PlayerManager` без изменения поведения**, только перенос кода. Подробности ниже. | `Views/Player/*` | Средний: самый рискованный файл. Проверять UI-тестами `testDownloadedEpisodePlaysAndScrubs` и `testEndOfPlaybackShowsEndCard` (под read-only) и ручным прогоном PiP/AirPlay/смены серии. |
| **I-8** | **MainView header**: вынести содержимое `header:` из `MainView.catalogView` в `KinoPubAppleClient/Views/Main/MainShelvesHeader.swift`. Сейчас там `ContinueWatchingView` + `RecommendationShelvesView`; дальше добавятся полки фич 2/8/10. Каждая полка — отдельная вьюха в своём файле, `MainShelvesHeader` только перечисляет их. Это снимает конфликт трёх фич по `MainView.swift`. | `Views/Main/MainView.swift`, новый файл | Низкий. |
| **I-9** | **Платформы пакетов → iOS 26**, подробности в §5.1. | 4× `Package.swift` | Низкий–средний. |

Подробности к I-5:
```swift
enum AppRoute: Hashable {
  case title(id: Int, preview: MediaItem?)   // заменяет .details(MediaItem) и .detailsById(Int)
  case player(PlayerPresentationRoute)       // обёртка с id + any PlayableItem, == по id/metadata
  case trailer(PlayerPresentationRoute)
  case bookmarkFolder(Bookmark)
  case collections, collection(MediaCollection), genre(title: String, ids: [Int])
  case history
  case person(PersonQuery)                   // фича 9
}
```
- `==`/`hash` — честные: по `id`, а не по `hashValue`.
- В `NavigationState` пять массивов становятся `[AppRoute]` (свойства с теми же именами, чтобы минимизировать дифф): `mainRoutes: [AppRoute]` и т. д. `divertPlayer` упрощается до одной реализации.
- Один `ViewModifier` `.appRouteDestinations(appContext:errorHandler:)` в `RouteDestinations.swift` заменяет 4 копии `switch` в `navigationDestination(for:)`.
- `NavigationLinkProvider` и все `*RoutesLinkProvider` удаляются; где нужен «линк», используется `AppRoute.title(id:preview:)`.

Подробности к I-7, раскладка по файлам `Views/Player/`:
- `PlaybackAudioSession.swift` (актор, как есть);
- `PlayerManager.swift` — ядро: AVPlayer, KVO, recovery, quality, start/stop/pause;
- `PlayerManager+WatchMarks.swift` — `saveWatchMark`, `markFinished`, `entry(in:for:)`, `watchMetadata`;
- `PlayerManager+UpNext.swift` — `UpNext`, `resolveUpNext`, `loadCatalogIfNeeded`, `chainedEpisodes`, next-episode-offer;
- `PlayerManager+MediaSelection.swift`;
- `NativePlayerView.swift` (из `PlayerView.swift`).

Свойства, нужные расширениям, становятся `fileprivate` → `internal`. Дефолт `contentService: VideoContentService = AppContext.shared.contentService` убрать: передавать явно из `RouteDestinations.player` и `MediaItemView` (`.navigationDestination(item: $playRequest)`, это macOS-путь, можно оставить как есть). `NetworkMonitor.shared.isOnline` заменить на замыкание `isOnline: () -> Bool`, передаваемое в init.

Каждый шаг, кроме I-1, компилируется сам по себе. Порядок важен: I-2 и I-3 нужны до любых тестов фич, I-4 — до фич 8/10 (логика в пакете), I-5 — до фичи 9, I-7 — до фич 1/6/7, I-8 — до фич 2/8/10.

### Фаза F. Фичи (параллельно, см. §6)

### Фаза R. Модернизация после фич (последовательно, низкий приоритет)

| Шаг | Что | Риск |
|---|---|---|
| R-1 | `@Observable` для простых моделей (§5.2, волна 1). | Низкий |
| R-2 | `@Observable` для моделей с Combine-`sink` (§5.2, волна 2). | Средний |
| R-3 | `RecommendationsStore` вынести из `DiscoverShelves.swift` в `Views/Search/RecommendationsStore.swift`. Синглтон заменить на экземпляр в `AppContext`/environment (`.environment(recommendationsStore)`). `DiscoverShelves.swift` разрезать на `PosterShelf.swift`, `RecommendationShelvesView.swift`, `CollectionsShelfView.swift`, `GenresShelfView.swift`. | Низкий |
| R-4 | `NetworkMonitor` → `@Observable`, инстанс в окружении. `.networkRestored`-нотификации оставить (их 11, это рабочий механизм) или заменить на `onChange(of: network.isOnline)`, но не в одном коммите с R-1. | Низкий |
| R-5 | `MediaItemModel` разрезать: `MediaItemWatchState` (watch marks) и `MediaItemDownloads` (загрузки) как вложенные объекты. | Средний |
| R-6 | Переименовать папки в `Features/*` (только перемещения, коммит без правок кода). | Низкий, если I-1 сделан |
| R-7 | Swift 6 language mode в приложении: **не в этом раунде** (см. «не делать»). | — |

---

## 4. AppDelegate: что делает и точная замена

Сейчас `KinoPubAppleClient/App/AppDelegate.swift` делает три вещи:

1. `didFinishLaunching` → `UIDevice.current.beginGeneratingDeviceOrientationNotifications()`. Никто не читает `UIDevice.orientation` и не подписан на `orientationDidChangeNotification` (grep пуст). **Удалить.**
2. `handleEventsForBackgroundURLSession` → `AppContext.shared.downloadManager.backgroundCompletionHandler = completionHandler`. Обращение к `AppContext.shared` пересоздаёт фоновую сессию `com.kinopub.backgroundDownloadSession` (`DownloadManager.sessionIdentifier`, `DownloadManager.swift:34/113`), а `urlSessionDidFinishEvents` (`:567`) вызывает handler. **Нужен делегат.** SwiftUI-альтернатива `.backgroundTask(.urlSession(DownloadManager.sessionIdentifier)) { await ... }` на `WindowGroup` существует. Но её closure должен дождаться `urlSessionDidFinishEvents`: нужен `func backgroundEventsFinished() async` (continuation) в `DownloadManager`. Механизм менее обкатан для случая «система подняла приложение без UI», а выгоды почти нет. **Не менять.**
3. `supportedInterfaceOrientationsFor` → `AppDelegate.orientationLock`: `PlayerView` ставит `.landscape` на iPhone и возвращает `.all`. `requestGeometryUpdate` только поворачивает, а запретить обратный поворот без этого метода (или без своего UIHostingController-подкласса) в SwiftUI нельзя. **Нужен делегат.**

Замена (шаг I-7 или отдельный маленький коммит, риск низкий):
```swift
// App/AppDelegate.swift  (iOS only, macOS-класс удалить)
final class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
    OrientationLock.mask
  }
  func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                   completionHandler: @escaping () -> Void) {
    guard identifier == DownloadManager<DownloadMeta>.sessionIdentifier else { completionHandler(); return }
    AppContext.shared.downloadManager.backgroundCompletionHandler = completionHandler
  }
}
// Views/Player/OrientationLock.swift
@MainActor enum OrientationLock {
  static var mask: UIInterfaceOrientationMask = .all
  static func set(_ mask: UIInterfaceOrientationMask)   // меняет mask + requestGeometryUpdate + setNeedsUpdateOfSupportedInterfaceOrientations
}
```
- `PlayerView.requestOrientation(_:)` целиком переезжает в `OrientationLock.set`.
- В `KinoPubAppleClientApp` остаётся `@UIApplicationDelegateAdaptor(AppDelegate.self)`; `@NSApplicationDelegateAdaptor` и macOS-`AppDelegate` удалить.
- `AppContext.shared` в делегате допустим: это единственная точка, где система будит приложение без сцены.

Что ещё можно перенести на SwiftUI в `KinoPubAppleClientApp`:
- `@Environment(\.scenePhase)` + `.onChange(of: scenePhase)`: при `.active` после фона вызывать `RecommendationsStore.retryIfFailed`. Это необязательно, поведение сейчас и так корректно.
- `@StateObject`-ы App-уровня → `@State` + `.environment(...)` после R-1/R-4.

---

## 5. @Observable и платформы пакетов

### 5.1 Поднимать ли пакеты до iOS 26: да, шаг I-9

Почему:
- Приложение и так iOS 26-only.
- `@Observable` требует iOS 17. Без подъёма `Download` (KinoPubKit) и любые будущие модели в пакетах остаются на `ObservableObject`.
- Уйдут `@available`-обёртки вокруг glassEffect в KinoPubUI (`ToastContentView`, `CatalogFilterBar`).

Как:
- `// swift-tools-version: 6.2`. `.v26` есть только с 6.2, а `.v17` нужен минимум 5.9.
- `platforms: [.iOS(.v26), .macOS(.v26)]`. macOS всё равно не собирается; поднимаем, чтобы `swift test` на Mac шёл с тем же API.
- **Обязательно в том же коммите** `swiftLanguageModes: [.v5]` в каждом `Package`. Tools 6.x по умолчанию включают Swift 6 mode, а это лавина ошибок strict concurrency (`Download`, `DownloadManager`, `APIClient`).
- Все 4 пакета поднимаются одним коммитом: у них общие зависимости.

`swift test` на хосте macOS: при `.macOS(.v26)` хост должен быть macOS 26+ (Darwin 27 у пользователя подходит). Риск: если какой-то тест использует API, помеченные недоступными на macOS, это всплывёт сразу. Откат простой.

### 5.2 Что переводить и в каком порядке

Общие правила перевода:
- `ObservableObject` → `@Observable`, `@Published` убрать.
- `@StateObject` → `@State`, `@ObservedObject` → обычный `let`/`@Bindable` (если нужен `$binding`).
- `@EnvironmentObject` → `@Environment(Type.self)`, `.environmentObject` → `.environment`.
- `@MainActor` на классе сохранить.

**Ловушка №1: ленивое создание.** `@StateObject(wrappedValue: autoclosure)` создаёт объект один раз. `@State(initialValue: Model(...))` в `init` вычисляет выражение при каждом пересоздании родителя (лишний экземпляр отбрасывается, но его `init` выполняется). Поэтому:
- модели с побочными эффектами в `init` (сеть, AVPlayer, аудиосессия, подписки) **не переводить**, пока создание не перенесено в `.task`/`onAppear` владельца, или делать опциональный `@State var model: M?`, создаваемый в `.task`;
- `MediaCatalog`, `BookmarksCatalog`, `DownloadsCatalog`, `ProfileModel`, `SearchModel` создаются в `TabsNavigationView` в body через autoclosure. Их `init` надо проверить на побочные эффекты (Combine-`subscribe()` в `MediaCatalog.init`?). Если они есть, создавать в `.task`.

**Ловушка №2: Combine.** `$property.sink` у `@Observable` нет. Подписки переписываются на `didSet` или `withObservationTracking`. `MediaCatalog.subscribe()` содержит комментарий про «`@Published` эмитит до записи значения»: логика тайминга изменится, это не механическая замена.

**Ловушка №3: `lazy var player`** в `PlayerManager`: макрос `@Observable` не поддерживает `lazy`, нужен `@ObservationIgnored`. KVO-колбэки пишут свойства через `DispatchQueue.main.async`, это совместимо.

Волны:

| Волна | Классы | Риск |
|---|---|---|
| 0 (не переводить в этом раунде) | `PlayerManager` (побочные эффекты в init, критичен), `WindowSettings` (macOS), `Download<Meta>` в KinoPubKit (генерик, наблюдается из `DownloadProgressRow` через `@ObservedObject`; переводить после I-9 отдельным шагом, если будет нужно) | — |
| 1 (R-1) | `ErrorHandler`, `AuthState`, `NavigationState`, `NetworkMonitor` (R-4), `ContinueWatchingModel`, `ShelfLoader<Value>`, `BookmarkModel`, `ProfileModel`, `HistoryView`-модель, `CollectionDetailView`-модель, `AuthModel`, `RecommendationsStore` (вместе с R-3) | Низкий: нет Combine, создание без побочных эффектов (проверить `init`). Коммит на 1–3 класса. |
| 2 (R-2) | `MediaCatalog`, `SearchModel`, `CollectionsModel`, `BookmarksCatalog`, `DownloadsCatalog`, `MediaItemModel`, `PagedItemsGridView`-модель | Средний: переписать Combine, проверить ленивое создание. По одному классу на коммит, после каждого — UI-тесты 1/2/3/10. |

`NavigationState` на `@Observable`: `didSet { divertPlayer(...) }` работает и с макросом (didSet на stored properties поддерживается). Биндинги `$navigationState.mainRoutes` превращаются в `@Bindable var navigationState`.

Новые классы в фичах (B) писать **сразу** на `@Observable`, если они живут только в новых вьюхах. Исключение — то, что встраивается в `PlayerManager`: там используются чистые value-типы из пакета, а наблюдаемость даёт `@Published` у `PlayerManager`.

---

## 6. Пакеты задач для параллельной работы

Предпосылка: Фаза I выполнена (минимум I-1…I-5, I-7, I-8). Владение файлами:

| Трек | Исполнитель владеет | Фичи |
|---|---|---|
| **T-Player** | `Views/Player/**`, `Packages/KinoPubPlayer/**`, строки плеера в `Localizable.xcstrings`* | 1, 6, 7 (последовательно внутри трека: 7 → 1 → 6, все правят `PlayerManager` и `PlayerView`) |
| **T-Main** | `Views/Main/MainShelvesHeader.swift`, новые `Views/Main/Shelves/*`, `Packages/KinoPubBackend/.../Discovery/{MainShelfFilter,NewEpisodes,TonightPicker}.swift`, `Views/Search/DiscoverShelves.swift` (только `RecommendationsStore`/`RecommendationShelvesView`) | 2, 10, 8 |
| **T-People** | `Views/MediaItem/Subviews/MediaItemFieldsCard.swift`, новые `Views/Person/*`, `Discovery/PeopleQuery.swift`, `+ case person` в `AppRoute` (одна строка + destination) | 9 |
| **T-QA** | `KinoPubAppleClientUITests/**`; `accessibilityIdentifier` только в файлах, которыми не владеет активный трек | 13 |

\* `Localizable.xcstrings` — один JSON-файл, у всех треков конфликт по нему. Правило: каждый трек добавляет ключи со своим префиксом (`Player_Sleep_*`, `Main_Reco_*`, `Person_*`, `Tonight_*`), а мёрж делается ребейзом с ручным разрешением. Конфликты в xcstrings тривиальны: разные ключи в одном объекте.

Пересечения и как их избежать:
- `MainView.swift`: после I-8 никто, кроме T-Main, его не трогает.
- `AppRoute.swift`: T-People добавляет `case person`, T-Main (фича 8) добавлять маршрут не обязан (лист/sheet). Если всё же нужен маршрут, `.title(id:)` уже есть.
- `MediaItemView.swift`: T-People правит только `MediaItemFieldsCard` (передача колбэка на тап по человеку через `AppRoute`, без правок `MediaItemView`).
- `AppContext.swift`: после I-2/I-4 фичам он не нужен. Новые сервисные методы добавляются в `VideoContentService` (Backend): T-Main добавляет `fetchWatchingSerials` (опционально), T-People — `searchPeople`. Конфликт в одном протоколе решается ребейзом по разным строкам.
- Accessibility id из списков §7 добавляет сам трек фичи в своих файлах, чтобы не было параллельных правок `PlayerView`/`MainView`.
- T-QA пишет тесты новых фич после их мёржа или параллельно, опираясь на заранее согласованные accessibility id (список в §7 у каждой фичи).

---

## 7. Дизайн фич

Общее правило тестирования: все UI-тесты запускаются с `-readOnlyAccount YES` (I-2). Тесты плеера используют уже скачанную серию «Парки и зоны отдыха» (как `testDownloadedEpisodePlaysAndScrubs`) и **никогда не доводят её до конца**. Исключение — существующий `testEndOfPlaybackShowsEndCard`, который теперь безопасен благодаря read-only. Закладки и папки только читаются; выход из аккаунта не трогать.

### Фича 1. Пропуск заставки и титров

**Что знает API.**
- В моделях `Episode`, `Video`, `FileInfo`, `MediaItem`, `WatchData` нет полей интро или титров. Grep `intro|credits|skip` по `KinoPubBackend/Sources` пуст.
- Отдаёт ли их «сырой» JSON `/v1/items/{id}`: **не знаю**. Декодер их просто не объявляет.
- Разведка, только чтение: в DEBUG логировать неизвестные ключи `videos[]`/`episodes[]` из `ItemDetailsRequest` (ResponseLoggingPlugin уже пишет ответ, достаточно поискать в логе). Дополнительно проверить HLS-главы: `try await item.asset.load(.availableChapterLocales)` / `loadChapterMetadataGroups`. Скорее всего, глав нет.
- Если поля найдутся, это опциональные `introStart/introEnd/creditsStart` в модели, и `IntroSkipPolicy` использует их вместо эвристики.

**Решение без меток** (`Packages/KinoPubPlayer/Sources/KinoPubPlayer/IntroSkip.swift`):
```swift
public struct IntroSkipPolicy: Equatable, Sendable {
  public var window: ClosedRange<TimeInterval> = 5...180   // когда показывать кнопку
  public var jump: TimeInterval = 85
  public func isOffered(position: TimeInterval, duration: TimeInterval?, isEpisode: Bool,
                        alreadySkipped: Bool, resumedFrom: TimeInterval?) -> Bool
  public func target(from position: TimeInterval, duration: TimeInterval?, remembered: TimeInterval?) -> TimeInterval
}
public struct IntroSkipMemory {   // UserDefaults, ключ по showId
  public func rememberedTarget(forShow id: Int) -> TimeInterval?
  public func remember(target: TimeInterval, forShow id: Int)
}
```
Правила:
- Кнопка показывается только для серий (`isPlayingEpisode`), только в окне 5–180 с.
- Не показывается, если воспроизведение возобновлено с позиции дальше окна или кнопка уже нажата в этой серии.
- Цель перемотки — `max(position + 85, remembered)`, если `remembered` из окна. Так при втором эпизоде шоу кнопка ведёт ровно туда же, куда пользователь перематывал раньше. Цель зажата до `duration - 30`.
- Фильмы: кнопку не показывать: заставок у фильмов почти нет, а +85 с для фильма вредно.
- «Пропустить титры» не делать отдельной кнопкой. Это существующая карточка «Следующая серия» (`NextEpisodeCountdown` + `PlayerNextEpisodeCard`). Можно только переименовать её кнопку в «Пропустить титры», пока до конца больше X секунд. Решение за T-Player, не обязательно.

**Приложение:**
- `PlayerManager`: `@Published var introSkipOffered: Bool`, вычисляется в `tick`.
- `func skipIntro()` → `performSeek(to:)`. Он уже ставит `ignoreJumpsUntil`, поэтому капсула «Сначала» не сбрасывается как от скраба; капсулу нужно скрыть явно.
- `PlayerView.bottomOverlays`: новая капсула `PlayerSkipIntroButton` (glass capsule, «Пропустить заставку», `forward.fill`), `accessibilityIdentifier("player.skipIntro")`. Приоритет: endCard > nextEpisode > skipIntro > startOver.
- Видимость не зависит от `hidesControls`: кнопка видна всё время окна, как в Netflix.

**Тесты:**
- Unit (`KinoPubPlayerTests/IntroSkipTests`): окно, фильм/серия, зажим к концу, `remembered`, `resumedFrom`.
- UI: открыть скачанную серию → кнопка `player.skipIntro` существует и hittable в первые секунды → тап → время по слайдеру выросло на ≥80 с → кнопка исчезла. Позиция при закрытии не сохраняется благодаря read-only.

### Фича 2. «Вам может понравиться» с переключателем Все / Фильмы / Сериалы

**Сейчас.** `RecommendationsStore` считает до трёх полок, а Main показывает одну `mainShelf` (`DiscoverShelves.swift:161`). Тип каталога Main (`MediaCatalog.contentType`) к рекомендациям не применяется, и так и должно остаться: пользователь отклонил принудительную фильтрацию.

**Пакет** (`Packages/KinoPubBackend/Sources/KinoPubBackend/Discovery/MainShelfFilter.swift`):
```swift
public enum ContentKind: String, CaseIterable, Sendable { case all, movies, series }
public extension MediaType { var kind: ContentKind }   // movie, documovie, 3D, concert → .movies; serial, docuserial, tvshow → .series
public enum MainShelfFilter {
  /// Пул всех полок без дублей в порядке полок, отфильтрованный по kind; type-строка MediaItem → MediaType(rawValue:).
  public static func items(from shelves: [[MediaItem]], kind: ContentKind, limit: Int = 20) -> [MediaItem]
  /// Недостаточно для полки (< Recommendations.minShelfCount): нужен догрузочный запрос по типу.
  public static func needsTopUp(_ items: [MediaItem], kind: ContentKind) -> Bool
}
```
Неизвестный `type` попадает только в `.all`.

**Догрузка.** Профиль вкуса берёт `dominantType` (`TasteQuery.type`), поэтому у «киномана» сегмент «Сериалы» может оказаться пустым. Тогда `RecommendationsStore.topUp(kind:)` выполняет одну taste-цепочку с принудительным типом:
- `profile.queries(...)`, где `type` заменён на `.serial` или `.movie`;
- `Recommendations.rankByTaste`, исключая просмотренное;
- результат кешируется на сессию в `[ContentKind: [MediaItem]]`.

Для этого `TasteProfile.queries(currentYear:forcing type: MediaType?)` получает новый параметр (с тестом).

**Приложение:**
- `Views/Main/Shelves/RecommendedForYouShelf.swift`: заголовок «Вам может понравиться» + `Picker(.segmented)` (Все/Фильмы/Сериалы) в хедере полки.
- `@AppStorage("mainRecoKind") var kind: ContentKind = .all`.
- Отображение через `PosterShelf`. Если после догрузки пусто: строка «Пока нечего предложить» (полку не прятать, иначе переключатель исчезает из-под пальца).
- `RecommendationShelvesView(placement: .main)` в `MainShelvesHeader` заменяется на новую вьюху. На вкладке «Поиск» всё остаётся как было.
- Accessibility id: `main.reco.shelf`, `main.reco.kind`.

**Тесты:**
- Unit: маппинг `MediaType.kind`, дедупликация, фильтр, `needsTopUp`, `queries(forcing:)`.
- UI (живой бэкенд, только чтение): на Главной есть `main.reco.kind`, переключение на «Сериалы» не оставляет полку без постеров и без строки «пусто» (визуальная проверка из фичи 13). При пустой истории допускается `XCTSkip`.

### Фича 6. Таймер сна

**Пакет** (`KinoPubPlayer/SleepTimer.swift`), чистое состояние без таймеров:
```swift
public enum SleepTimerOption: Hashable, Sendable { case minutes(Int), endOfItem }   // 15/30/60
public struct SleepTimerState: Equatable, Sendable {
  public private(set) var option: SleepTimerOption?
  public private(set) var deadline: Date?
  public mutating func set(_ option: SleepTimerOption?, now: Date)
  public func remaining(now: Date) -> TimeInterval?
  public func shouldFire(now: Date) -> Bool               // для .minutes
  public var blocksAutoplay: Bool                          // true для .endOfItem
  public func fadeVolume(now: Date) -> Float               // 1 → 0 за последние 10 с
}
```

**Приложение (`PlayerManager`):**
- `@Published var sleepTimer = SleepTimerState()`; `func setSleepTimer(_:)`.
- Проверка в `tick` (идёт каждые 0,5 с, пока играет, в фоне и в PiP тоже: аудио-режим держит процесс). Если таймер должен сработать: `player.pause()`, `saveCurrentPosition()`, `player.volume = 1`, сброс таймера.
- Пока видео на паузе, «время» таймера продолжает идти (дедлайн по `Date`), но гасить нечего. Это ожидаемое поведение.
- `.endOfItem`: в `handlePlaybackEnded` при `blocksAutoplay` не вызывать `advance(to:)`, а показать end card и сбросить таймер. Также `updateNextEpisodeOffer` показывает карточку без автостарта (`autoplay: false`).
- Серия при этом **отметится просмотренной** (`markFinished`), это штатное поведение. Задокументировать в коде.
- DEBUG: `-sleepTimerSecondsPerMinute N` масштабирует минуты для UI-теста.

**UI:**
- `PlayerView.topTrailingControls`: `Menu` с иконкой `moon.zzz` (`moon.zzz.fill`, когда активен) и пунктами 15/30/60 мин, «До конца серии» (только при `isPlayingEpisode`; для фильма «До конца фильма»), «Выключить».
- На кнопке остаток `mm:ss` через `TimelineView(.periodic(by: 1))`.
- Accessibility id: `player.sleepTimer`; VoiceOver label с остатком.

**Тесты:**
- Unit: дедлайн, remaining, shouldFire, fade, endOfItem блокирует автоплей.
- UI (скачанная серия, `-sleepTimerSecondsPerMinute 1`, read-only): выбрать 15 мин → через ~16 с плеер на паузе (кнопка play/pause в состоянии «Play» или время по слайдеру не растёт).

### Фича 7. Жесты: двойной тап ±10 с, долгое нажатие = ×2

**Пакет** (`KinoPubPlayer/PlayerGestures.swift`):
```swift
public enum SeekZone: Sendable { case back, center, forward }
public enum PlayerGestureLayout { public static func zone(x: Double, width: Double) -> SeekZone }  // трети ширины
public struct SeekAccumulator: Sendable {   // серия двойных тапов: 10, 20, 30… сбрасывается через 0,8 с
  public mutating func register(_ zone: SeekZone, now: Date) -> TimeInterval   // накопленный сдвиг для HUD
}
public enum SeekClamp { public static func target(_ position: TimeInterval, delta: TimeInterval, duration: TimeInterval?) -> TimeInterval }
```

**Приложение** (`NativePlayerView.Coordinator` после I-7, файл `Views/Player/NativePlayerView.swift`):
- `UITapGestureRecognizer(numberOfTapsRequired: 2)` на `controller.view`. `gestureRecognizerShouldBegin`: только зоны `.back`/`.forward`; центр остаётся AVKit (play/pause, двойной тап = zoom).
- Делегатный метод `gestureRecognizer(_:shouldBeRequiredToFailBy:)` возвращает `true` для чужих двойных тапов (чтобы AVKit не масштабировал при боковом двойном тапе). В `shouldRecognizeSimultaneouslyWith` для пары «наш двойной ↔ чужой двойной» вернуть `false`, остальное как сейчас (`true`). Это публичное API делегата, без обхода приватной иерархии.
- Существующий одиночный tap-наблюдатель остаётся как есть (показывает наши контролы). Двойной тап он увидит дважды, и это безвредно.
- `UILongPressGestureRecognizer(minimumPressDuration: 0.4)`:
  - `.began`: `manager.beginSpeedBoost()`;
  - `.ended/.cancelled/.failed`: `manager.endSpeedBoost()`.
- `PlayerManager`:
  - `seek(by:)` использует `SeekClamp` + `performSeek`.
  - `beginSpeedBoost()` запоминает `player.rate`/`defaultRate`, ставит флаг `isSpeedBoosting = true`, затем `player.rate = 2`.
  - **Важно:** `rateObservation` и `defaultRateObservation` сейчас пишут любой rate в `PlaybackSpeedPreference.save`. При `isSpeedBoosting` сохранение и `defaultRate = rate` пропускать, иначе ×2 запомнится как скорость пользователя.
  - `endSpeedBoost()` восстанавливает исходный rate (если плеер был на паузе, то паузу).
  - `@Published var gestureHUD: GestureHUD?` (`.seek(±N)` / `.speed2x`).
- `PlayerView`: HUD-капсула по центру соответствующей трети («‹‹ 10 с» / «10 с ››» / «2× ››»), автоисчезает через 0,6 с; `allowsHitTesting(false)`.
- Доступность: жесты VoiceOver недоступны, поэтому добавить `accessibilityCustomActions` на `player.container`: «Назад 10 с», «Вперёд 10 с».

**Тесты:**
- Unit: зоны, накопление, зажим, «boost не сохраняет скорость»: логика флага вынесена в value-тип `SpeedBoostGuard` в KinoPubPlayer (`shouldPersist(rate:) -> Bool`, `restoreRate`), тест без `UserDefaults`.
- UI (скачанная серия): прочитать время → `doubleTap()` по координате (0.85, 0.5) → время выросло на 8–15 с; (0.15, 0.5) → уменьшилось. Long press: `press(forDuration: 2)` → HUD `player.hud` с «2×» существует во время нажатия (проверка через `waitForExistence` параллельно невозможна, поэтому проверить, что после отпускания скорость в меню AVKit осталась прежней). Перезапуск приложения → `PlaybackSpeedPreference` не 2.

### Фича 8. «Что посмотреть сегодня»

**API, только чтение:** `GET /v1/bookmarks` (`fetchBookmarks`) и `GET /v1/bookmarks/{id}` (`fetchBookmarkItems`). `BookmarkItemsRequest` не передаёт `page`; есть ли пагинация в ответе, **не проверено**. Если папка большая, первая страница всё равно годится для случайного выбора. Поле `MediaItem.inWatchlist` декодируется, но нигде не используется, и эндпоинта «watchlist» в коде нет, поэтому опираемся на папки.

**Пакет** (`KinoPubBackend/Discovery/TonightPicker.swift`):
```swift
public struct TonightPicker {
  public init(items: [MediaItem], excluding watchedIds: Set<Int> = [])
  /// «Мешок» без повторов: каждый тайтл выпадает один раз, пока не кончатся все, потом мешок перемешивается заново.
  public mutating func next<G: RandomNumberGenerator>(using rng: inout G) -> MediaItem?
}
public enum WatchLaterFolder {
  /// Папка по умолчанию: заголовок совпадает (без регистра) с «Буду смотреть» / «Смотреть позже» / «Watch later», иначе первая.
  public static func defaultFolder(in folders: [Bookmark]) -> Bookmark?
}
```

**Приложение:**
- `Views/Main/Shelves/TonightCard.swift`: компактная карточка в `MainShelvesHeader` (после «Продолжить просмотр») с кнопкой «Что посмотреть сегодня?».
- Тап → `.sheet` `TonightView` (`Views/Tonight/TonightView.swift`): большой постер, название, год, жанры, рейтинг; кнопки:
  - «Подробнее» → `AppRoute.title(id:)`;
  - «Смотреть»: для фильма сначала `fetchDetails(for:)`, затем `navigationState.player = PlayerPresentation(...)`; для сериала всегда `AppRoute.title(id:)`. Элементы списков (`/v1/bookmarks/{id}`, как и история) почти наверняка приходят без `videos`. Тогда `MediaItem.files` пуст, и `PlayerLink` с таким элементом откроет `about:blank`. Поэтому «Продолжить просмотр» и ходит через `detailsById`. Проверить по логу `ResponseLoggingPlugin`, есть ли `videos` в ответе папки;
  - «Другой» → `picker.next`.
- `Menu` «Папка: <название>» со списком папок; выбор сохраняется в `@AppStorage("tonightFolderId")`.
- Модель `TonightModel` (`@Observable`): грузит папки, затем элементы выбранной папки и кеширует их на время показа листа.
- Пустая папка: `ContentUnavailableView` «В папке пусто» + выбор другой папки.
- Accessibility id: `main.tonight`, `tonight.poster`, `tonight.another`, `tonight.folder`.

**Тесты:**
- Unit: без повторов до исчерпания (детерминированный `SeededGenerator` в тестах), исключение просмотренных, пустой ввод, выбор папки по умолчанию.
- UI: открыть лист → постер не пустой (визуальная проверка) → «Другой» меняет заголовок (`label` до и после; при папке из 1 тайтла `XCTSkip`). Ничего не добавлять и не удалять из закладок.

### Фича 9. Подборки по людям

**Что знает API.**
- `MediaItem.cast: String`, `director: String` — строки через запятую, без ID.
- Ни один существующий запрос не принимает параметр «актёр/режиссёр»: `SearchItemsRequest` шлёт `q`/`type`/`page`, `DiscoverItemsRequest` — `type`/`title`/`genre`/`country`/`year`/`sort`.
- Ищет ли `/v1/items/search?q=` по полю cast, **не проверено** (открытый вопрос №1). Есть ли у `/v1/items` параметры `actor=`/`director=` или у поиска `field=`, тоже неизвестно: в коде таких нет.

**Дизайн с запасом:**
- Пакет (`KinoPubBackend/Discovery/PeopleQuery.swift`):
  ```swift
  public struct PersonQuery: Hashable, Sendable { public let name: String; public let role: Role; public enum Role { case actor, director } }
  public enum PeopleParser {
    public static func names(from field: String) -> [String]   // split по «,», trim, без пустых и «и др.», без дублей, порядок сохранён
  }
  public enum PersonFilmography {
    /// Только тайтлы, где имя — целый токен в cast/director (а не подстрока: «Ли» ≠ «Лиам»), сортировка по году ↓, дедуп по id.
    public static func filter(_ items: [MediaItem], for query: PersonQuery) -> [MediaItem]
  }
  ```
- Запрос, новый метод `VideoContentService.fetchFilmography(_ query: PersonQuery, page: Int?) -> ItemsPage`:
  1. `SearchItemsRequest(contentType: nil, page:, query: name)`.
  2. На клиенте `PersonFilmography.filter`.
  3. Догружать страницы, пока отфильтрованных < 12 и есть следующая страница (максимум 3 страницы).
- Если разведка покажет, что сервер поддерживает `actor=`/`director=` у `/v1/items`, заменить шаг 1 на `DiscoverItemsRequest` с новым параметром. Клиентский фильтр оставить как страховку.

**Приложение:**
- `MediaItemFieldsCard.swift`: строки «Режиссёр» и «В ролях» вместо `Text(row.value)` рендерятся как перенос-лейаут из кнопок-«пилюль» (`Button { route(.person(...)) }`), по `PeopleParser.names`.
  - Сам `MediaItemFieldsCard` получает `onPerson: (PersonQuery) -> Void`; `MediaItemView` передаёт `navigationState.append(.person(q))`.
  - Если нужна правка `MediaItemView`, это одна строка, согласовать с владельцем. Проще: `NavigationLink(value: AppRoute.person(q))`, тогда `MediaItemView` не трогается вовсе.
  - Каст длинный: показывать первые 8 + «Ещё N».
- `Views/Person/PersonFilmographyView.swift`: заголовок — имя, подзаголовок — роль; сетка `PagedItemsGridView`-стиля (переиспользовать существующий `PagedItemsGridView`, если он принимает загрузчик) или `ContentItemsListView`. Пустой результат: «Ничего не найдено по имени».
- `AppRoute.person(PersonQuery)` + destination в общем модификаторе (после I-5 это одна точка).
- Accessibility id: `title.person` (каждая пилюля), `person.grid`, `person.poster`.

**Тесты:**
- Unit: парсер (запятые, пробелы, «и др.», дубли), фильтр токеном, сортировка, мок `URLSessionMock` для пагинации.
- UI: страница тайтла из поиска («Тед», как в существующем тесте) → тап по первому `title.person` → экран с заголовком-именем и ≥1 постером, иначе `XCTSkip`, если поиск не ищет по актёрам.

### Фича 10. «Новые серии ваших сериалов»

**API.** Отдельного эндпоинта «новые серии» в коде нет (только `/v1/watching?id=&video=&season=` = `GetWatchingDataRequest`, read-only GET). Публичный API kino.pub, возможно, имеет `GET /v1/watching/serials` (вероятно, с `subscribed=1`) со счётчиком новых/непросмотренных серий на сериал. В коде его нет, это **не проверено** (входит в открытый вопрос №1). Если он работает, он становится основным источником (один запрос), а схема ниже — запасной. Запасной дизайн на имеющихся запросах:
- Источники:
  - сериалы из истории (`fetchHistory`, `HistoryEntry.isSeries`);
  - сериалы из всех папок закладок (`fetchBookmarks` → `fetchBookmarkItems`, фильтр `MediaType.kind == .series`).
- Дедуп по id, сортировка кандидатов по `lastSeen` (история) / `updatedAt` (закладки). Ограничить 12, конкурентность 3, как `RecommendationsStore.detailsConcurrency`.
- **Нагрузка.** Главная уже шлёт историю, до 12 `/v1/watching` (Continue) и цепочку рекомендаций, а бэкенд отвечает 502/504 на всплески. Поэтому:
  - не запрашивать историю повторно, а переиспользовать первую страницу, загруженную `ContinueWatchingModel` (вынести её в общий `HistoryCache` на сессию);
  - стартовать после завершения Continue, а не параллельно;
  - закладки: не больше 3 папок (по `updated` ↓), только первая страница каждой;
  - для сериалов, уже проверенных Continue, переиспользовать их `WatchData`.
- Для каждого `fetchWatchMark(id:, video: nil, season: nil)` → `WatchData` со всеми сериями и `status`.

**Пакет** (`KinoPubBackend/Discovery/NewEpisodes.swift`):
```swift
public struct EpisodeRef: Hashable, Sendable { public let season: Int; public let episode: Int }
public struct NewEpisodesSummary: Equatable, Sendable { public let showId: Int; public let unwatched: Int; public let next: EpisodeRef; public let isFresh: Bool }
public enum NewEpisodesResolver {
  /// Серии после самой дальней просмотренной; nil, если пользователь ничего не смотрел (это не «его» сериал) или всё досмотрено.
  public static func summary(showId: Int, watch: WatchData) -> NewEpisodesSummary?
  /// То же, что ContinueWatchingModel.resolve: следующая серия после (season, episode), если та досмотрена.
  public static func episode(after season: Int, _ episode: Int, in watch: WatchData) -> EpisodeRef?
  /// Приблизительная «новизна»: сериал обновлялся после последнего просмотра.
  public static func isFresh(updatedAt: Int?, lastSeen: Int?) -> Bool
}
```

Внутри использовать `UpNextResolver.resolve` (`marks` из `WatchData`). Одновременно **переписать `ContinueWatchingModel.resolve`** на `NewEpisodesResolver.episode(after:)`: это убирает дубль.

Семантика «новых»: «есть непросмотренные серии после последней просмотренной». Дат выхода отдельных серий в модели нет, но есть приблизительный сигнал новизны: `MediaItem.updatedAt` (сериал обновлялся) против `HistoryEntry.lastSeen` (когда пользователь смотрел). Правила:
- `updatedAt > lastSeen` — бейдж «Новые серии» и сортировка выше;
- иначе — «Есть непросмотренные», ниже;
- сериалы, которые уже есть в «Продолжить просмотр» и не свежие, не показывать вовсе, чтобы полка не дублировала Continue.

`updatedAt` есть у элементов закладок (`MediaItem`). Для сериалов только из истории его нет без `fetchDetails`: такие считаются не свежими, чтобы не делать лишних запросов. Для закладок без истории `lastSeen` неизвестен: только «непросмотренные», и только если хоть одна серия смотрелась.

**Приложение:**
- `Views/Main/Shelves/NewEpisodesShelf.swift` + `NewEpisodesModel` (`@Observable`, кеш на сессию, обновление по `continueReloadToken` и `playerDismissals`, как у `ContinueWatchingModel`).
- Карточка — постер с бейджем «+N» и подписью «S2E5». Тап → `AppRoute.title(id:)` (страница сама предложит «Следующая серия» через `UpNextResolver`).
- Полка скрыта при пустом результате.
- Множество id из «Продолжить просмотр» передаётся в модель через общий `HistoryCache`, см. правило дедупа выше.
- Accessibility id: `main.newEpisodes`, `main.newEpisodes.card`.

**Тесты:**
- Unit (`NewEpisodesTests`):
  - ничего не смотрел → nil;
  - смотрел S1E1–3 из 10 → unwatched 7, next S1E4;
  - всё досмотрено → nil;
  - переход сезона;
  - пропуски (просмотр не по порядку);
  - регрессия `ContinueWatchingModel.resolve`: перенести логику и тест-кейсы.
- UI: полка либо отсутствует, либо содержит ≥1 карточку с непустым бейджем; визуальная проверка.

### Фича 13. UI-автотесты и визуальные проверки

**Инфраструктура** (`KinoPubAppleClientUITests/Support/`, после I-1 новые файлы подхватятся автоматически):
- `KinoPubUITestCase.swift` (I-3): базовый класс, `launchApp` с `-readOnlyAccount YES`.
- `VisualAssertions.swift`, без сторонних библиотек:
  ```swift
  extension XCTestCase {
    /// Скриншот элемента → CGImage → дисперсия яркости по сетке 32×32. Пустой/залитый экран ≈ 0.
    func assertNotBlank(_ element: XCUIElement, minStdDev: Double = 12, name: String, file:line:)
    /// Кнопка «видима»: exists, isHittable, frame не нулевой и лежит внутри окна, контраст (p95−p5 яркости) в её кадре ≥ порога.
    func assertVisibleControl(_ element: XCUIElement, minContrast: Double = 40, file:line:)
    /// Всегда прикладывать скриншот (XCTAttachment, lifetime .keepAlways) с именем экрана.
    func attachScreenshot(_ name: String, of app: XCUIApplication)
  }
  ```
  Яркость считается через `CGContext` в 8-bit grayscale из `element.screenshot().image.cgImage`. Пороги подбираются на светлой и тёмной теме: запустить с `-AppleInterfaceStyle Dark`, если поддерживается, или через `XCUIDevice.shared.appearance = .dark` (Xcode 15+).
- Эталонного pixel-diff со снимками **не делать**: живой бэкенд даёт разные постеры, тесты станут флаки. Проверяем инварианты «не пусто» и «видно».

**Новые тесты** (`KinoPubAppleClientUITests/VisualSmokeTests.swift`, `FeatureTests.swift`):
1. `testEveryTabRendersContent`: для Главной, Поиска, Закладок, Загрузок и Профиля открыть вкладку, дождаться контент-якоря (`catalog.poster` / `search.field` / `bookmarks.folder` / `downloads.*` или `ContentUnavailableView` / `profile.*`), затем `assertNotBlank(app.windows.firstMatch)` за вычетом таб-бара и `attachScreenshot`. «Пустая вкладка» = нет якоря **и** нет empty-state-вьюхи.
2. `testTitlePagePrimaryButtonsVisible`: страница тайтла → `assertVisibleControl` для «Смотреть», «Закладки», «Скачать», «Трейлер» (существующие id или добавить `title.play`, `title.bookmark`, `title.download`, `title.trailer`).
3. `testPlayerOverlayButtonsVisible` (скачанная серия): назад, качество, автоплей, таймер сна, skip intro — `assertVisibleControl` после `revealControls`. Ловит «невидимые кнопки», например белое на белом или opacity 0 при hittable.
4. Тесты фич 1, 2, 6, 7, 8, 9, 10 по описаниям выше.
5. Режим `-uiTestDarkMode`: прогон 1–3 в тёмной теме (один параметризованный тест).

**Регистрация в схеме.** Таргет UI-тестов уже в схеме. Новые файлы попадают в него сами после I-1, иначе их нужно регистрировать в pbxproj (секция таргета `KinoPubAppleClientUITests`).

---

## 8. Сводный порядок работ

```
I-1 pbxproj → синхронизированные папки            (пользователь в Xcode / 1 исполнитель)
I-2 -readOnlyAccount  ─┐
I-3 UI-тест база      ─┤ (последовательно, 1 исполнитель, ~1 день)
I-4 сервисы → Backend  │
I-5 AppRoute           │
I-6 пакет KinoPubPlayer│
I-7 разделить PlayerManager + тонкий AppDelegate/OrientationLock
I-8 MainShelvesHeader  │
I-9 пакеты → iOS 26 + swiftLanguageModes [.v5]
                       ▼
   ┌──────────── T-Player: 7 → 1 → 6
   ├──────────── T-Main:   2 → 10 → 8
   ├──────────── T-People: 9
   └──────────── T-QA:     13 (база сразу, тесты фич по мере мёржа)
                       ▼
R-1…R-6 (@Observable, синглтоны, дробление файлов)
```

Если исполнитель один, порядок такой: I-1…I-9 → 7 → 1 → 6 → 2 → 10 → 8 → 9 → 13 (визуальные проверки можно сделать сразу после I-3, они полезны как страховка рефакторинга) → R-*.

---

## 8.0 Статус выполнения (2026-12-14)

Выполнен весь план. Финальный прогон: `swift test` во всех пакетах (Backend 86, Kit 75, UI+Player 35+12) и 25 UI-тестов на iPad-симуляторе, все зелёные.
- I-1…I-9; фичи 1, 2, 6, 7, 8, 9, 10, 13 (`VisualAssertions`, `VisualSmokeTests`: вкладки в светлой и тёмной теме, кнопки страницы тайтла и оверлея плеера; без эталонных снимков); баг «Продолжить» (карточка сразу запускает серию).
- R-1/R-4: `@Observable` для простых моделей, `ErrorHandler`, `AuthState`, `NavigationState`, `NetworkMonitor`, `RecommendationsStore`.
- R-2: `@Observable` для `MediaCatalog`, `SearchModel`, `CollectionsModel`, `BookmarksCatalog`, `DownloadsCatalog`, `MediaItemModel`. Подписки на собственные `$property` заменены на `didSet` + отложенный запуск/debounce, `AuthState` отдаёт `userStatePublisher` для оставшегося Combine.
- Ловушка №1 решена `LazyModel`: модель с побочными эффектами в `init` создаётся один раз.
- R-3, R-5 (разрезание в extension-файлы), R-6 (`Views` → `Features`).
Не переводились по плану (волна 0): `PlayerManager`, `WindowSettings`, `Download<Meta>` в KinoPubKit.
Отступления: `KinoPubPlayer` лежит вторым таргетом в пакете KinoPubUI; разведка API (актёры, `/watching/serials`) не делалась, фичи 9 и 10 работают по запасным схемам.

---

## 8.0.1 Разведка API (2026-12-14, живой аккаунт, только GET)

Проверено DEBUG-пробой `-apiProbe YES` (`Context/APIProbe.swift`): `/watching/serials`, `/watching/movies`, `/items?actor=|director=` (только русские имена), `/items/search?field=cast`, `/types`, `/references/*`, `/device/info`, `/tv` (51 канал), `/items/comments`, `/items/trailer`, `/items/similar`, `/items/{id}?nolinks=1`. Иногда сервер отвечает 401 на единичный запрос из серии: считать сбоем, не повторять вслепую.
Подключено: фильмография через `actor`/`director` (поиск остался запасным), «Новые серии» через `/watching/serials`.

---

## 8.1 Обязательный процесс для каждой задачи (решение пользователя, 2026-12-14)

1. **Проектирование всегда сабагентом на Opus** (read-only: читает код, пишет план/ревью, не правит и не запускает симулятор) до реализации. Относится к каждой фиче и каждому рефакторингу, включая шаги I-* и R-*.
2. **После кода обязательно тестирование трёх видов:** unit-тесты (`swift test` в пакетах и тесты приложения), UI-тесты (XCUITest, под `-readOnlyAccount`) и ручная проверка фичи в симуляторе.
3. Только после этого коммит. Пуш только по явной просьбе.
4. Разрешения пользователя: любые запросы к API и любые нужные действия, кроме удаления аккаунта; `pbxproj` править самостоятельно.

---

## 9. Не делать

- Не переписывать с нуля. Не внедрять TCA, Swinject/Resolver, RxSwift, SnapshotTesting и прочие сторонние фреймворки.
- Не переводить `PlayerManager`/`PlayerView` на `@Observable` в этом раунде; не переводить модели с побочными эффектами в `init` на `@State` без переноса создания в `.task`.
- Не включать Swift 6 language mode / strict concurrency (ни в приложении, ни в пакетах; при tools 6.2 явно `swiftLanguageModes: [.v5]`).
- Не удалять `@UIApplicationDelegateAdaptor`: без него ломаются блокировка ориентации плеера на iPhone и фоновые загрузки.
- Не трогать `Views/macOS` и `#if os(macOS)`-ветки (кроме удаления пустого macOS-`AppDelegate`). Не дописывать macOS-ветки в новый код.
- Не менять поведение `NavigationState.divertPlayer`/полноэкранного плеера, `markFinished`/`toggleWatching`-логику, `LocalHLSServer`, формат `DownloadMeta` (обратная совместимость `downloadedFiles.plist`).
- Не запускать UI-тесты без `-readOnlyAccount`; в тестах не жать «Просмотрено», не менять папки закладок, не выходить из аккаунта, не доигрывать видео до конца (кроме существующего end-card теста под read-only).
- Не делать эталонные pixel-diff скриншоты на живом бэкенде.
- Не фильтровать рекомендации на Главной по выбранному типу каталога (пользователь отклонил).
- Не изобретать «настоящую новизну» серий без дат выхода: честно «есть непросмотренные».
- Не править pbxproj руками параллельно в нескольких ветках.
- Не объединять рефакторинг и фичу в одном коммите.

---

## 10. Открытые вопросы к пользователю (блокирующие)

1. **Возможности API (фичи 9 и 10):**
   - Находит ли `/v1/items/search?q=<Имя Фамилия>` тайтлы по актёру/режиссёру?
   - Есть ли у `/v1/items` параметры `actor`/`director` или у поиска `field=`?
   
   - Для фичи 10: отвечает ли `GET /v1/watching/serials` (и с `subscribed=1`), есть ли в ответе счётчик новых серий?

   Всё проверяется несколькими GET-запросами с вашим токеном, read-only. Если поиск по касту не работает, фича 9 сводится к «тайтлам, где имя встречается в названии», и её стоит отложить. Если `/v1/watching/serials` нет, фича 10 идёт по запасной схеме.
2. **Перевод групп Xcode в синхронизированные папки (I-1):** сделаете это сами в Xcode («Convert to Folder»), или исполнитель правит pbxproj руками? Без этого параллельная работа нескольких исполнителей почти гарантированно конфликтует в pbxproj.
Не вопрос, а принятое решение: папка по умолчанию для фичи 8 ищется по названию («Буду смотреть» / «Смотреть позже» / «Watch later», без регистра), иначе берётся первая. Пользователь может выбрать другую, выбор запоминается.
