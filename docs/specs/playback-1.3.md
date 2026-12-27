# Воспроизведение 1.3: озвучка по студии и настройки устройства kino.pub

Статус: дизайн. Все платформы, правила `CLAUDE.md` в силе. Визуальная часть Apple TV, в том числе инфо-вкладка
плеера, описана в `docs/specs/tvos-1.3.md`. Общий с ней файл `TVPlayerSlots.swift`: здесь меняются только
`transportBarCustomMenuItems` и display criteria.

---

## A. Озвучка и субтитры: память по студии

### Как сейчас
- Память `MediaSelectionChoice(language, name: displayName)` на `titleId` (`player.mediaSelection.<id>`).
  `displayName` содержит только язык, поэтому из пяти русских дорожек выбирается первая.
- Имена `AudioVoice` нигде не видны. Звук только в кнопке AVKit (`settingsMenu`) и в системном меню TV.
  `observeItem()` не сбрасывает `audibleGroup`/`audioNames` при смене эпизода.

### Карта переиспользования
| Пакет / файл | Что меняется | Платформы |
|---|---|---|
| `KinoPubBackend/Models/AudioTrackLabel.swift` | `AudioTrackDescriptor`: добавить `authorId`, `typeId`, `typeShortTitle`; `Codable`. `match`: при равном числе позиция берётся из массива, отсортированного по `index` | все |
| `KinoPubUI/Player/PlayerPreferences.swift` | `MediaSelectionChoice`/`Candidate` + `studio`, `studioId`, `kind`, `kindId`; новый порядок в matcher | все |
| `KinoPubPlayer/PlayerTransportMenu.swift` | из PR #2: `PlayerAudioTrack`, группа `.audio`, `PlayerMenuSection.language`, `PlayerMenuAction.audio(Int)`, `PlayerMenuTitle.audio/.audioTrack` | все (данные) |
| `Features/Player/AudioVoice.swift` | `candidate`, `choice`, `tracks(_:) -> [PlayerAudioTrack]` (из PR #2) | все |
| `Features/Player/PlayerManager.swift` | `audioVoices`, `appliedAudio`, `appliedSubtitle`; сброс групп в `observeItem()` | все |
| `Features/Player/PlayerManager+MediaSelection.swift` | restore через `AudioVoice.candidate`; запись по правилам ниже | все |
| `Features/Player/PlayerManager+Settings.swift` | `audioOptions: [PlayerAudioTrack]`; запись памяти в `selectAudio` | все |
| `Features/Player/PlayerView.swift` (`settingsMenu`) | подменю «Озвучка» из тех же `PlayerMenuGroup` | iOS, iPad, Mac |
| `Features/tvOS/TVPlayerSlots.swift` | группа `.audio` как `UIMenu`, языки как inline-секции | TV |
| `Features/Downloads/Models/DownloadMeta.swift` | `audioTracks: [AudioTrackDescriptor]? = nil` | iOS, iPad, Mac |
| `Features/MediaItem/Download/EpisodesDownloadSheet.swift` | сохраняет дескрипторы выбранных дорожек в `DownloadMeta` | iOS, iPad, Mac |

Из PR #2 **не берём** переименование субтитров в «rus 2» (сломает уже запомненные субтитры), `OwnMenusAsset` и
`SubtitleSurvey`.

### Данные kino.pub и сопоставление index → option
- `audios[].index` начинается с 1 и идёт в порядке `#EXT-X-MEDIA TYPE=AUDIO` мастер-плейлиста. У оригинальной
  дорожки `lang` пустой. Настоящее имя складывается из `author.title` (студия) и `type.title`/`type.short_title`
  (DUB/MVO/DVO…).
- В источниках расходятся: в комментарии `AudioVoice` NAME выглядит как «02. Многоголосый (RUS)», в описании задачи
  в NAME только код языка. Поддерживаем оба варианта, порядок уровней такой:
  1. ведущий номер в имени (`^\d+\.`) равен `index`;
  2. число опций равно числу `audios`: опция `i` соответствует `audios.sorted(by: index)[i]`;
  3. иначе дескриптора нет (`nil`).
- Офлайн в манифесте только скачанные дорожки, поэтому числа не совпадают. Остаются уровень 1 или
  `DownloadMeta.audioTracks`: дескрипторы сохраняются вместе с именами, а сопоставление идёт по имени из
  `HLSDownloadSelection.audioNames`. `titleId` офлайн равен `meta.id` (`watchMetadata(of:)`); проверить тестом, что
  он совпадает с онлайн-id сериала.

### Модель памяти
```swift
public struct MediaSelectionChoice: Codable, Equatable, Sendable {
  var language: String?
  var name: String?       // 1.2: displayName («Русский»); теперь имя из стрима
  var isOff: Bool
  var studio: String?; var studioId: Int?   // author
  var kind: String?;   var kindId: Int?     // type
}
```
**Миграция без кода.** Синтезированный `Codable` читает отсутствующие optional-поля как `nil`. Старое
`name` («Русский») либо ни с чем не совпадает, либо совпадает с несколькими дорожками. Тогда по правилу
уникальности ниже срабатывает уровень 7, и выбирается первая дорожка языка, как сейчас. При первом явном выборе
запись переписывается в новом формате, при загрузке не переписывается. Нужен юнит-тест на JSON версии 1.2.

### Matcher (`MediaSelectionMatcher.bestMatch`)
Студия и вид сравниваются по id, если id есть с обеих сторон, иначе по нормализованному названию. Везде, кроме
уровня 5, требуется совпадение языка.
1. студия + вид + имя (стерео и 5.1 одной студии различаются по имени);
2. студия + вид;
3. студия;
4. имя + язык;
5. имя без языка;
   уровни 4 и 5 срабатывают, только если имя указывает ровно на одного кандидата. Если NAME содержит только язык,
   все дорожки называются одинаково, и без этого правила уровень 6 был бы недостижим;
6. вид + язык (студия пропала, «многоголосый» остался);
7. язык, кроме forced-дорожек;
8. `nil`: остаётся то, что выбрал стрим.

### Когда пишем память
- **Наше меню** (iOS/Mac `settingsMenu`, TV `TVPlayerSlots.perform(.audio)`): `selectAudio(_:)` сразу пишет
  `audioVoices[i].choice` и выставляет `appliedAudio`.
- **Системное меню AVKit**: через `mediaSelectionDidChangeNotification`, только если опция ≠
  `appliedAudio`/`appliedSubtitle`. Это защита из PR #2: «fallback не перезаписывает память». В эпизоде без нужной
  студии восстановится, скажем, язык, `applied` станет равен этому fallback, и он в память не попадёт.
- Уведомление приходит и при автоматических сменах (forced-субтитры после смены звука), поэтому пишем только ту
  группу, где опция отличается от `applied*`.
- Офлайн без дескриптора (старые загрузки) **не пишем** звук, если в текущей записи уже есть студия: иначе
  офлайн-выбор сотрёт «богатую» запись.
- Субтитры: в API у них нет автора (`Subtitle`: `lang`, `shift`, `embed`, `url`). Матчинг остаётся прежним
  (`displayName` + язык), добавляется только защита `appliedSubtitle`.

### UI
**iOS / iPad / Mac.** В `settingsMenu` после «Качество» появляется `Menu` «Озвучка» из группы `.audio`
`PlayerTransportMenu`: секции по языкам, внутри `Picker(.inline)`; показывается при `audioOptions.count > 1`.
Субтитры остаются в кнопке AVKit, потому что наши имена совпали бы с системными.

**Apple TV.** В `PlayerMenuInput` добавляются `audioTracks`/`selectedAudio`, в `TVPlayerSlots.menu` группа
`.audio` (символ `waveform`), языки как `UIMenu(options: .displayInline)`. Системные меню «Аудио»/«Субтитры»
**оставляем**. Спрятать их можно только переписыванием манифеста (`OwnMenusAsset`/resource loader), а это ломает
AirPlay, `LocalHLSServer`, офлайн и замедляет старт.

**Принятый риск:** на всех платформах рядом с нашим меню остаётся системное, где только «Русский ×5». Выбор в любом
из них запоминается.

| Идентификатор | Что |
|---|---|
| `player.settings.audio` | подменю «Озвучка» |
| `player.settings.audio.<index>` | пункт дорожки |
| `player.audio` (TV) | `UIMenu`, identifier |

| Ключ | ru | en |
|---|---|---|
| `Player_Settings_Audio` (есть) | Озвучка | Audio |
| `Player_Settings_Audio_Original` (новый, рядом) | Оригинал | Original |

`Player_Settings_Audio_Original` нужен для дорожки с пустым `lang` и без студии.

### Риски
- TV: переприсвоение `transportBarCustomMenuItems` закрывает открытое меню. В `PlayerMenuInput` только названия и
  выбор; поздний restore может закрыть меню под пальцем. Inline-секции в панели tvOS 26 проверить на устройстве.
- С фичей B: при `mixedPlaylist=1`/HEVC аудио может дублироваться по группам кодеков. Тогда число опций ≠ числу
  `audios`, и уровень 2 не сработает. Шаг B4 не включаем, пока A не проверена на настоящем 4K-манифесте.

### Тесты
- **Юнит:** `PlayerPreferencesTests`: 8 уровней matcher, id важнее названия, JSON 1.2 → первая русская,
  `MediaSelectionWritePolicy.shouldRemember(selected:applied:hasDescriptor:stored:)` (fallback не пишется).
  `AudioTrackLabel`: имена с номером и без, `audios` не по порядку `index`, офлайн-подмножество.
  `PlayerTransportMenuTests`: секции языков, при одном языке без секций.
- **UI** (только чтение): iPad → iPhone → Mac: `player.settings` → `player.settings.audio`, дорожек > 1, галочка
  после выбора. TV: Down → «Озвучка».

### Коммиты
1. `AudioTrackDescriptor` (id, Codable, сортировка) и тесты.
2. `MediaSelectionChoice`/matcher, тест миграции.
3. `PlayerManager`: сброс групп, `audioVoices`, `applied*`, политика записи.
4. `PlayerTransportMenu` (группа `.audio`) и тесты.
5. iOS/Mac `settingsMenu`, строки, UI-тест.
6. TV `TVPlayerSlots`, UI-тест.
7. `DownloadMeta.audioTracks`.

---

## B. Настройки устройства kino.pub (4K / HEVC / HDR)

### API
Сверено с `aqualhume/kinopub-api` `api/v1/device.md`, `references.md` и `deetan/denopub` (`docs/kinopub-api.md`,
`DeviceRegistration.kt`). Пути относительно `kino.watch/api`. Утверждение «без настроек сервер отдаёт только H.264
1080p» есть в комментарии denopub, но не проверено.

| Запрос | Тело | Ответ |
|---|---|---|
| `GET /v1/device/info` | — | `{device:{id,title,hardware,software,settings}}`; по filmax бывает 500 |
| `GET /v1/device` | — | `{devices:[…]}`, fallback |
| `GET /v1/device/{id}/settings` | — | `{settings:{key:{label,value,type}}}` |
| `POST /v1/device/{id}/settings` | form: `supportSsl, supportHevc, supportHdr, support4k, mixedPlaylist` (1/0), `streamingType`, `serverLocation` (id) | `{status}` |
| `POST /v1/device/notify` | form: `title, hardware, software` | `{status}` |
| `GET /v1/references/streaming-type` | — | `{items:[{id,code,name}]}` |
| `GET /v1/references/server-location` | — | `{items:[{id,location,name}]}` |
| `POST /v1/device/unlink` | — | не используем в 1.3 |

- `value` бывает Bool, Int или String «1». У `type:"list"` это массив `{id,label,selected}`. Декодер лояльный, на
  основе `LossyDecoding.swift`.
- В POST отправляем **все** поля. `serverLocation` и `streamingType` берём из текущего `selected`, по умолчанию их не
  подставляем никогда, иначе можно переселить пользователя на другой сервер. Если выбранного значения нет, POST не
  делаем.

### Карта переиспользования
| Где | Что |
|---|---|
| `KinoPubBackend/Models/Device.swift` | `Device`, `DeviceSettings`, `DeviceSettingValue` (`.flag(Bool)`, `.list([DeviceSettingOption])`), `StreamingType`, `ServerLocation` |
| `KinoPubBackend/Requests/DeviceRequests.swift` | `DeviceInfoRequest`, `DeviceListRequest`, `DeviceSettingsRequest`, `SaveDeviceSettingsRequest` и `DeviceNotifyRequest` (POST, `sendsFormBody = true`), `StreamingTypesRequest` |
| `KinoPubBackend/Services/DeviceService(+Impl).swift` | протокол; `init(apiClient:isWriteBlocked:)` как у `UserActionsServiceImpl`; GET через `RequestPriority.runInBackground` |
| `KinoPubBackend/Playback/DeviceSettingsPlan.swift` | чистая логика: `DeviceCapabilities` + текущие настройки + `lastWritten` → форма или `nil` |
| `KinoPubAppleClient/Services/Device/DeviceCapabilityProbe.swift` | VideoToolbox/AVFoundation/экран; `#if` допустим (это сервис, не экран) |
| `KinoPubAppleClient/Services/Device/DeviceSync.swift` | порядок вызовов, троттлинг, Journal |
| `AppContext.swift` | `deviceService`; DEBUG `FixtureDeviceService` по флагу `-deviceFixture YES` |
| `AuthState.swift` | после перехода в `.authorized` запускает `DeviceSync.run()` в фоне |
| `Features/Profile/ProfileView.swift` + `ProfileModel.swift` | `SettingsGroup("Profile_Section_Device")`, общий для всех платформ |
| `Features/Player/PlayerManager+Journal.swift` | лог вариантов мастер-плейлиста |
| `Features/tvOS/TVAVPlayerView.swift` | display criteria |

### Возможности устройства → настройки
| | HEVC | HDR | 4K |
|---|---|---|---|
| Источник | `VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)` | `AVPlayer.eligibleForHDRPlayback` | см. ниже |
| Apple TV 4K | да | зависит от телевизора | да: `hw.machine` ≠ `AppleTV5,3` (HD); учитывать ли телевизор, см. вопрос 2 (проверить на устройстве) |
| Apple TV HD | нет | нет | нет |
| iPhone / iPad | да | да на HDR-экранах | **нет** по умолчанию (экран меньше 4K, трафик, размер загрузок) |
| Mac | Apple Silicon да, Intel по проверке | по проверке | да, если какой-то `NSScreen` ≥ 3840 px в backing-пикселях |

`supportHdr` включаем только вместе с HEVC. `mixedPlaylist` и `streamingType` не трогаем (открытый вопрос 4).
`supportSsl` оставляем как есть.

**Чтобы не спорить с кабинетом.** В UserDefaults лежит `device.settings.lastWritten`, и туда попадают значения из
**подтверждающего GET**, а не из отправленной формы. Если сервер проигнорировал флаг (например, `support4k` без
Pro), расхождение пишется в Journal, и в следующий раз это не примут за правку пользователя. Если значение на
сервере отличается от `lastWritten`, его поменял пользователь на сайте, и мы его не трогаем. Пишем, только когда
изменились наши вычисленные возможности.

### Поток данных
1. Триггеры: переход в `.authorized` (после входа и при запуске с токеном). Троттлинг 24 ч или смена отпечатка
   (версия приложения, ОС, возможности).
2. `notify` отправляем только после входа и при смене версии приложения или ОС, иначе перетрём имя, которое
   пользователь задал в кабинете. Поля: title «KinoPub · iPhone / iPad / Apple TV / Mac»; hardware = `hw.machine`
   (Mac: `hw.model`), например «AppleTV14,1»; software «tvOS 26.2 · KinoPub 1.3 (build)». Имя устройства пользователя
   не отправляем.
3. Сначала `GET info`; при ошибке `GET /v1/device` и выбор по `title`+`hardware`, самый свежий `last_seen`. Затем
   `GET settings`.
4. `DeviceSettingsPlan` → POST, потом повторный GET для подтверждения.
5. Journal (`"device"`): `id`, флаги на сервере, возможности, план. Только через `Redactor`, без токена и URL с
   токеном.

**Ошибки.** 404/500/таймаут: строка в Journal и ждём следующего окна; POST без ретраев. Вход, профиль и плеер от
результата не зависят. `APIClient.send` пишет каждую попытку в `ServerHealth` (фоновый бюджет = 1 ретрай, 3 сбоя =
«болен» на 45 с, фоновые загрузки встают). Один 500 от `info` плюс fallback дают 4 сбоя, поэтому в B1 **обязателен**
флаг `Endpoint.isAdvisory`: без ретраев и без записи в health. `serverBusy` означает пропуск.
`-readOnlyAccount YES`: оба POST no-op через `isWriteBlocked` (`FaultyURLSession` пропускает POST на сервер, защищает
только guard). Keychain без `Synchronizable`: у каждого устройства свой токен и своя запись в кабинете.

### UI: Профиль → «Устройство»
Отдельный `SettingsGroup` после «Просмотр». Строки только для чтения:

| Идентификатор | Ключ | ru | en |
|---|---|---|---|
| `profile.device` | `Profile_Section_Device` | Устройство | Device |
| `profile.device.model` | `Profile_Device_Model` | Модель | Model |
| `profile.device.codecs` | `Profile_Device_Codecs` | Кодеки | Codecs |
| `profile.device.uhd` | `Profile_Device_4K` | 4K | 4K |
| `profile.device.hdr` | `Profile_Device_HDR` | HDR | HDR |
| `profile.device.state` | `Profile_Device_Unavailable` | Сервер не ответил | Server didn't answer |
| — | `Profile_Device_Footer` | Что сервер присылает на это устройство. Меняется в кабинете kino.watch. | What the server sends to this device. Change it in your kino.watch account. |

«Вкл»/«Выкл» берём из `Player_Settings_On/Off`, кодеки как «H.264 · HEVC». Если устройство умеет больше, чем
включено на сервере, появляется подпись `Profile_Device_Capable` («Устройство умеет» / «Supported»). Раскладку на
TV задаёт tvos-1.3 (строки-платтеры).

### Проверка на устройстве
- На `readyToPlay` пишем в Journal `asset.load(.variants)`: `videoAttributes.codecTypes` (`hvc1`/`dvh1`/`avc1`),
  `presentationSize`, `videoRange` (PQ/HLG), `peakBitRate`. Так видно, что 2160/HEVC есть в мастере, а не только
  выбраны.
- `AVPlayerItemAccessLog.indicatedBitrate`, `item.presentationSize`; в `files` должны появиться `2160p` / `h265`.
- Известный 4K-тайтл (`quality=4` / жанр `4k`): files и варианты до записи и после; Apple TV 4K + HDR-телевизор,
  Mac с 5K.
- Риски: `FileInfo.resolution` = `Int(quality.dropLast())`, «4K» даст 0. `BestVideoQualityFinder` и ABR общего
  hls4-мастера возьмут 2160p на телефоне, поэтому на iPhone 4K выключен. `HLSPlanner` проверить на HEVC/fMP4 и
  смешанном мастере.

### Display criteria (TV)
`appliesPreferredDisplayCriteriaAutomatically = true` в `TVAVPlayerView` только для тайтлов (`manager != nil`), не
для live-каналов: при переключении каналов экран гас бы. Проверка: HDR-тайтл включает HDR на телевизоре.

### Тесты
- **Юнит:** `RequestBuilder` даёт метод, путь, `Content-Type` и отсортированное тело `support4k=1&supportHdr=0&…`.
  Декодирование `value` Bool/Int/String/list. Таблица `DeviceSettingsPlan`: возможности × сервер × `lastWritten`,
  включая «выключил на сайте» и «нет выбранного `serverLocation`» (→ `nil`). Fallback по списку устройств.
  `isWriteBlocked` блокирует оба POST (`WriteGuardTests`).
- **UI** (`-readOnlyAccount YES -deviceFixture YES`): в профиле есть `profile.device`, строки со значениями
  фикстуры. `-simulateHTTPStatus 500`: `profile.device.state`, при этом плеер открывается. Порядок: iPad → iPhone →
  Mac → TV.

### Коммиты
1. B1. Модели и запросы, юнит-тесты (без вызовов).
2. B2. `DeviceService` (только GET), `DeviceCapabilityProbe`, `DeviceSync` в режиме диагностики: Journal. Лог
   вариантов в плеере.
3. B3. Профиль «Устройство», фикстура, строки, UI-тесты. Владелец смотрит Journal с реальных устройств.
4. B4. `notify` и POST settings за `DeviceSettingsPlan` (только после проверки A на 4K-манифесте).
5. B5. Display criteria на TV.

---

## Открытые вопросы
1. Какое `NAME` на самом деле в `#EXT-X-MEDIA` hls4 (с номером «02. …» или только язык) и дублируется ли аудио при
   `mixedPlaylist`? Логируем один раз в B2, решаем по логу.
2. Писать только «вверх» (включать возможности) или и «вниз» (выключать 4K на Apple TV, подключённом к 1080p
   телевизору)?
3. 4K на iPhone/iPad: выключено всегда или включать при AirPlay или по переключателю?
4. Трогать ли `streamingType`/`mixedPlaylist` (denopub ставит hls4 + 1), учитывая, что мы и так играем `url.hls4`?

## Решения по открытым вопросам (28.12.2026)

1. Имена дорожек в hls4 и дубли при `mixedPlaylist` — выясняет шаг диагностики на настоящем устройстве; запись настроек ждёт этой проверки.
2. Запись только включает возможности (никогда не выключает то, что пользователь включил в аккаунте).
3. 4K на iPhone/iPad всегда выключен (не запрашиваем).
4. `streamingType`/`mixedPlaylist` не трогаем: отправляем текущие значения из аккаунта.
