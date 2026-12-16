# leoru/kinopub-apple-client: issues и PR (на 2026-12-16)

Всего 66 записей (Issues + PR), вся история на одной странице API. Состояние: open/closed. Статус для нашего форка: ✅ сделано, ◐ частично, ❌ нет.

## Pull requests
| # | Название | Состояние | Суть | Форк |
|---|---|---|---|---|
| 66 | Fix the player's silent hangs and track menus, add tvOS Up Next | closed | Дубли аудиодорожек в HLS (8-9 «Русский») схлопываются по списку API, watchdog 25 с против вечного спиннера, системные субтитры на tvOS, Up Next | ◐ плеер на AVKit; дубли дорожек и watchdog стоит сверить |
| 65 | Remove dead MediaItemFieldsCard and ContentItemRatingView | closed | Чистка мёртвого кода | не нужно |
| 64 | Remove skeleton loaders, redesign Home/Saved around focus | closed | tvOS-редизайн: без SkeletonUI, focus-превью, системные цвета | ✅ (скелетоны убраны) / tvOS ❌ |
| 62 | Fix bookmarks response decoding... | closed | `/v1/bookmarks` отдаёт `count` числом или строкой, сохранение исходной ошибки декодирования | ❌ проверить в Bookmark |
| 61 | то же, дубль PR 62 | closed | то же | см. 62 |
| 59 | Fix deprecated Language code | closed | Фикс сборки: languageCode | не нужно |
| 58 | Multi language available | closed | Выбор языка приложения в профиле | ◐ RU+EN есть; переключателя в приложении нет |
| 57 | BackButton Position fix for iPad | closed | Кнопка «назад» перекрывала AirDrop на iPad | ✅ (новая навигация) |
| 56 | BackButton Fix for iPad | closed | то же | ✅ |

## Issues
| # | Название | Состояние | Суть | Форк |
|---|---|---|---|---|
| 63 | Make realese | open | Релиз с установщиком для Mac на Intel | ❌ |
| 60 | macOS Crashes | open | macOS: частые падения на старте и при Play (EXC_BAD_ACCESS в vpb_encode.c) | ❌ macOS в плане |
| 55 | Handling of paused downloads between app start-ups | open | Продолжение приостановленных загрузок после перезапуска | ◐ проверить |
| 54 | Implement not completed watches | open | Недосмотренные | ✅ «Продолжить просмотр» |
| 53 | Implement watched/unwatched action | open | Ручная отметка просмотрено/нет | ◐ отметки в сериях есть; ручное действие проверить |
| 52 | Series episode downloading | open | Загрузка серий сериала | ✅ |
| 51 | Fix placeholder blinking | closed | Мигание плейсхолдеров | ✅ |
| 50 | Refactor button styles | open | Рефакторинг стилей кнопок | не нужно |
| 49 | Placeholder for downloads | closed | Пустое состояние загрузок | ✅ |
| 48 | Always on top option for macOS | closed | macOS: окно поверх всех | macOS ❌ |
| 47 | Fix macOS icon | closed | Иконка macOS | macOS ❌ |
| 46 | Implement App version | closed | Версия приложения | ✅ |
| 45 | Downloading options | closed | Выбор параметров загрузки | ✅ (качество, дорожка, Wi-Fi) |
| 44 | Opening of IMDB and KP pages | open | Ссылки на страницы IMDb/Кинопоиска | ◐ рейтинги есть; ссылки проверить |
| 43 | Implement "continue watching" | open | Продолжить просмотр | ✅ |
| 42 | Progress button is not updated | closed | Кнопка прогресса не обновлялась | ✅ |
| 41 | Base video quality to play | closed | Базовое качество | ✅ |
| 40 | Fix movie time calculation | closed | Расчёт времени фильма | ✅ |
| 39 | History page | open | История | ✅ |
| 38 | Present player only in landscape | closed | Плеер только в ландшафте | ✅ |
| 37 | Update localization | closed | Локализация | ✅ |
| 36 | Trailer opening | closed | Трейлер | ✅ |
| 35 | Search empty state | closed | Пустой поиск | ✅ |
| 34 | Add to watch list button | open | Кнопка «смотреть позже» | ✅ закладки |
| 33 | Add to favorite button | open | Избранное | ✅ закладки |
| 32 | Seasons view | open | Сезоны | ✅ |
| 31 | Similar videos | open | Похожие на странице тайтла | ❌ (есть рекомендации на Home, похожих на тайтле нет) |
| 30 | Code documentation | closed | Документация кода | n/a |
| 29 | Correct README | closed | README | ✅ |
| 28 | Documentation for packages | closed | Документация пакетов | n/a |
| 27 | Unit tests for all packages | open | Тесты пакетов | ◐ есть swift test в пакетах |
| 26 | Unit tests for all services | open | Тесты сервисов | ◐ |
| 25 | NavigationLink with correct style | closed | Стиль ссылок | ✅ |
| 24 | Hide nav bar on player | closed | Скрыть бар в плеере | ✅ |
| 23 | Placeholders for media grid | closed | Плейсхолдеры сетки | ✅ |
| 22 | Error handling | closed | Обработка ошибок | ✅ |
| 21 | Pull to refresh | closed | Обновление свайпом | ✅ |
| 20 | Item page data loading | closed | Загрузка страницы тайтла | ✅ |
| 19 | iPad grid | closed | Сетка iPad | ✅ |
| 18 | DI issue for shared app context | closed | DI | ✅ |
| 17 | Publish to TestFlight | closed | TestFlight | n/a |
| 16 | Dark theme updates | closed | Тёмная тема | ✅ |
| 15 | Adapt for macOS | closed | Сайдбар, настройки, fullscreen, загрузки, пагинация | macOS ❌ |
| 14 | Adapt for iPad | closed | Адаптация iPad | ✅ |
| 13 | Fix media items layout | closed | Вёрстка | ✅ |
| 12 | Refresh token on start-up | closed | Обновление токена | ✅ |
| 11 | Search page | closed | Поиск | ✅ |
| 10 | Filter page | open | Фильтры | ✅ |
| 9 | Settings page | closed | Настройки | ✅ |
| 8 | Downloads page | closed | Загрузки | ✅ |
| 7 | Video downloading | closed | Загрузка видео | ✅ |
| 6 | Bookmarks page | closed | Закладки | ✅ |
| 5 | Player | closed | Плеер | ✅ |
| 4 | Navigation stack | closed | Навигация | ✅ |
| 3 | Auth state | closed | Авторизация | ✅ |
| 2 | Media Item page | closed | Страница тайтла | ✅ |
| 1 | Navigation state | closed | Состояние навигации | ✅ |

Замечание: внешних пользовательских багов и фич-реквестов почти нет. Активность исходит от автора и PR 56-66 (tvOS, i18n, decoding). Реальные сигналы: #60 (macOS падения), #63 (Mac Intel релиз), #62 (decoding закладок), #66 (дубли аудиодорожек и зависания плеера), #58 (выбор языка).

## Бэклог идей, которых нет в форке
| Идея | Источник | Приоритет | Усилие |
|---|---|---|---|
| Устойчивое декодирование `count` у закладок (число или строка), сохранять исходную ошибку декодера в логах | #61/#62 | высокий | S (час) |
| Схлопывание дублей аудиодорожек HLS и подписи студия/канал из списка API; watchdog 25 с на подготовку плеера (сверить, что у нас нет бесконечного спиннера) | #66 | высокий | M |
| macOS-версия: стабильность на старте и Play, сайдбар, окно поверх всех, иконка, fullscreen, загрузки, пагинация | #60, #15, #47, #48 | средний (в плане) | L |
| Релиз macOS с установщиком (dmg/notarization), включая Intel (universal) | #63 | низкий | M |
| tvOS: focus-первый Home, превью в фокусе, Up Next, системные субтитры, системные цвета | #64, #66 | средний (в плане) | L |
| Блок «Похожие» на странице тайтла | #31 | средний | S-M |
| Ручное действие «Отметить просмотренным/непросмотренным» (тайтл, сезон, серия) | #53 | средний | S-M |
| Ссылки «Открыть на Кинопоиске/IMDb» из страницы тайтла | #44 | низкий | S |
| Возобновление приостановленных загрузок между запусками (проверить, что переживает kill) | #55 | средний | M |
| Переключатель языка приложения (Профиль), добавление языков | #58 | низкий | S (системный Settings > App language достаточно) |
| Двойные субтитры (в коде tvOS-флаг `tvOSSidecarSubtitles`) | #66 | низкий | L |
| Доводка тестов сервисов/пакетов | #26, #27 | низкий | M |
