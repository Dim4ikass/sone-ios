# Карта проекта

Вход: `Sone/App/SoneApp.swift` → `AppContainer` (создаёт и связывает все сервисы) → `RootView` (слои: вкладки, меню, экраны меню, плеер).
Сервисы — `ObservableObject` на главном акторе, экраны получают их через `@EnvironmentObject` и друг о друге не знают.
Звук треков (`AVAudioEngine`, не `AVPlayer`): `AudioEngineManager` → `AudioSourceLoader` → файл или `AudioStreamCache` → `Voice` на `PlaybackDeck` в `AudioGraph`.
Живое радио: `LiveRadioPlayer` на `AVPlayer`, мимо `AudioGraph`. Одновременно звучит только один из двух плееров.

## Сквозные проверки интерфейса

- `scripts/check_edges.py` независимо проверяет прокрутку, края экрана, отсутствие второй рамки у плиток и правила поворота. `LayoutTests/TabScrollTests.swift` проверяет перемещение заголовка, аватара и карточек в окне приложения с помощью XCTest.
- `Core/Theme/DesignPreferences.swift` хранит настройки темы. `Features/Settings/GalleryCarousel.swift` и `DesignBackdrop.swift` показывают выбранную тему и её фон.
- `SharedUI/MixTrackActions.swift` объясняет рекомендацию в меню трека и открывает поиск других версий. `Core/Recommendations/TasteFeedback.swift` хранит локальные оценки отдельно для каждого профиля.
- `App/PlayerOrientation.swift` разрешает поворот только в полностью открытом основном плеере без дополнительных панелей. В остальных случаях приложение запрашивает портретную ориентацию.

## Слои
Исходники лежат в `Sone/`: `App`, `Features`, `SharedUI`, `Core`. Все файлы и имена того, что в них доступно, — в `docs/AI_INDEX.md`.
Это папки одного модуля, компилятор границы не проверяет. Тип навигации `AppRoute` из `App/AppRouter`
используют все слои; `Core` от верхних слоёв не зависит. `Sone/Wallpapers` и `Sone/Assets.xcassets` — картинки.

## Проверка на Windows
`powershell -File scripts/typecheck.ps1` проверяет обе ветки компилятора (с API iOS 26 и без), ключи и плейсхолдеры
RU/DE/EN, `project.yml`, обои и миграции, затем обновляет `docs/AI_INDEX.md` (`scripts/gen_index.py`). С `-Quick` быстрее, но находит меньше. Код выхода 0 — ошибок и предупреждений нет.
- С `-Tests` скрипт вместо этого собирает приложение с заглушками в программу для Windows и запускает `scripts/tests.swift`, `tests_core.swift`, `tests_interface.swift`, `tests_performance.swift`, `tests_recommendations.swift` и `tests_sync*.swift`:
  коллажи жанровых миксов, файлы Exportify, импорт длинных списков, плитки главной, очередь после перезапуска, расчёт статистики; лимиты и повторы запросов, починка ссылок, план автокэша, лог, тайминги переходов; история и фильтры поиска, поиск внутри списков, пороги свайпов; серии пропусков, шторка плеера, память картинок. Экран и звук в тестах не участвуют.
  Синхронизация проверяется на настоящей SQLite (`sqlite3.dll` из Python, только временные базы): заглушка `SQLite3.swift` включает её по `SONE_SQLITE`.
  `tests_sync_cloud.swift` — сервер в памяти и устройства, `tests_sync_merge.swift` — слияние, `tests_sync.swift` — ссылка, пачки, отказы, расписание, токен
  `tests_import_queue.swift` проверяет очередь импорта на изолированных данных. `tests_studio.swift` проверяет и сохранение порядка плейлистов по отдельности.
  `tests_import_catalog.swift` проверяет отказы источников, повтор незавершённых поисков и совпадения исполнителей без сети.
  Рядом идёт `scripts/test_database.py`: база из настоящих миграций, WAL, все `SELECT` из кода и планы частых запросов. Новый частый запрос дописать в его `FREQUENT`
- Swift 6.4.4 распакован в `%TEMP%`, путь записан в начале скрипта. Другое место задаёт `SONE_SWIFT_HOME`.
- Заглушки фреймворков Apple: `%LOCALAPPDATA%\sone-ios-dev\stubs`, `mods` внутри пересобирается сам.

## App — запуск, навигация и слои главного окна
- `SoneApp` — вход; `AppContainer` — сервисы и связи между ними
- `AppContainer+Launch` — порядок запуска: сначала сохранённое на устройстве, через 1,5 с после первого экрана — сверка файлов, синхронизация, миксы, новинки, автокэш, чистка обложек.
  Новую вторичную работу добавлять туда, а не в `RootView`: он сервисы не наблюдает
- `AppContainer+Radio` — радио и треки: кто кого останавливает, экран блокировки и цвета станции; связи режима вождения
- `AppContainer+Feedback` — избранное и исключение трека из рекомендаций через MediaPlayer. В `Controls/` находятся общие `FeedbackIntents`, расширение WidgetKit `SoneControls`, его Info.plist и переводы Strings для кнопок в Пункте управления и на экране блокировки.
- `AppContainer+Background` — связи починки ссылок (и её сообщения) и автокэша
- `ImportExecution` регистрирует фоновые задачи при запуске. Импорт по действию пользователя на iOS 26 запрашивает `BGContinuedProcessingTask`.
  Для сохранения контрольной точки есть короткое системное время, для возобновления — `BGProcessingTask`, возврат в приложение и восстановление связи. Время фонового запуска определяет iOS.
- `ImportActivity` связывает публичные счётчики с уведомлением о завершении и с `Controls/ImportWidget` для экрана блокировки и Dynamic Island.
  Продолженная задача iOS 26 выводит системную Live Activity. Собственная используется при отсутствии этой задачи. Ссылка `sone://import` открывает управление импортом.
  `AudioFileImport` даёт копированию локальных аудиофайлов короткое фоновое время и отправляет число добавленных файлов при наличии разрешения. Временные URL провайдера документов не сохраняются.
- `AppContainer+Resume` — плеер после перезапуска: сохраняет очередь и место при паузе, смене трека, уходе в фон и каждые 10 с, восстанавливает на паузе
- `AppContainer+Sync` — связи синхронизации: что считать изменением, закреплённое и станции туда и обратно, продолжение с другого устройства, время в фоне
- `AppContainer+Reset` — полный сброс (сначала отключает синхронизацию, иначе удаления уйдут на сервер): порядок остановки и очистки; `DataResetService` — его состояние для настроек
- `AppRouter` — вкладки, `AppRoute`, экраны из меню, переходы; `RouteView` — экран для `AppRoute`
- `InterfaceChoice` хранит локальный выбор оболочки в UserDefaults под ключом `ui.shell.v1`. При первом запуске открывается обычная Sone. Studio доступна во всех сборках, последняя обычная тема сохраняется отдельно. `showsStudioPhoto` (`ui.studio.photo`) решает, лежит ли под Studio своё фото. Обои обычных тем Studio не показывает.
- `RootView` — порядок слоёв, снизу вверх:
  - `TabPages`, `TabPager` — вкладки рядом друг с другом, свайпы между ними и от левого края
  - `DrawerLayer` — меню профиля и затемнение; `MenuLayer` — экраны из меню поверх таб-бара
  - `PlayerLayer` (в `Features/Player`) — плеер; `CarModeLayer` (в `Features/CarMode`) — режим вождения; `ToastLayer` (в `SharedUI/Toast`) — всплывающие сообщения
- На экранах настроек мини-плеера нет, это решает `MenuLayer`

## Core — логика без экранов

### Core/Audio — воспроизведение
- `AudioEngineManager` — состояние, транспорт (play/pause/seek/skip); остальное в расширениях:
  - `SkipCoalescer` — каждый переход сразу открывает трек или использует уже готовый источник. На 240 мс откладываются только второстепенные запросы при серии пропусков. `LayoutTests/AudioSwitchTests.swift` проверяет быстрый возврат, паузу и перемотку во время загрузки.
    Всё, что при смене трека идёт на диск или в сеть, ждёт `waitForSkips()`
  - `+Queue` — переход по очереди, «следующим» и «в конец», перенос, удаление, очистка, повтор, перемешивание
  - `+Autoplay` — похожие треки в конец очереди (`findSimilar`), ожидание поиска на последнем треке
  - `+Loading` — открытие трека, буферизация и нехватка данных потока
  - `+Playback` — запуск и остановка голосов, конец трека, ошибки, громкость
  - `+Crossfade` — таймер, подготовка следующего трека на второй деке, стык без паузы и кроссфейд; `TransitionTiming` — его расчёты. `CrossfadeCurve` и `Features/Settings/CrossfadeCurvePicker` — локальный выбор кривой в начале перехода.
  - `SignalEnvelope` — RMS обоих каналов после лимитера, один общий tap для видимых `SeekBar`.
    Стык после потока возможен, когда декодер дошёл до конца. Обычная пауза сохраняет позицию и буферы звучащих дек, но отменяет будущий старт по часам устройства. Перемотка, пропуск и ошибка очищают расписание (`haltVoices`).
  - `+Recovery` — трек не открылся или оборвался: `recover` ищет замену (`LinkRepairer`), потом идёт дальше по очереди, не больше 3 пропусков подряд.
    Без интернета ничего не чинит и не пропускает
  - `+NowPlaying` — экран блокировки, история прослушивания, системные события
- `PlaybackFocus` — что строкам списков нужно знать о плеере; там же `PlayHistory` (`historyTask`), `ImportMeter`, `DownloadMeter` и ссылки `\.engine`, `\.libraryActions`.
  Часто меняющееся значение не публиковать в большом сервисе. Кто только отдаёт команды плееру, берёт `\.engine`, а не `@EnvironmentObject`
- `AudioGraph` — `AVAudioEngine`, две деки, эквалайзер; `Voice` — трек, который звучит на деке
  Порядок узлов: деки → микшер → `AVAudioUnitTimePitch` → `AVAudioUnitVarispeed` → эквалайзер → лимитер. Скорость меняет один из двух узлов
- `PlaybackPreferences` — скорость и тон, качество по Wi-Fi и мобильной сети, загрузки только по Wi-Fi (`UserDefaults`, в бэкап не входят);
  Autoplay при каждом запуске включён, переключатель в `QueueSheet` действует до закрытия приложения
- `LiveRadioPlayer` — прямые потоки: пауза рвёт соединение, обрыв — до 4 новых попыток
- `PlayableSource` — открытый файл или поток и `AudioSourceLoader`; `Track` — модель трека
- `StreamDecoder`, `GrowingFile` — воспроизведение ещё не докачанного файла; `AudioStreamCache` — кэш на диске,
  в имени файла стоит качество (`-saver`, `-standard`, `-max`); без сети играет любое сохранённое
- `AutoCacheService` — автокэш по Wi-Fi: настройки (`UserDefaults`, в бэкап не входят), одна загрузка за раз; `AutoCachePlan` — что загрузить следующим,
  до 90 % лимита кэша; `AudioStreamCache+Ahead` — сама загрузка, уступает потокам и не идёт без безлимитного Wi-Fi.
  Ею же `AudioEngineManager.cacheNext` заранее кладёт на диск следующий трек, пока играет текущий. `YouTube.warm()` получает анонимный ID и открывает соединение ещё до первого нажатия
- `OfflineStorage` — скачанные навсегда треки (`Application Support/OfflineTracks`) и их отметка в базе;
  всегда в лучшем качестве; `OfflineDownloadManager` — очередь загрузок, прогресс, ошибки и ожидание Wi-Fi (`mayLoad`)
- `PlaybackModels` — состояния, ошибки, `SourceInfo`; `PlaybackQueue` — порядок; `PlaybackMemory` — снимок для перезапуска: очередь в `Application Support/Playback`,
  секунда и станция в `UserDefaults`, в базу и бэкап не входит; `SmartShuffle` — умное перемешивание
- `AudioSessionController` — `AVAudioSession` и `BluetoothDevice`; `NowPlayingController` — системный плеер и кнопки наушников, `Broadcast` — станция вместо трека
- `SoundSettings`, `SoundStore` — эквалайзер, нормализация, кроссфейд; `LoudnessMeter` — поправка громкости до −14 dBFS RMS
  (от −12 до +6 дБ, пик не выше −0,5 dBFS), хранится в `tracks.loudness_gain_db`. Поток измеряется, когда докачан; `+Crossfade` ведёт
  громкость к поправке плавно. Другой уровень — новое `targetLevel`: `LibraryRepository` сам забудет старые поправки
- `StorageUsage` — размер загрузок, кэша аудио и обложек и очистка кэшей. Загрузки и файлы пользователя не очищает никогда
- `DeviceEqualizers` — своя кривая для каждого аудиовыхода (`UserDefaults`); общая остаётся в базе и действует, пока своей нет
- `SleepTimer` — таймер сна: любое число минут считает сам, «до конца трека» выполняет движок (`stopsAfterTrack`)
- `LibraryStore` — библиотека для интерфейса (импорт, избранное, сброс); `AudioImporter` — копирование файлов
- `LibraryRemoval` в `Core/Database/PlaylistRepository` хранит до отмены исходную позицию, время и идентификатор источника. Повторное добавление не заменяет свежие правки.
  - `+Playlists` — изменение плейлистов, их название, описание и обложка; `+Import` — импорт по ссылке, из CSV, ZIP и списком: сохраняет пачками, `cancelImport` оставляет сохранённое; `ImportReport` — итог; `+Covers` — фоновый поиск недостающих обложек
  - `+Folders` — папки и расчёт умных плейлистов; `+Duplicates` — `offer`: добавление с вопросом о дубликатах.
    Из интерфейса треки в существующий плейлист добавлять только через `offer`, а не через `add`
- `ListOrder` — сортировка и поиск внутри списков. `PlaylistOrders` хранит локальный выбор Classic и Studio по ID плейлиста. Ручная перестановка возвращает исходный порядок этого плейлиста.
- `ScreenAwake` отвечает за экран в режиме вождения. Импорт не мешает блокировке устройства.

### Core/Database — SQLite
- `SQLite` — обёртка, актор `LibraryDatabase` и миграции; `001.sql`…`007.sql` — миграции по порядку
- `LibraryRepository`, `PlaylistRepository`, `OnlineLibrary` — запросы; `LibraryCatalog` — альбомы и исполнители. `AlbumLikes` хранит явные отметки альбомов в settings.
- `PlaylistFolders` — папки; `PlaylistDuplicates` — та же запись или та же песня из другого источника (`SongPrint`)
- `PlaylistDetails` — описание (`settings`, ключ `playlist_note:<id>`) и путь своей обложки; `PlaylistCoverStore` — её файлы
  (`Application Support/PlaylistCovers`, в базе `ios:<имя>`, в бэкап сами картинки не входят)
- `SmartPlaylists` — «Топ месяца», «Давно не слушал»: только запросы, в базе не хранятся
- `LocalLibraryScanner` — метаданные и обложки файлов; `BackupImporter`, `BackupExporter` — `.sonebackup`
- `ImportRepository` хранит очередь, контрольные точки и позиции пропущенных треков в приватных ключах `ios:import:v1:` таблицы `settings`. Эти ключи не попадают в бэкап и синхронизацию.
  `ImportLookup` находит локальные записи и сохранённые совпадения. `ImportWriter` в той же транзакции сохраняет треки по исходным позициям.

#### Схема v7 (`PRAGMA user_version`)
- `tracks` — id INTEGER, source local/youtube/soundcloud/spotify/deezer, file_path или external_id + source_url,
  title, artist, album, duration_sec, format NOT NULL, cover_*, resolved_url, cached_path, preview, loudness_gain_db.
  На iOS `cached_path` занят только загрузками: `offline:<имя файла>`; экспорт его очищает, импорт не читает
- `playlists` (id TEXT, folder_id, source_url, legacy, exclude_from_mixes, custom_cover_path), `folders`
- `playlist_tracks` (position, added_at в мс), `favorites` (track_id, added_at в мс)
- `library_folders`, `folder_tracks` — папки на диске; `saved` (kind, id)
- `play_history` — track_id, started_at, listened_sec, source_playlist_id
- `mixes`, `mix_tracks` — готовые миксы. При экспорте исключаются `genre-*`, `flow`, `forYou` и `forgotten`. `disliked_recommendations` — ключ по нормализованному имени
- `artist_subscriptions`, `artist_releases_cache`, `artist_release_checks` — подписки и релизы
- `lyrics_cache`; `settings` (key, value) — лимит кэша, звук, `mix_revision`, описания плейлистов
- Триггеры: `refresh_lyrics`, `loudness_stale`, `mix_exclusion`, `mix_added`, `mix_removed`

### Core/Diagnostics — диагностический лог
- `DiagnosticLog` — `DiagnosticLog.shared.add(уровень, модуль, текст)` из любого потока, копия в `Application Support/Diagnostics`; `LogBuffer` — последние 300 записей.
  В текст идут только ключ трека (`youtube:abc`) и `describe(error)`: без названий, путей и имён. `clean` дополнительно вырезает адреса, пути и ключи

### Core/Import — списки песен извне
- `ExportifyZipReader` — ZIP без библиотек: центральный каталог, методы 0 и 8 (`Compression`), CRC-32 и предел размера
- `MusicTransfer` — предварительный выбор избранного и плейлистов из Exportify и Apple Music XML. `LibraryStore+Import` ищет названия из XML после подтверждения и показывает общий прогресс.
- `AppleMusicXML` потоково разбирает музыкальные поля XML. Для бинарных plist сохраняется отдельный разбор с ограничением размера.
- `LikedSongs` — имена файла с любимыми треками Spotify на разных языках; такой файл, из ZIP или отдельный CSV, идёт в «Избранное»
- `VKAndTextImporter` — строки «Исполнитель — Название», M3U и HTML страницы VK; `SongMatcher` — песня по названию: Deezer, YouTube, SoundCloud.
  VK без входа треков не отдаёт: ошибка `.blocked`, интерфейс предлагает вставить список. Вход и капчу не обходить
- `ImportJob` задаёт состояние задания, порции и сохранённые позиции. `BulkImport` определяет `ImportProgress` и причины остановки.
  `ImportPipeline` проверяет совпадения до запроса к каталогу, адаптирует число параллельных поисков, уменьшает нагрузку при перегреве и низком заряде.

### Core/Localization — RU/DE/EN
- `L10nKey` — все ключи; `Strings+RU/DE/EN` — тексты; `LocalizationManager` — `localization[.key]`; `AppLanguage`

### Core/Network — сеть
- `HTTP` — запросы, `OnlineFailure`, `JSON`; `YouTube`, `SoundCloud` — поиск и плейлисты, `+Audio` — ссылки на звук; `Deezer` — каталог
- `RequestLimiter` — через него `HTTP` шлёт все запросы к YouTube, Deezer и SoundCloud: места для каждого сайта, повторы с растущей паузой после 429, 5xx и таймаутов.
  Длинные работы запускать в `RequestLimiter.bulk { Task { … } }`: у них интервал между запросами, и они пропускают вперёд пользователя. Сам звук идёт мимо
- `LinkRepair` — какая ошибка значит битую ссылку и что годится на замену (±25 с), `RepairLimits`; `LinkRepairer` — поиск замены, 2 попытки на трек за запуск, результат в `resolved_url`
- `YouTube+Mix` — бесконечный список к ролику для Autoplay
- `NetworkStatus` — Wi-Fi или мобильная сеть, качество потока для неё и `isUnmeteredWiFi`
- `RadioBrowserService` — каталог станций radio-browser.info и `RadioStation`; `StationLogos` — логотипы на белом квадрате
- `OnlineTrack` — модель; `OnlineSearch` — общий поиск
- `RemoteCovers` — загрузка обложек; `CoverAddress` — адреса нужного размера; `CoverImageCache` — кэш на диске в трёх размерах (`row`, `card`, `full`);
  `ImageMemory` — все декодированные обложки в памяти, до 76 МБ, чистится при нехватке памяти. На главном потоке — только `cached…`, чтение и декодирование в фоне;
  `CoverFinder` — поиск обложки для трека без неё. `HomeArt` в `Features/Home/MixCard` заранее запрашивает до четырёх обложек новинок в обеих оболочках, не более двух одновременно.
- `SongResolver`, `SongRanking`, `SongText` — подбор звука к треку; `RemoteAudio`, `FragmentedAudio` — fMP4 → M4A
- `PlaylistLink`, `PlaylistImporter`, `ExportifyCSV` — импорт плейлистов (разбор ZIP и списков — в `Core/Import`); `Lyrics` — LRCLIB и разбор LRC
- `ArtistProfiles` — раздельный кэш данных артиста и биографий для радио, плеера и профилей с объединением одинаковых запросов. `Wikipedia` — поиск статьи и всё её вступление; `ReleaseDates` — дата выхода

### Core/Recommendations — миксы и релизы
- `GenreMixes` — жанровые миксы: радио любимых артистов жанра и редакционные станции Deezer, запасные пути — чарт жанра и YouTube;
  новые раз в 24 часа или по кнопке. Новый жанр — `case` в `MixKind`, рецепт в `GenreMixes`, цвет и значок в `MixCard`, название в `MixScreen`
- `RecommendationStore` — кэш до обращения к сети, сброс прослушанных и сохранённых открытий по событиям `AppContainer`. `+Suggestions` — буфер автоподборки плейлиста и отмена «Не рекомендовать». `Dislikes`, `Subscriptions` — исключения и подписки.
- `MixProfile` — локальный профиль из повторов, давности и длительности прослушивания, избранного и слабого сигнала плейлистов. `MixIdentity` объединяет версии только при подборе. `TasteFeedback` хранит локальные оценки отдельно по профилям.
- `MixCatalog` — источники Deezer по именам исполнителей и публичным ID. `MixRanking` — отбор, доля новых песен и разнообразие. `Mixes` — хранение и проверка состава, `daily` сохраняется в пределах местных календарных суток, `weekly` обозначает подборку неизвестных песен. `scripts/tests_mix_quality.swift` проверяет отбор на синтетической базе из 50 000 записей.
- `RadioService` — радио по треку и по артисту через Deezer (`top`, `radio`, `related`) с офлайн-фолбэком по библиотеке; `PlaylistSuggestions` — автоподборка треков по составу плейлиста с исключением и офлайн-фолбэком
- `CatalogLoader` — поэтапное обновление страницы артиста (библиотека, портрет, популярное, релизы) и песни релиза. `ArtistLink` — ссылка на страницу артиста; `AutoplayService` — похожие треки через Deezer, запасной путь — YouTube

### Core/Sync — облачная синхронизация
Контракт — `sone-sync/SYNC_PROTOCOL.md`, форматы не менять в одностороннем порядке. Сеть, JSON и база работают вне main actor.
- `SyncService` — когда синхронизировать и как прошло: через 1,5 с после старта, фоновый опрос каждые 25 с только в `.active`, при возврате и открытии «Главная»/«Библиотека»/«Избранное» (общий кулдаун 8 с), через 2,5 с после изменения, `playback_resume` — 5 с при паузе/смене трека/сворачивании и 30 с при воспроизведении, при появлении сети.
  После сбоя паузы 5 с, 30 с, 2 мин, 10 мин. После `401` сам больше не спрашивает, только по кнопке или новой ссылке
- `SyncCycle` — один проход: заметить свои изменения → pull → в библиотеку → push → ещё pull
- `SyncJournal` — таблицы `sync_*` рядом с библиотекой (не миграция, схема остаётся v7): версии, очередь отправки, курсор. Свои изменения находит сравнением,
  сообщать о них из экранов не нужно. `+Link` переносит полученное в библиотеку: сначала треки и плейлисты, потом ссылки на них
- `SyncLocal` — то, что лежит вне библиотеки: закреплённое, станции, место воспроизведения; `SyncHash` — SHA-256 пути файла
- `SyncClient` — запросы, исключает элемент из `422`; `SyncProtocol` — `SyncItem`, `SyncValue`, `SyncServer` (разбор ссылки и токена), `SyncBatch` (150 элементов, 750 КБ, 32 КБ)
- `SyncAccount` — профиль в `UserDefaults`, `SyncKeychain` — токен. Токен не писать в настройки, базу, бэкап и лог. `BackupExporter` удаляет `sync_*`
- Новое поле библиотеки синхронизируется, если добавить его в `SyncJournal.observe` и в `+Link`, а сначала — в контракт

### Core/Theme — вид
- `AppDesignStyle.allCases` — шесть вариантов (Liquid Glass, Scrapbook, Blockwelt, Silk, Neon, Frutiger Aero). `ActiveDesign` задаёт текущий стиль, `ControlShape` — форму кнопок. Для импорта сохранены прежние идентификаторы. При выборе и запуске `AppearanceStore` заменяет Aura на Silk, Swiss на Neon, сохраняя пользовательское фото.
- `Features/Settings/DesignPicker` открывает общую галерею шести обычных тем и Sone Studio. `DesignSample` и `StudioDesignSample` рисуют примеры главной, плеера и библиотеки без сетевых запросов. Свайп и миниатюры дают предпросмотр. Смена оболочки происходит только после подтверждения. Сам переход ведёт `DesignSwitch`.
- `Features/Player/PlayerArtwork` — обложки, анимация и транспорт. `Features/Player/PlayerMeters` — шкалы, цифры LED и геометрия диска Silk с дугой перемотки. `EqualizerScreen` показывает семь групп из десяти полос одного `EqualizerCurve`.
- `Features/Player/ScrapbookPlayer` — вёрстка плеера в стиле альбома. Использует выбранный фон, общую шкалу времени и существующие жесты обложки. Прокрутка не добавляет размытие по краям экрана.
- `Features/Home/AeroMixFace` — обложка Aero. `MixPrint` использует `MixArt` — 10 локальных JPEG на стиль (My Flow, день, неделя, новинки и шесть номерных миксов). Имена с расширением задаёт `MixLook.filename`, наличие и уникальность проверяет `scripts/typecheck.ps1`. `MixSleeve` читает файл из корня пакета вне основного потока и хранит изображение в `ImageMemory`. Перед публикацией `verify_mix_art` сверяет содержимое IPA с исходными JPEG. [Все 60 обложек](docs/MixArt-preview.jpg).
- `Wallpaper.presets` задаёт по три варианта на шесть тем. Неподдерживаемый вариант заменяется первым для доступной темы и сохраняется. Личный снимок выбирают отдельно из PhotosPicker. `WallpaperPhotoStore` сжимает его средствами ImageIO до размера дисплея и атомарно сохраняет в Application Support.
- `Core/Theme/WallpaperLoops` связывает четыре немых MP4 с первыми кадрами JPEG в `Wallpapers/Loops`. `SharedUI/WallpaperVideo` разрешает движение видимого фона независимо от музыки. В фоне, на скрытых вкладках и при уменьшении движения используется неподвижный кадр. Превью не открывают видео.
- `Wallpapers/Studio` содержит пары Opal и Finsternis, Reisejournal, Herbarium, Lagune и Sommerwiese. Рендер Horizont использует две заливки без растровых ресурсов. Переключатель адаптации управляет перекраской картинки, у видео меняется оттенок существующей защитной подложки. Резкость обоев хранится отдельно и не меняет прозрачность поверхностей.
- `SharedUI/BlockTitle` — пиксельные заголовки с переходом на системный шрифт при нехватке места или отсутствии символов.
- `SharedUI/BlockPanel` — рамки и объёмные панели Blockwelt.
- `SharedUI/BlockWeather` — декоративное движение на главной с учётом видимости экрана и энергосбережения.
- `SharedUI/BlockTap` — короткий звук `Sone/BlockTap.wav`, по умолчанию выключен.
- `Features/Home/BlockFlow` — My Flow из собственного сохранённого микса с продолжением через радио трека. `MixCard`, `MixPrint`, `MixLook` и `MixMotif` рисуют обложки. `MixExplanation` в `MixScreen` раскрывает причины подбора и в Studio.
- `App/HeadphoneTransfer` — локальный выбор аудиовыхода для одного профиля и сервера. Только при новом подключении в открытом приложении, без режима авто и активного радио.
- `Core/Sync/ConnectTransfer` — передача воспроизведения по идентификаторам доступных треков. `Features/Settings/ConnectQueue` — управление очередью Windows.
- `Features/Settings/ConnectSheet` — пульт Windows из настроек синхронизации. Опрос раз в 4 с только в активном окне. Громкость отправляется при отпускании. Команды не сохраняются в журнале синхронизации.
- `Features/Home/HomeResume` — объединение истории плейлистов (`HomeResumeQueries`) и локального журнала альбомов. `HomeResumeStore` обновляет список, `HomeResumeShelf` показывает карточки и отмечает воспроизведение альбома.
- `Features/Home/HomeLayout` — порядок и видимость разделов на устройстве. Строки перетаскиваются за ручку. `HomeRefresh` отмечает порог в 72 пт и запускает загрузку при отпускании. `ChartCountryMenu` общий для главной и поиска.
- `Features/Search/ChartArchive` — локальные срезы по странам в Caches и рейтинг за 7, 30 или 365 дней с числом доступных дней.
- `Features/Player/ArtistScroll` — параллакс и растяжение портрета. `ArtistListening` — статистика и избранное, `ArtistReleases` — группы релизов.
- `Features/Player/ArtistPortrait` и `ArtistDetails` — галерея исполнителя, биография с резервным запросом языковой ссылки и сворачиваемые списки релизов и библиотеки.
- `App/PlayerOrientation` и `Features/Player/PlayerFocus` — поворот только в музыкальном плеере, обложки очереди и текст.
- `Features/Player/LocalSoundProfiles` — именованные профили на устройстве. В общий формат передаётся только выбранная кривая custom.
- `Features/Player/BlockJukebox` — обложка, пластинка, ноты, сердце, прогресс и оформление эквалайзера.
- `Wallpapers/Blockwelt` содержит долину, пещеру, сакуру и снег. Автоматический режим выбирает долину с 06:00 до 20:00, в остальное время — пещеру.
  (капсула или прямоугольник); `DesignRoot` передаёт дизайн экранам и шторкам; `DesignTokens` — размеры, шрифты и цвета каждого
- `ThemeManager`, `Appearance` — тема и акцент; `AppearanceStore` — выбранный дизайн и обои; `WallpaperPhotoStore` — своё фото
- `DesignSwitch` — смена дизайна: снимки экрана и галереи закрывают приложение, пока новый дизайн не нарисован полностью; затем страница растворяется, а галерея уходит вниз
- `Wallpaper` — обои по дизайнам (`presets(for:)`), `WallpaperScene` — рисованные без картинок, их рисует `SharedUI/WallpaperScenes`
- `WallpaperPainter` — сглаживание и перекраска обоев в тона обложки, как на ПК; `WallpaperPixels` — расчёты над пикселями;
  `WallpaperCrop` — кадр своего фото и `WallpaperSmoothing`
- `GlassSurface` — модификаторы поверхностей, Liquid Glass iOS 26 и замена для iOS 18, `isDense` —
  плотная поверхность для панелей; `DesignSurface` — заливка, рамка и фон шторок в каждом дизайне; `Metrics` — размеры, `Motion`
- `WallpaperThumbnails` — уменьшенные обои для миниатюр, один раз декодированные и хранящиеся в памяти
- `ColorSampler`, `CoverTones`, `LCH`, `RGB` — цвета обложки; `PlaceholderArtwork`, `UIImage+Downscale`

## SharedUI — общие компоненты
- `PinnedScaffold` — рамка экрана с плавающей шапкой без подложки (настройки): контент начинается под ней и прокручивается до края экрана;
  `ScrollHeader` — контент доходит до верхнего края без размытия. Заголовки вкладок движутся вместе со списком. В закреплённой строке заголовок скрывается при прокрутке, кнопки возврата и закрытия остаются доступны. На iOS 26 системные эффекты краёв отключены. Высота нижней панели определяет отступ списка.
  Проверять начало прокрутки с мини-плеером и без него. Контраст заголовка плеера задаёт `PlayerTitle`, скругление движущейся шторки — `SheetPlace`.
- `SharedUI/FeedMomentum` настраивает замедление ближайшей вертикальной ленты в UIKit. Горизонтальные карусели используют обычную физику.
- `WindowSafeArea` — отступы окна и строки состояния из `UIWindowScene`. В `fullScreenCover` на отступ SwiftUI не полагаться: он бывает 0
- `ScreenScaffold` — рамка экрана и `SectionView`; `ScreenEnvironment` — активная вкладка, отступы, скрытие клавиатуры
- `SectionCard` — `listCard()` для списков. Сетки и карусели не получают общей рамки.
- `AppBackground`, `WallpaperView` — фон и его резкость. `WallpaperVideo` применяет размытие к видеокадрам через Core Image. `WallpaperScenes` рисует плавный градиент либо два ровных цвета. `Crossfade` отвечает за смену изображений.
- `WallpaperPreview` — миниатюра обоев; `DesignPreview` — миниатюра дизайна; `ScaleTicks` — деления шкалы и `ScaleBar` со стрелкой
- `EdgeFade` — `fadesAtSides` по краям каруселей. На вкладках `TabScroll` прокручивает заголовок вместе со всем содержимым. `floatingTopBar` предназначен для постоянных кнопок внутренних страниц. Нижние панели оформляют только собственные границы.
- `MarqueeText` — бегущая строка; `Toast` — `ToastCenter` и всплывающее сообщение сверху
- `LiveValue` — видимое сейчас значение анимации: палец подхватывает движение с этого места (`reports(_:to:)`)
- `LensBar` — капсула с линзой под пальцем, на ней `TabBar` и `LensPicker` (все переключатели); `DirectionalPan` — жест по одной оси
- `RowSwipe` — свайпы по строке; `RowSwipeRule` — их пороги и защиты: первые 28 pt от края экрана не трогает (свайп «Назад»), начинается
  только при `|dx| > 1,4·|dy|`, строка сдвигается после 12 pt. На первом экране вкладки строка со свайпом забирает жест у перелистывания вкладок
- `SearchField` — поле поиска и `ListTools` (поиск внутри плейлиста, «Избранного» и других списков, с сортировкой)
- `CoverArt` — что показать: своя обложка, коллаж 2×2 или одна обложка; `PlaylistCover` — `library.art(of:)` и вид `ArtCover`
  В `lazy.filter` не менять внешние переменные: условие выполняется на каждом проходе заново, срез такого фильтра роняет приложение
- `Memo` — последний результат дорогого расчёта (сортировка, фильтр) для `body`, ключ с `library.revision`
- `Features/Library/LibraryIndex` — буквенный указатель, сохранение видимой позиции при смене списка и сетки, просмотр обложки. `Features/Player/PlayerDetails` — полноэкранная обложка и компактные кнопки при прокрутке. Переход к очереди остаётся в панели управления без отдельной карточки.
- `SearchHistory` хранит запросы и ID выбранных обложек локально для каждой пары сервера и профиля. `SearchStore` отменяет задания при смене профиля. У старой общей истории нет надёжного владельца, поэтому она остаётся отдельно.
- `TrackRow`, `TrackMenu`, `RecommendationActions` (запуск радио и «Не рекомендовать» с отменой), `CoverView`, `CoverShelf`, `AvatarView`, `StateViews` — списки, обложки, пустые состояния
- `PressableButtonStyle` — нажатие кнопок: `.pressable`, а для кнопок плеера `PlaybackButton` (сжатие до 0,96 и одиночный отклик при активации). `RoundGlassButton`, `SettingControls` — кнопки, слайдер, переключатель и переходы между треками

## Features — экраны и их сервисы
- `Home/HomeArtistRadio` — общие источники радио исполнителей и видимая область загрузки портретов. Классическая главная и страница станции используют те же данные, что и Studio.
- `Home/` — `HomeScreen` (потянуть вниз — обновить); `StartGrid` — плитки быстрого доступа и `StartPinButton` для меню; `StartPinStore` — что закреплено:
  плейлисты, станции, «Избранное» (`UserDefaults`, в бэкап не входит), свободные места занимают самые прослушиваемые; `MixCard` — карточка микса, растровая печать с номером или названием периода
- `Search/` — `SearchScreen`, `SearchStore` — состояние поиска; `SearchResults` — первая непустая выдача, затем общий результат YouTube, SoundCloud и Deezer; `LinkImportCard` — импорт по вставленной ссылке
  - `SearchFilter` — чипы и `SearchIndex`: артисты, альбомы и плейлисты из библиотеки и артисты найденных треков, без запросов к сети
  - `SearchHistory` — до 20 последних запросов (`UserDefaults`, в бэкап не входит). Запрос попадает в неё по кнопке «Найти» или по нажатию на результат
  - `ExploreService` — состояние чартов и жанров; `ExploreModels` — его модели; `Deezer+Explore` — запросы к Deezer
  - `Explore/` — `ExploreOverview`, `ExploreTopicScreen`, `GenreScreen`, `OnlinePlaylistScreen`, `ExploreParts` (общее)
- `Radio/` — `RadioScreen` (вход из поиска и категория медиатеки), `RadioStore` — списки, поиск и избранное (`UserDefaults`)
  - `RadioPlayerScreen`, `RadioMiniBar` — плеер и мини-плеер во время эфира; `StationViews` — логотип, `LIVE`, звёздочка, плитка
- `Library/` — `LibraryScreen`; `LibraryShelves` — закреплённое, `PinButton` и полка умных плейлистов; `PinStore` — до 4 закреплений
  (`UserDefaults`, в бэкап не входят). `AlbumHeart` ставит и снимает отметку локального альбома или релиза. `LibraryLayoutStore` — порядок категорий; `CategoryScreen` — экран по категории
  - `SongScreens` — избранное, песни, загруженные, альбом; `CatalogScreens` — артисты и альбомы; `SmartPlaylistScreen`
  - `PlaylistsScreen` — папки и плейлисты вне папок; `PlaylistFolderScreen` — папка, её строка и меню; `PlaylistRow` — строка плейлиста;
    `FolderDialogs` — вопросы о папках
  - `SongRows` — строки песен: выбор, меню; `TrackSwipes` — свайпы по треку для всех списков, с сообщением
  - `PlaylistScreen`, `PlaylistHeader` (кнопки ▶, +, загрузка с кольцом прогресса), `PlaylistSuggestionsSection` (автоподборка 8 треков внизу плейлиста), `PlaylistDialogs` — переименование и удаление
  - `PlaylistEditSheet` — название, описание и обложка; `DuplicateAlert` — вопрос о дубликатах, `duplicateQuestions()` нужен каждой шторке, где добавляют треки
  - `SongCollectionScreen` — общие списки песен с поиском и выбором. `SongCollectionResults` — фоновая фильтрация и сортировка для всех дизайнов с отдельным обновлением обложек. `SongSelection` — выбор нескольких треков, `SelectionBar` — `PlaylistPickerSheet`, `DuplicateReview` — проверка совпадений перед удалением из списка; `ReorderSheet` — порядок; `AddTracksSheet` — добавление треков
- `Player/`
  - `PlayerLayer` — слой плеера. Общий `PlayerLift` ведёт открытие из мини-плеера и закрытие во всех оформлениях. `PlayerSheet` — положение шторки, `SheetMotion` задаёт смещение, видимость и пороги закрытия.
    Геометрия элементов под шторкой остаётся неизменной во время жеста.
  - `PlayerScreen`, `MiniPlayer`, `PlayerHeader`, `ResumeOffer` — продолжение с другого устройства в мини-плеере при паузе или пустой очереди
  - `PlayerActions` — общие действия музыкального плеера во всех ориентациях и режиме обложки. Переход на выбранную панель происходит после закрытия меню.
  - `MovingPlayer` и `PlayerDock` синхронизируют шторку, мини-плеер и навигацию без подложки между элементами. `SeekHandle` разрешает перемотку только с текущей позиции. `InteractiveCover` — листание очереди с передачей результата в `TrackTurn`.
  - PlayerStatus — контраст строки состояния по уменьшенной копии видимой обложки, включая заглушку и повторную загрузку. Учитывает прокрутку и угол пластинки, не зависит от адаптивных цветов. При открытии панелей восстанавливает выбранную тему.
  - `ArtworkFlight` — одна обложка движется между измеренными рамками по обратимой траектории. `ArtworkSlots` сверяет трек и источник картинки. `NeonCoverEdge` в `CoverView` смягчает только нижнюю кромку фотографии. При уменьшении движения видимая обложка переключается без перелёта. В Silk один контур и дуга охватывают сменяемый рисунок.
  - `PlaybackControls`, `SeekBar`, `RoutePicker`, `TrackTurn` (один актуальный трек без предыдущего слоя), `SleepTimerMenu`,
    `SleepTimerSheet` (таймер линейкой в Aura)
  - `LyricsCard`, `EngineStatusView`, `AboutArtistCard` — карточки плеера. Карточка текста появляется вместе с плеером, без ожидания конца анимации.
  - `LyricsScreen`, `QueueSheet` (системный `List`: перенос и свайпы), `SpeedSheet`, `EqualizerScreen`, `DeviceEqualizerPanel`, `ArtistScreen`
- `CarMode/` — режим вождения: `CarModeController` — когда он открыт, машина, автозапуск и включённый экран (через `ScreenAwake`);
  `CarModeScreen` (и слой `CarModeLayer` над плеером), `CarLists` — крупные списки, `CarControls` — кнопки и строки, `CarModeSettings` — блок настроек.
  iOS не будит приложение по Bluetooth: режим открывается сразу, только если Sone на экране, иначе при следующем открытии
- `Profile/` — `ProfileDrawerView`, `ProfileEditSheet`, `UserProfileStore` — имя и аватар; `ProfileAvatar` — аватар и кнопка меню
  - `StatsScreen` — статистика; `ListeningStats` — модель и расчёт точек графика и серии; `ListeningStatsService` — запросы;
    `ActivityChart` — кривая, `HoursChart` — часы дня, `ChartParts` — шкала, сетка и касание
  - `UpdatesScreen`, `UpdatesService` — лента и версия
  - `WhatsNewSheet` — «Что нового»: сам открывается один раз (`lastSeenWhatsNewVersion`), кнопка — в обновлениях и настройках.
    Новый список новинок — новое значение `WhatsNew.edition`: номер версии в CI не меняется, меняется только номер сборки
  - `RecentsScreen`, `FeedScreens`, `ReleaseScreen`, `MixScreen`
- `QuickAdd/` — `QuickAddSheet`, `QuickAddOption` — кнопка меню «+»; `QuickAddImport` — ссылка, CSV, ZIP и XML. Ссылка на профиль Spotify открывает меню Exportify; `SongListImport` — список текстом
  или файлами TXT/M3U. `ImportStatus` показывает скорость и ход импорта через `ImportMeter`, паузу, продолжение, подтверждение отмены, отчёт и повторный поиск.
- `Settings/` — `SettingsScreen`, `SettingsPage` (шесть прямых разделов), `SettingsCard`, `LibraryDataSettings`, `AppearanceSection`, `DesignPicker`, `WallpaperPicker`, `WallpaperPhotoBar` (своё фото и сброс с вопросом),
  `PhotoCropScreen` (обои, круглый аватар и квадратная обложка плейлиста), `SoundSection`, `PlaybackSettings` (звук, воспроизведение, качество и авто), `BackupSection` (импорт и экспорт в одной капсуле, сброс),
  `StorageSection` — «Хранилище» и `AutoCacheSettings`, `OfflineQuotaRow` — выбор лимита загрузок. `Core/Audio/OfflineQuota` — локальное ограничение в ГБ и резервирование места для параллельных загрузок, `DiagnosticsSection` — копирование, экспорт и очистка лога;
  `SyncSection` — подключение и состояние синхронизации, `SyncLinkQuestion` — вопрос перед подключением по ссылке `sone://sync`

- Features/Player/SilkPlayer keeps the stationary tonearm above a rotating record cropped at the upper left in both orientations. PlayerMeters supplies the shared stylus and seek arc geometry. Both Silk time labels remain transparent.
- All player scroll views reach the top edge. Keep initial header clearance in the scroll content and move controls with the artwork until the compact transport appears. Keep Sketchbook credits and both times transparent. The Neon player uses a solid lower surface with optional cover colours.
- `Features/Studio/StudioRoot` сохраняет посещённые вкладки, три независимых стека AppRouter, кнопку QuickAdd и нижнюю панель.
  `InterfaceChoice` переносит текущую ветку настроек между меню и активной вкладкой. Для высоты нижней панели и положения мини-плеера используются общие размеры.
  `App/AppRouter` и `App/RouteView` — маршруты радиостанции и музыкального радио.
  При возврате в обычный интерфейс те же маршруты ведут к радио, исполнителю или списку треков.
  `StudioDrawer` — профиль и меню. Возврат к обычной теме доступен через общую галерею в настройках. `StudioComponents` — цвета, значки, обложка и прокрутка с обычным или закреплённым заголовком.
  `StudioHomeFilters` объединяет четыре раздела с перемещаемой подложкой. На узком экране доступна горизонтальная прокрутка.
  `StudioProfile` отвечает за маршруты, историю и уведомления. Для смены имени и фото `StudioProfileEditor` открывает общий `ProfileEditSheet`.
  `StudioDrawer` открывает шесть общих экранов `SettingsScreen` и позволяет искать параметры. `StudioBackdrop` в `StudioContent` показывает простой фон Studio или своё фото под её тёмной палитрой.
  `StudioStats` — два столбца статистики за 7, 30 дней или всё время, рейтинги и предварительный просмотр перед отправкой.
  `StudioCreate` — создание плейлистов и ввод списка через SongListImport. `StudioTransfer` — выбор аудиофайлов,
  ссылки и чтение CSV, ZIP и XML вне главного потока. Общий `StudioTransferSelection` объединяет документы в порядке выбора и считает треки до начала импорта через LibraryStore.
  При возврате в обычный интерфейс `InterfaceChoice` закрывает настройки Studio во вкладках, сохраняя исходные пути.
  `StudioContent` — аватар, фильтры, поле поиска, строка и обложка плейлиста. `StudioHome` — до шести закреплений,
  недавние цели и миксы в сетке до восьми элементов. `StudioShelves` — горизонтальные подборки и подписки.
  `StudioHomeRadio` — входы в эфир и музыкальное радио. `StudioSeedPage` — подборка RadioService до начала воспроизведения.
  `StudioCatalog` — локальные исполнители, альбомы и поисковый индекс по версии библиотеки. `StudioLibrary` — фильтры,
  поиск, список и сетка. Четыре местных закрепления сохраняют порядок при любой сортировке.
  `StudioSearch` — сворачиваемая шапка, история запросов и категории. `StudioResults` — результаты SearchStore с фильтрами.
  `StudioCollectionRoute` открывает разделы и коллекции. `StudioCollectionModel` готовит строки вне главного потока.
  `StudioCollectionView` — выбор, поиск, сортировка, меню и редакторы. `StudioCollectionHero` — обложка, фон и переход
  к компактному заголовку. `StudioCollectionSongs` — строки и жесты. `StudioArtist` — артист, подписки и релизы.
  `StudioExplore` — онлайн-каталог и жанры. `StudioExploreLibrary` — разделы и папки. `StudioExploreRadio` — станции и эфир.
  `StudioMini` — мини-плеер, сохранение, управление треками и радио. `StudioMotion` — жесты, проверка позиции в очереди и движение плеера.
  `StudioSwipe` — соседняя обложка при горизонтальном жесте, в мини-плеере вместе с названием. Отмена при смене очереди.
  `StudioPlayer` — полноэкранный плеер, управление и шторки. `StudioProgress` — локальное время и перемотка.
  `Features/Player/SeekGesture` объединяет `SeekDrag` и `SeekHandle` для всех оформлений. Захват в радиусе 22 pt, сохранение начальной позиции до отпускания, проверка очереди и отмены перед перемоткой. При открытии Studio сразу запрашивает полную обложку, временно показывая изображение из памяти.
  `StudioDetails` — названия, ссылка, общие карточки текста, звука и артиста. Карточка и полный текст используют один `LyricsModel`.
  `StudioPanel` — общий слой для долгого нажатия и контекстных меню. `StudioTrackPanel` — действия над треком.
  `StudioCollectionPanel` — команды открытой коллекции. `StudioListPanel` — альбомы и плейлисты из списков.
  `StudioStationPanel` — станции. `StudioPlaybackPanel` — скорость и таймер.
  `StudioQueue` — очередь. `StudioQueuePlan` проверяет актуальность позиций, дубликаты и защиту текущего трека.
  `StudioShift` и `StudioFraction` обновляют только положение, масштаб и прозрачность. `StudioTints` в
  `StudioCatalog.swift` хранит до 32 образцов цвета на время сеанса. [Проверка на iPhone](docs/STUDIO_PERFORMANCE.md).
  Обычная проверка `scripts/typecheck.ps1` включает Studio, `-Tests` запускает в том числе `scripts/tests_studio*.swift`.
  В индексе `scripts/gen_index.py` сокращает повтор имени каталога в начале идентификатора до `~`.
  Чтобы сохранить лимит в 18 КБ, длинные перечисления членов типа ограничены значением `MAX_MEMBERS`.

## Точки расширения для тем/дизайнов
Открывать сразу эти файлы, экраны берут вид из них:
- `Core/Theme/DesignTokens` — числа и цвета дизайна: скругления, рамки, шкалы, шрифт, светлая и тёмная палитра
- `Core/Theme/DesignSurface` — из чего сделаны карточки, панели и шторки; линза переключателей — `SharedUI/LensBar`
- `SharedUI/SectionCard` — карточки вокруг разделов: `hasSectionCards` в `DesignTokens`; внутри такой карточки (`isInCard`) поверхности становятся вставками
- `Core/Theme/AppearanceStore.choose(_:close:change:)` — единственный способ сменить дизайн: сначала готовит обои, потом меняет всё сразу под снимком экрана (`DesignSwitch`)
- `Core/Theme/ThemeManager` — цвета: акцент из обложки или обоев, цвет текста на нём, светлая и тёмная тема
- `Core/Theme/Metrics` — скругления текущего дизайна (`panelRadius`, `cardRadius`, `coverRadius`, `rowRadius`, концентрические через
  `innerRadius`), отступы и анимации `Motion`
- `Core/Theme/GlassSurface` — `glassSurface`, `glassPanel`, `glassSheet`, плоская подложка `insetSurface`, цвет поверхностей `SurfaceTone`
- `SharedUI/CoverShelf` — карточки: `CoverCard`, `CompactCard`, сетка `CardGrid`
- `SharedUI/PaperCard` — Scrapbook: рамка фотографии с подписью, скотч по индексу и бумажные заголовки
- `SharedUI/ScreenScaffold` — рамка экрана, заголовки разделов `SectionView`, кнопка `AccentButton`

Правила:
- Скругления из `Metrics` и `ControlShape()` читать в `body` или в вычисляемом свойстве. В `static let` они не сменятся вместе с дизайном.
- Кнопкам на поверхностях давать `ControlShape()`, а не `Capsule()` или `Circle()`.
- Новый дизайн: `case` в `AppDesignStyle`, набор в `DesignTokens`, ветки в `DesignSurface` и `LensBar`, обои в `Wallpaper`.
- Новая картинка обоев: файл в `Sone/Wallpapers/<Дизайн>` с уникальным именем и `case` в `Wallpaper`. В бандле все картинки лежат рядом.

Размеры шрифтов экраны берут из системных стилей (`.font(.headline)` и т. п.), гарнитуру задаёт `DesignRoot`.

## Сборка
- `project.yml` — XcodeGen; схема ссылок `sone`; HTTP без TLS разрешён только для медиа (`NSAllowsArbitraryLoadsInMedia`), так вещает треть станций; `.github/workflows/build-ios.yml` — IPA без подписи и релиз; `scripts/make_source.py` — `apps.json`

## Инструкции для ИИ-агентов
- `AGENTS.md` — все правила; `CLAUDE.md`, `GEMINI.md`, `.agent/rules/project.md` только указывают на него
- `.claude/settings.json` — запрет Claude Code читать картинки и IPA
- `.ignore`, `.claudeignore`, `.geminiignore` — одинаковые списки исключений (картинки и IPA)
