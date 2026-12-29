# KinoPub для Apple TV: спека дизайна и реализации

Холст: «KinoPub — Apple TV» (https://claude.ai/artifact/2mhFQHrctMQiCPbtT3ViYV), доски 0–10.
Цель: tvOS 26 (минимальная), Liquid Glass, только тёмная тема, пульт Siri Remote, экран 1920×1080 pt.
Статус: **утверждено 17.12.2026 (все ★), сделано T0–T13, Apple TV в релизах 1.1–1.2.** Открытое — в [ROADMAP](../ROADMAP.md). Документ — история решений, на его разделы ссылаются комментарии в коде.

Главное правило то же, что для Mac (`mac-architecture.md` §3), и для ТВ оно приоритет номер один.
**Это не отдельное tvOS-приложение.** Работает тот же таргет `KinoPubAppleClient` и те же экраны. Разница живёт:
- в адаптерах `PlatformAdapters.swift`;
- в environment-значении `platformChrome` (`enum PlatformChrome { phone, pad, mac, tv }`). Сейчас его **нет в коде**: в `RootView.swift:38` есть только модификатор `AppChrome`, а `platformChrome` из mac-architecture §3.1 не заведён. Это предусловие (шаг T0);
- в обёртке `PlayerVideoSurface`;
- в нескольких tvOS-only файлах. Каждый из них обоснован в §4.

Дата исследования: 2026-12-17. Пакеты собраны под tvOS на временной копии (§5). Репозиторий не менялся.

---

## 0. Что выяснено (исследование)

| Тема | Вывод | Источник |
|---|---|---|
| Навигация на tvOS | `TabView` в стиле по умолчанию даёт вкладки сверху (Liquid Glass, прячутся при прокрутке). `.sidebarAdaptable` на tvOS даёт боковую панель, которая после выбора сворачивается в капсулу. Это схема приложения TV с 17.2. По HIG у бара на tvOS высота 68 pt, верхний край в 46 pt от экрана; «Назад» на пульте всегда возвращает фокус в бар. | Apple: *Enhancing your app content with tab navigation*, `sidebarAdaptable`, HIG *Tab bars: tvOS* |
| Баги сайдбара на tvOS 26 | (1) В `NavigationStack` внутри `.sidebarAdaptable` переходы push/pop не анимируются, экран сразу встаёт на место. (2) С `TabSection` «Назад» на пульте не открывает панель. (3) `.searchable` на странице поиска перекрывается кнопкой панели. | Apple Developer Forums 849662, 760888, 843158 |
| Плеер | `AVPlayerViewController` на tvOS даёт три точки расширения: `transportBarCustomMenuItems` (`UIAction`/`UIMenu` в транспорт-баре), `customInfoViewControllers` (свои вкладки по свайпу вниз, высота по самой высокой), `contextualActions` (кнопки по времени, например «Пропустить»). Плюс `nextContentProposal` для «следующей серии». Apple советует не добавлять в плеер свои жесты. | WWDC21 10191, *Customizing the tvOS playback experience*, *Presenting content proposals in tvOS* |
| Риски AVKit | На бетах tvOS 26 замена `customInfoViewControllers` при открытых вкладках роняла приложение (исправлено в бете 6). `transportBarCustomMenuItems` не убирает системные «Аудио» и «Субтитры», и это нам подходит. | Forums 796922, 737573 |
| Top Shelf | `TVTopShelfContentProvider` → `TVTopShelfSectionedContent` (ряды) или `TVTopShelfCarouselContent` (полноэкранный). У элемента есть `displayAction`, `playAction` (URL в приложение) и `playbackProgress`. | Apple TVServices |
| Вход | kino.pub использует device code (`/oauth2/device`, `VerificationResponse.verificationUri`). На ТВ это лучший вариант: без пароля и без клавиатуры. На tvOS нет браузера (`openURL` на сайт некуда открыть) и нет `UIPasteboard`. iCloud Keychain на tvOS не синхронизируется, так что токен на ТВ получается отдельно. | Forums 18480, Tech Talk 505 |
| Хранилище | На tvOS нет постоянного места под гигабайты видео, поэтому загрузки на ТВ бессмысленны. Что Caches может быть вычищен системой и что `UserDefaults` ограничен (порядка 1 МБ), я знаю по памяти, источник не открывал: **не проверено**. Настроек и недавних поисков это всё равно не касается. | — |
| Как делают другие | Приложение TV (tvOS 26): Liquid Glass, постерный 2:3 арт, крупный герой. Infuse 8: модульная Главная из рядов, буквенный указатель при быстрой прокрутке. Обе схемы совпадают с нашей Главной на iPad. По YouTube для tvOS поиск ничего не дал: **не проверено**. | 9to5mac, Apple Newsroom, Firecore |
| WebKit | В проекте его нет (grep пуст), так что это не блокер. | репозиторий |

---

## 1. Решения (★ — рекомендация)

### 1.1 Навигация (доски 0, 3)
- **★ А. Вкладки сверху.** Порядок: Поиск (лупа, `Tab(role: .search)`) · Главная · Обзор · Библиотека · Профиль (иконка).
  Это системный `TabView` в стиле по умолчанию (на tvOS это бар сверху). `.tabBarOnly` в документации описан для iPad и Mac, поэтому на tvOS не ставим. Вкладка ТВ стоит после Обзора, за флагом `showTVTab`, как на iOS.
- Б. Боковая панель через `.sidebarAdaptable`, как в приложении TV. Даёт место для папок и «Истории», но у неё три бага tvOS 26 (§0).
- В. Своя рейка, как у YouTube. Пишется с нуля и идёт против системы. Отклонено.
- Переиспользование: А и Б равны, потому что объявления `Tab` в `TabsNavigationView` одни и те же, а разница в одной строке стиля. Выбор чисто по UX.
- Библиотека на ТВ: сегменты Закладки · История (без Загрузок). Папки закладок открываются строкой внутри «Закладок».

### 1.2 Главная и фокус (доски 1, 2)
- **★ Герой — первый тайтл из «Продолжить»**. Арт 1920×~710 (герой 450 pt, `ChromeMetrics.homeHeroHeight`, плюс подъём под вкладки), затухает влево и вниз; название 76 pt в одну строку. Ряд «Продолжить» виден при запуске без прокрутки (21.12.2026, по просьбе владельца: один сериал не должен занимать весь телевизор; было 1920×760).
  - Текст: «Продолжить просмотр», название 92 pt, строка «С2 · Э4 · Чужие берега · осталось 24 мин», оценки, 4K, прогресс 520 pt.
  - Кнопки: «▶ Продолжить С2 · Э4» (в фокусе при открытии) и «О сериале».
  - Если «Продолжить» пусто, в героя идёт первый тайтл «Сейчас смотрят» с кнопкой «Смотреть».
- Б. Карусель с автолистанием. Нужен новый код и арт 16:9 у всех. Движение без действия на ТВ раздражает. Отклонено.
- В (максимум переиспользования). Без героя: крупная карточка «Продолжить» как на iPad, только в метриках ТВ. Нового кода 0.
- **Цена ★ для переиспользования:** `MainHeroView`, около 100 строк только для tvOS. Оставляю ★, потому что первый экран на ТВ смотрят с 3 м, и карточка 560 pt на экране 1920 теряется. Если пользователь сочтёт это лишним, В — запасной вариант без потерь.
- Полки те же, что на iPad, в том же порядке: Продолжить, Сейчас смотрят, Новые серии, Вам может понравиться.
- Размеры (`platformChrome == .tv`):
  - поля 80 по бокам, 60 сверху и снизу;
  - шаг между карточками 40, между полками 56;
  - заголовок полки 32 pt bold;
  - карточка «Продолжить» 430×242, радиус 18;
  - **постер 248×372** (6,5 в ряд), радиус 16, подпись 22 pt, вторая строка 19 pt.
- **★ Фокус А — системный `.buttonStyle(.borderless)`.** Картинка поднимается (≈1,1), даёт блик и параллакс за пальцем. Подпись остаётся под постером и светлеет. Ячейка `ContentItemView` одна на все платформы.
  - Б, `.card`: подпись уезжает в плашку, значит нужна вторая ячейка.
  - В, своё кольцо как на Mac: плоско, на ТВ так не принято.
- **Бейдж оценок виден всегда.** Это общий `TitleRatingsView`, `.poster`, шрифт 16 pt.
  Вариант «только в фокусе» чище, но требует отдельного режима ячейки. ★ выбрана ради переиспользования: цена для UX небольшая.
- Долгое нажатие открывает то же меню, что «···» (`PosterContextMenu`, `.contextMenu` есть на tvOS).
- Pull-to-refresh на ТВ не бывает. Главная перезагружается при возврате на вкладку, если данные старше 5 минут (тот же `reloadToken`).

### 1.3 Обзор (доска 4)
- Тип — ряд капсул (`DiscoverTypeBar`). Фильтры — чипы `CatalogFilterBar`, как на Mac ★А.
- **★ Чип открывает системный `.sheet`** (на tvOS это модальный экран по центру). Внутри то же содержимое фильтра, что в листе iPad и поповере Mac. Изменения применяются сразу, «Назад» на пульте закрывает. Нового кода 0: `adaptivePresentation` на tvOS идёт в ветку `.sheet`. ★ выбрана ради переиспользования; цена для UX в том, что сетка на время выбора скрыта.
- Б. Шторка справа шириной 660, сетка остаётся видна (она нарисована на доске 4). Около 60 строк `FilterSideSheet` только для tvOS. Можно добавить позже, если `.sheet` покажется тяжёлым.
- В. Одна кнопка «Фильтры» и весь лист на полный экран.
- Слайдеров на tvOS нет (`Slider` недоступен), поэтому рейтинг и год меняются шагами (кнопки ‹ ›). Если в секциях фильтра есть `Slider`, он уходит за адаптер.

### 1.4 Страница тайтла (доска 5)
- **★ А. Арт на весь экран**, текст слева.
  - Название 96 pt, оригинальное название, мета-строка, оценки, 4K, звук и CC.
  - Описание в 3 строки; выбор открывает полный текст в шторке.
  - Ряд кнопок: «▶ Продолжить С2 · Э4» (белая), затем круглые стеклянные кнопки: С начала, В закладки, Буду смотреть, «···».
  - Ниже капсулы сезонов, Похожие, Актёры, и ряд серий 16:9 (360×202) с ✓ и прогрессом.
- Б. Шапка как на iPad. Нового кода меньше, но с 3 м мелко.
- Переиспользование: ★А стоит около 120 строк новой раскладки шапки (`MediaItemTVHeader`). Модель, `TitleActions`, `MediaItemEpisodesShelf` и `EpisodeCardView` общие. Это осознанная цена: шапка iPad на ТВ читается плохо.

### 1.5 Плеер (доски 6, 7)
- **★ А. Системный `AVPlayerViewController`.** `NativePlayerView` уже им является, на tvOS он идёт без наших жестов.
  - От системы: перемотка тачпадом, ±10 с кликом по краю, Siri («что он сказал?»), Control Center.
  - Транспорт-бар справа налево: системные «Аудио» и «Субтитры» (дорожки HLS из `PlayerManager+MediaSelection`), затем наши `transportBarCustomMenuItems`:
    - **Качество** (`UIMenu` из `BestVideoQualityFinder` и файлов);
    - **Скорость** (если на tvOS работает системный `AVPlayerViewController.speeds`, берём его, а свой пункт не делаем; проверить в T7);
    - **Таймер сна** (`KinoPubPlayer`);
    - **Серии** (открывает вкладку «Серии»).
  - Вкладки по свайпу вниз (`customInfoViewControllers`): Инфо (системная), **Серии** (наш `PlayerEpisodesPanel` в `UIHostingController`, горизонтальный ряд), Похожее.
  - **«Следующая серия» в меню транспорта** — `skipToNextEpisode()`, как кнопка на iOS: в середине серии позиция сохраняется, серия не отмечается просмотренной (раньше отмечалась); в последних 5 % / во время отсчёта / после конца — отмечается, как карточка.
  - **«Следующая серия»** — `contextualActions` на титрах (метка из `PlayerManager+UpNext`), плюс `nextContentProposal` с карточкой и таймером 8 с.
  - Выбор серии переключает элемент без закрытия плеера.
  - Позиция пишется общим `PlayerManager+WatchMarks`.
- Б. Свой SwiftUI-оверлей, как на Mac. Около 600 новых строк, он спорит с фокусом и отнимает системные жесты пульта.
- В. Гибрид со своим оверлеем «Далее». Оверлей забирает фокус. Отклонено.
- Оверлеи из `PlayerView` (HUD, свои контролы) на tvOS выключены через `platformChrome`. Статус «загрузка/ошибка» и «Начать сначала?» остаются: это не фокусируемые элементы или алерт.
- «Пропустить заставку» встанет в те же `contextualActions`, когда API даст метки интро.

### 1.6 Поиск (доска 8)
- **★ А. Отдельная вкладка-лупа** с `.searchable`. Системная клавиатура в одну строку, диктовка с кнопки микрофона, ввод с iPhone.
  Результаты — ряд постеров, обновляется при вводе с задержкой 300 мс. Пустой запрос показывает «Недавние» и «Популярное».
- Б. Поле наверху «Обзора»: клавиатура вытесняет каталог.
- Известный баг `.searchable` под кнопкой сайдбара при ★ вкладок сверху не возникает.

### 1.7 Активация (доска 9)
- **★ А. Код 120 pt + QR + текст.**
  - Текст: «На телефоне или компьютере откройте kino.pub, в профиле найдите «Активация устройства», введите код и нажмите «Добавить». Экран обновится сам.»
  - QR (CoreImage `CIQRCodeGenerator`, есть на tvOS) ведёт на `verificationUri`.
  - Статус «Ждём подтверждения на сайте…». Кнопка «Получить новый код» повторяет `fetchDeviceCode`.
- Б. Только код и текст, как сейчас.
- Кнопки «Активировать» на ТВ нет. Фраза «Код автоматически копируется в буфер обмена» на ТВ неправда, поэтому нужен tvOS-вариант строки `Auth_CodeActivationText`.
- Не обещаем, что код подставится сам: `VerificationResponse` декодирует только `verification_uri` (вопрос 3).

### 1.8 Top Shelf (доска 10)
- **★ А. Секции** (`TVTopShelfSectionedContent`):
  - «Продолжить»: 16:9, `playbackProgress`, до 10 штук;
  - «Новые серии»: постеры.
  - `displayAction` → `kinopub://item/<id>` (страница тайтла), `playAction` → `kinopub://play/<id>?season=&episode=` (сразу серия с места).
- Б. Полноэкранная карусель: нужен арт 1920×1080 и описание у каждого.
- В. Статичная картинка.
- Данные: приложение пишет снимок «Продолжить» и «Новые серии» (JSON, id, название, URL арта, прогресс, deep link) в общий контейнер App Group `group.com.iudovenko.kinopub`.
  Пишет после загрузки Главной и после закрытия плеера, затем вызывает `TVTopShelfContentProvider.topShelfContentDidChange()`. Расширение только читает: без сети и без токена.

### 1.9 Не в v1
- **Загрузки.** Постоянного хранилища нет. Вкладки и строки «Загрузки» скрываются через `platformChrome == .tv`, без форков экранов. `DownloadManager` в tvOS-сборке не создаётся.
- **Экспорт логов** (`ShareLink`/`UIActivityViewController` на tvOS нет). В Профиле остаётся «Версия и сборка».
- **PiP** (на tvOS он есть, отложено в v1.1).
- **Профили домочадцев** (вопрос 1).
- **Таймер сна оставляем**: логика уже в `KinoPubPlayer`, на ТВ это один пункт меню.
- **ТВ-каналы**: вкладка за флагом, `LivePlayerView` → `PlayerVideoSurface`.

---

## 2. Карта переиспользования

Обозначения: **О** — общий как есть; **А** — общий с адаптером; **T** — только tvOS. В скобках — с какими платформами общий.

### 2.1 Пакеты
| Модуль | Статус | Что сделать для tvOS |
|---|---|---|
| `KinoPubBackend` | **О** (iOS, Mac, TV) | Добавить `.tvOS(.v26)`. Собирается без правок (проверено). |
| `KinoPubLogging` | **О** (все) | Добавить `.tvOS(.v26)`. |
| `KinoPubKit` | **А** (все) | `.tvOS(.v26)`. Одна ошибка: `volumeAvailableCapacityForImportantUsageKey` в `DownloadStorageSummary.swift:47–49`, её закрыть `#if !os(tvOS)` (загрузок на ТВ нет). Новое: `TopShelfSnapshot` (Codable + чтение и запись в App Group). Его использует приложение и расширение, покрыт `swift test`. |
| `KinoPubUI` | **А** (все) | `.tvOS(.v26)`. Пять ошибок: `systemBackground`, `secondarySystemBackground`, `secondarySystemFill`, `tertiarySystemFill` в `Colors+Extension.swift:27–31` → свои цвета (тема всё равно тёмная); `ShareLink` в `TitleActions.swift:149` → адаптер `.shareAction` (на tvOS ничего). Плюс метрики `.tv` и `FocusPosterStyle`. |
| `KinoPubPlayer` | **О** (все) | Таймер сна и политики переиспользуются; `PlayerKeyMap` с Mac на ТВ не нужен. |

### 2.2 Слой приложения
| Файл | Статус | Примечание |
|---|---|---|
| `AppContext`, `Services/*` (Auth, AccessToken, User, Configuration) | **О** (все) | |
| `KeychainStorageImpl` | **О** (iOS, TV) | `AfterFirstUnlock` работает на tvOS. Mac-флаг `kSecUseDataProtectionKeychain` ТВ не мешает. |
| `States/*`, `NavigationState`, `RouteDestinations` | **О/А** (все) | Новый маршрут из deep link: `kinopub://item`, `kinopub://play`. `onOpenURL` в проекте пока нет. Обработчик будет общий: им же потом воспользуются Universal Links на iOS. |
| `AppDelegate` | **А** | Блоки ориентации и `requestGeometryUpdate` под `#if os(iOS)`. `UISegmentedControl.appearance` в `KinoPubAppleClientApp.swift` тоже под `#if os(iOS)`. |
| `Custom/LogExport` | iOS/Mac | На tvOS файл исключён `#if`. |
| `Custom/BestVideoQualityFinder` | **А** | Размер экрана на ТВ = 3840×2160, если `UIScreen.main.nativeBounds` даёт 4K, иначе 1920×1080. |

### 2.3 Экраны
| Экран | Статус | Адаптер для `.tv` |
|---|---|---|
| Оболочка `TabsNavigationView` | **А** (iOS, TV) | Те же `Tab`. На tvOS — `.tabViewStyle(.tabBarOnly)`, без `.tabBarMinimizeBehavior`, без вкладки Загрузок. `fullScreenCover` для плеера работает. |
| Главная `MainView`, полки, `ContinueWatchingView` | **А** (все) | Метрики `.tv`; герой (`MainHeroView`, это вид для `.tv` внутри того же `MainView`, ~100 строк). `.refreshable` → перезагрузка при появлении вкладки. `topBarTrailing` → `.primaryTrailing` (уже адаптер). |
| Обзор `SearchView`, `DiscoverTypeBar`, `ShelfListView`, `PagedItemsGridView`, `Collections/*` | **А** (все) | `adaptivePresentation` получает ветку tvOS → `.sheet` (★). `.pickerStyle(.segmented)` на tvOS есть. |
| Поиск `SearchModel`, `RecentSearches`, `PosterGrid` | **О** (все) | Вкладка `role: .search`, как на iOS. |
| Тайтл `Features/MediaItem/*` | **А** (все) + **T** шапка | `MediaItemTVHeader` (~120 строк) вместо `MediaItemHeaderView` при `.tv`. `presentationDetents` в `EpisodesDownloadSheet` и `PosterContextActions` → адаптер (шит загрузки серий на ТВ не показывается). |
| Плеер `PlayerManager*` (7 файлов) | **О** (все) | Метки, Up Next, медиа-выбор, журнал. `externalMetadata` ставим и на tvOS: он кормит вкладку «Инфо». |
| Плеер `PlayerView` | **А** | Оверлеи-контролы, `DragGesture`, ориентация, idle-таймер → `platformChrome != .tv`. Поверхность → `PlayerVideoSurface`. |
| Плеер `NativePlayerView` | **А** (iOS, TV) | Тот же `UIViewControllerRepresentable`. На tvOS без тапов, удержания и свайпов (они закрыты `#if os(iOS)`). На ТВ навешивает слоты AVKit через `TVPlayerSlots` (§4). |
| Плеер `PlayerEpisodesPanel` | **О** (все) | На ТВ в `UIHostingController` внутри вкладки «Серии», горизонтальная раскладка через параметр `axis`. |
| Библиотека `LibraryView`, `BookmarksView`, `HistoryView` | **А** (iOS, TV) | Сегменты Закладки · История (на ТВ без Загрузок). |
| Профиль `ProfileView` / `SettingsSections` (Mac шаг 11) | **А** (все) | Те же группы: Просмотр, Главная, Аккаунт. Группы «Загрузки» и «Логи» при `.tv` скрыты. `navigationBarTitleDisplayMode` → `.largeNavigationTitle()` (адаптер есть). |
| Вход `AuthView`, `AuthModel` | **А** (все) | `openActivationURL` и кнопка «Активировать» скрыты при `.tv`. `ActivationQRView` (~40 строк, **T**, но может пригодиться и Mac). |
| Загрузки `Features/Downloads/*` | iOS/Mac | На tvOS не собирается: файлы под `#if !os(tvOS)`, точки входа скрыты `platformChrome`. |
| ТВ-каналы `Features/TV/*` | **А** | `LivePlayerView` → `PlayerVideoSurface`. За флагом. |

### 2.4 Оценка доли
- В фичах приложения около 14,8 тыс. строк, плюс пакеты.
- Новое только для tvOS:
  - Top Shelf-расширение ~150;
  - слоты AVKit `TVPlayerSlots` ~250;
  - шапка тайтла ~120;
  - герой Главной ~100;
  - QR ~40;
  - метрики и фокус ~100.

  Итого **≈ 750–850 строк**.
- Адаптеры: ~200 строк, в основном расширения уже существующих Mac-адаптеров.
- **Общего кода около 90 %**, по тому же счёту, что у Mac (~90 %).
- С чем общее:
  - модели, сеть, сервисы, все модели экранов и плеера — со всеми четырьмя платформами;
  - оболочка вкладок — с iPhone и iPad;
  - `platformChrome`, фильтры-чипы и `PlayerVideoSurface` — с Mac;
  - `NativePlayerView` — с iOS.

---

## 3. Паттерн адаптеров: что добавить к Mac-плану

1. **`platformChrome` (новый, общий с Mac) с кейсом `.tv`.** Корень окна задаёт `.environment(\.horizontalSizeClass, .regular)`, как на Mac. Тогда все экраны с `sizeClass == .regular` берут iPad-раскладку, и это главный рычаг переиспользования.
   Размеры берутся из одного `ChromeMetrics` (KinoPubUI): `screenInset`, `posterWidth`, `shelfSpacing`, `titleFont`… Экран не пишет `#if os(tvOS)`, он читает `metrics.posterWidth`.
2. **`PlatformAdapters.swift`**: в существующие функции добавляется ветка `#elseif os(tvOS)`.
   - `inlineNavigationTitle`, `hidesNavigationBar` — no-op;
   - `adaptivePresentation` — `.sheet` (★; шторка справа — вариант Б);
   - `listEditing` — no-op;
   - новый `.shareAction(item:)` — на tvOS ничего;
   - новый `.focusPoster()` — `.buttonStyle(.borderless)` на tvOS, no-op на остальных.
3. **`PlayerVideoSurface`** (Mac шаг 5): ветка tvOS — `NativePlayerView` + `TVPlayerSlots`.
4. **`PlayerPresenter`** (Mac шаг 5): на tvOS — тот же `fullScreenCover`, что на iOS.
5. **Важно про `#if`.** Почти везде в коде стоит `#if os(iOS) … #else …`. На tvOS условие `os(iOS)` ложно, и сборка уходит в ветку **macOS** (например, `adaptivePresentation` попадёт в `popover`). Каждое место нужно разобрать заново (§5, шаг T2).
6. **Новые tvOS-only файлы** лежат в `Features/tvOS/**` и целиком под `#if os(tvOS)`, как Mac-файлы в `Features/macOS/**`.

---

## 4. Новые tvOS-only части и почему без них нельзя

| Часть | Зачем именно tvOS-only |
|---|---|
| `TopShelfExtension` (новый таргет, ~150 строк) | Top Shelf — отдельный процесс-расширение, у других платформ аналога нет. Данные — общий `TopShelfSnapshot` из KinoPubKit. |
| `TVPlayerSlots` (~250) | `transportBarCustomMenuItems`, `customInfoViewControllers`, `contextualActions` и `nextContentProposal` есть только в tvOS AVKit. Содержимое пунктов берётся из общего `PlayerManager`. |
| `MediaItemTVHeader` (~120) | Шапка iPad с 3 м нечитаема, а у ★А другая композиция. Подвиды внутри общие. |
| `MainHeroView` (~100) | Герой есть только на ТВ: на iPad его роль играет крупная карточка «Продолжить». |
| `ActivationQRView` (~40) | На ТВ нельзя открыть ссылку, QR заменяет кнопку «Активировать». Сделан на CoreImage, так что годится и Mac. |
| Ассеты | tvOS требует слоистую иконку (App Icon & Top Shelf Image brand assets, 400×240 и 1280×768) и статичную картинку Top Shelf. |

---

## 5. Блокеры сборки (проверено)

Пакеты собраны с `.tvOS(.v26)` на временной копии: `xcodebuild build -destination 'generic/platform=tvOS Simulator'`, SDK tvOS 27.2.
- `KinoPubBackend`, `KinoPubLogging` — **BUILD SUCCEEDED**.
- `KinoPubUI` — 5 ошибок (§2.1: системные цвета, `ShareLink`).
- `KinoPubKit` — 2 ошибки (`volumeAvailableCapacityForImportantUsage`).

**Главный объём работы — 68 мест `#if os(iOS)` в 25 файлах** (grep 17.12.2026). Под ними сейчас лежат и те файлы, что в карте помечены как общие: `NativePlayerView` (весь файл), `TabsNavigationView` (весь файл, Mac-шаг 1), а также `PlatformAdapters`, `PlayerView`, `RootView`, `NavigationState`, `RouteDestinations`, `MainView`, `MediaItemView`, `CatalogFilterBar`/`Sheet`, `ContentItemsListView`, `BookmarkFoldersSheet`, `AuthModel`, `ProfileView` и другие. «Общий» здесь значит, что код подходит для ТВ, а не что он соберётся сам. В шаге T2 по каждому месту решается одно из трёх: `os(iOS) || os(tvOS)`, новая ветка `#elseif os(tvOS)` или оставить iOS-only.

Что ещё упадёт в приложении (по grep; полную картину даст первая сборка):
- `swipeActions` (DownloadsView) и `EditMode` — под загрузками, на tvOS не собираются;
- `presentationDetents` (EpisodesDownloadSheet, PosterContextActions) → адаптер;
- `requestGeometryUpdate` и `orientationLock` (AppDelegate, PlayerView) → `#if os(iOS)`;
- `DragGesture` (PlayerView) недоступен на tvOS → под `platformChrome`/`#if`;
- `UIActivityViewController` и `.popover` (LogExport) → файл исключён;
- `UISegmentedControl.appearance()` (App) → `#if os(iOS)`;
- `ShareLink` (MediaItemDescriptionCard) → `.shareAction`;
- `.refreshable` на tvOS не обновляет жестом → перезагрузка при появлении;
- `UIPasteboard` в коде нет, но строка его обещает (§1.7);
- `Launch Screen.storyboard` — iOS-only, как на Mac (исключить для appletv*).

Не блокеры: WebKit (нет в проекте), Keychain (работает), фоновая `URLSession` (не создаём: загрузок нет), `MPNowPlayingInfoCenter` (есть на tvOS).

---

## 6. Порядок реализации

**Зависимость:** tvOS начинается после Mac-шагов 1–5: адаптеры, общий корень окна, единый канал плеера `PlayerPresenter` + `PlayerVideoSurface`. По git сделаны шаги 1, 3 и 4. Шаг 2 (таргет Mac UI-тестов) ещё нет: папки `KinoPubMacUITests` нет. Шаг 5 нужен ТВ, его не переставлять. Mac-шаг 11 (`SettingsSections`) желателен до T9.

**T0 (предусловие, общий с Mac):** завести `PlatformChrome` и `\.platformChrome` в KinoPubUI (iOS выводит phone/pad из size class, Mac ставит `.mac`) и перевести на него места, где экранам нужно «это Mac».

Каждый шаг — отдельный коммит. Он собирается на 4 направлениях (iPad, iPhone, Mac, tvOS Simulator) и не ломает iOS UI-набор.

| # | Шаг | Готово, когда | Как проверить |
|---|---|---|---|
| T1 | Пакеты: `.tvOS(.v26)` во всех `Package.swift`, 7 ошибок закрыть адаптерами. | 4 пакета собираются под tvOS, `swift test` зелёный. | `timeout 900 xcodebuild build -scheme KinoPubUI -destination 'generic/platform=tvOS Simulator'` и так для каждого. |
| T2 | Таргет компилируется под tvOS: `SUPPORTED_PLATFORMS += appletvos appletvsimulator`, `TARGETED_DEVICE_FAMILY` + 3, `TVOS_DEPLOYMENT_TARGET = 26.0`, storyboard и Downloads исключены. Ассеты иконки и Top Shelf. `platformChrome = .tv`. **Разбор всех 68 `#if os(iOS)`** (§5). | Приложение запускается в симуляторе Apple TV 4K и показывает вход. | Сборка 4 направлений, iOS UI-набор зелёный, скриншоты iPad/iPhone без изменений. |
| T3 | Тестовая инфраструктура: таргет `KinoPubTVUITests` (отдельная папка, общий `Support/` через membership exception), схема `KinoPubTV`. Смоук: запуск с `-seedFixtures YES` → вкладки на месте. | `Executed 1`, 0 failures. | §7. |
| T4 | Оболочка: вкладки сверху ★, Библиотека без Загрузок, Профиль. | Фокус проходит по всем вкладкам. | TV UI: `XCUIRemote` → вправо ×4, проверка `selected`. |
| T5 | Главная: метрики, `.focusPoster()`, герой, полки. | Скриншот против доски 1. | TV UI + скриншот. iPad-скриншоты без изменений. |
| T6 | Тайтл: `MediaItemTVHeader`, сезоны, серии, меню «···». | Доска 5. | TV UI: из Главной `select` → тайтл → вниз к сериям. |
| T7 | Плеер: `PlayerVideoSurface` (tvOS), `TVPlayerSlots`: Качество, Скорость, Таймер сна, Серии, вкладка «Серии», «Следующая серия». | Видео на фикстуре играет, позиция пишется, серия переключается. | TV UI на тестовом HLS из фикстур; unit: модель пунктов меню в `KinoPubPlayer`. |
| T8 | Поиск: вкладка `.search`. | Ввод «пац» даёт результаты. | TV UI: `typeText` в поле поиска. |
| T9 | Обзор: чипы и фильтр в `.sheet` (★). | Фильтр применяется сразу. | TV UI + скриншот доски 4. |
| T10 | Активация: QR, текст tvOS, «Новый код». | Вход на реальном аккаунте (вручную, один раз). | TV UI в режиме без токена: код и QR видны. |
| T11 | Deep links `kinopub://item`, `kinopub://play` (новые: `onOpenURL` и URL-схем в проекте сейчас нет, grep 17.12.2026) + `TopShelfSnapshot` в App Group `group.com.iudovenko.kinopub`. | URL открывает тайтл или плеер. | Unit `swift test` (снимок, разбор URL); TV UI: `XCUIApplication().open(url)`. |
| T12 | Расширение Top Shelf (★ секции): таргет `com.iudovenko.kinopub.TopShelf`, команда R5SC799T8X, та же App Group. | Ряд виден на домашнем экране симулятора. | Вручную + скриншот доски 10. |
| T13 | Сверка всех досок, мелочи фокуса (`focusSection`, `defaultFocus`), VoiceOver. | Сверка дизайнером. | Скриншоты 1920×1080. |

---

## 7. Тестирование

- **Симулятор:** Apple TV 4K (3rd generation), tvOS 26+ (в Xcode сейчас SDK tvOS 27.2; deployment target 26.0).
- **Сборка:** `timeout 900 xcodebuild build -scheme KinoPubAppleClient -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)'`.
- **UI-тесты** (`KinoPubTVUITests`):
  - Пульт: `XCUIRemote.shared.press(.up/.down/.left/.right/.select/.menu/.playPause)`, долгое нажатие — `press(.select, forDuration: 1)`.
  - Проверка фокуса: `XCUIElement.hasFocus` по `accessibilityIdentifier`, поиск элемента в фокусе — предикатом `hasFocus == true`. Ждать фокус через `XCTNSPredicateExpectation(hasFocus == true)`, не `sleep`.
  - Данные: `-seedFixtures YES -readOnlyAccount YES`. Тесты только читают: не отмечают просмотренное, не меняют закладки, не выходят из аккаунта.
  - Смоук-набор: вкладки; Главная → тайтл → серия → плеер открылся (`AVPlayerViewController` существует) → `.menu` закрывает и позиция сохранилась (на фикстуре); поиск `typeText`; фильтр.
  - Скриншоты `XCUIScreen.main.screenshot()` 1920×1080 сверять с досками.
- **Ворота** (память проекта):
  - `timeout` на каждый прогон;
  - проверять `Executed N>0`;
  - при падении — скриншот;
  - тесты Mac и iOS не менять.
- **Unit:** `TopShelfSnapshot`, разбор deep link, модель пунктов транспорт-бара в пакетах (`swift test`).
- **Вручную** (один раз, на реальном аккаунте): активация, Top Shelf, Siri «что он сказал?», AirPods и аудиодорожки.

---

## 8. Вопросы пользователю

1. **Один вход на всю семью или свой у каждого профиля Apple TV** («Runs as Current User», токен на пользователя)? Предлагаю один вход в v1.
2. **Вкладки сверху (★) или боковая панель**, как в приложении TV?
3. **Понимает ли сайт kino.pub код в ссылке** (например `…/device?code=8K3QXT`)? Если да, QR подставит код сам.
