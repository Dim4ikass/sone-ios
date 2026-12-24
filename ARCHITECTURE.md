# Карта проекта

Вход: `Sone/App/SoneApp.swift` → `AppContainer` (создаёт и связывает все сервисы) → `RootView` (слои: вкладки, меню, экраны меню, плеер).
Сервисы — `ObservableObject` на главном акторе, экраны получают их через `@EnvironmentObject` и друг о друге не знают.
Звук: `AudioEngineManager` → `AudioSourceLoader` → файл или `AudioStreamCache` → `Voice` на `PlaybackDeck` в `AudioGraph`.

## Проверка на Windows
`powershell -File scripts/typecheck.ps1` проверяет обе ветки компилятора (с API iOS 26 и без), ключи и плейсхолдеры
RU/DE/EN и `project.yml`. С `-Quick` быстрее, но находит меньше. Код выхода 0 — ошибок и предупреждений нет.
- Swift 6.4.4 распакован в `%TEMP%`, путь записан в начале скрипта. Другое место задаёт `SONE_SWIFT_HOME`.
- Заглушки фреймворков Apple: `%LOCALAPPDATA%\sone-ios-dev\stubs`, `mods` внутри пересобирается сам.

## App — запуск и навигация
- `AppContainer` — сервисы и связи между ними; `AppRouter` — вкладки, `AppRoute`, экраны из меню, переходы

## Audio — воспроизведение
- `AudioEngineManager` — состояние, транспорт (play/pause/seek/skip); остальное в расширениях:
  - `+Queue` — переход по очереди, повтор, перемешивание
  - `+Loading` — открытие трека, буферизация и нехватка данных потока
  - `+Playback` — запуск и остановка голосов, конец трека, ошибки, громкость
  - `+Crossfade` — таймер, подготовка следующего трека, стык без паузы и кроссфейд
  - `+NowPlaying` — экран блокировки, история прослушивания, системные события
- `AudioGraph` — `AVAudioEngine`, две деки, эквалайзер; `Voice` — трек, который звучит на деке
- `PlayableSource` — открытый файл или поток и `AudioSourceLoader`; `Track` — модель трека
- `StreamDecoder`, `GrowingFile` — воспроизведение ещё не докачанного файла; `AudioStreamCache` — кэш на диске
- `PlaybackModels` — состояния, ошибки, `SourceInfo`; `PlaybackQueue` — порядок; `SmartShuffle` — умное перемешивание
- `AudioSessionController` — `AVAudioSession`; `NowPlayingController` — системный плеер и кнопки наушников
- `SoundSettings`, `SoundStore` — эквалайзер, нормализация, кроссфейд; `LoudnessMeter` — измерение громкости
- `SleepTimer` — таймер сна: минуты считает сам, «до конца трека» выполняет движок (`stopsAfterTrack`)
- `LibraryStore` — библиотека для интерфейса (импорт, избранное, плейлисты); `AudioImporter` — копирование файлов

## Database — SQLite
- `SQLite` — обёртка, актор `LibraryDatabase` и миграции; `001.sql`…`007.sql` — миграции по порядку
- `LibraryRepository`, `PlaylistRepository`, `OnlineLibrary` — запросы; `LibraryCatalog` — альбомы и исполнители
- `LocalLibraryScanner` — метаданные и обложки файлов; `BackupImporter`, `BackupExporter` — `.sonebackup`

### Схема v7 (`PRAGMA user_version`)
- `tracks` — id INTEGER, source local/youtube/soundcloud/spotify/deezer, file_path или external_id + source_url,
  title, artist, album, duration_sec, format NOT NULL, cover_*, resolved_url, cached_path, preview, loudness_gain_db
- `playlists` (id TEXT, folder_id, source_url, legacy, exclude_from_mixes, custom_cover_path), `folders`
- `playlist_tracks` (position, added_at в мс), `favorites` (track_id, added_at в мс)
- `library_folders`, `folder_tracks` — папки на диске; `saved` (kind, id)
- `play_history` — track_id, started_at, listened_sec, source_playlist_id
- `mixes`, `mix_tracks` — готовые миксы; `disliked_recommendations` — ключ по нормализованному имени
- `artist_subscriptions`, `artist_releases_cache`, `artist_release_checks` — подписки и релизы
- `lyrics_cache`; `settings` (key, value) — лимит кэша, звук, `mix_revision`
- Триггеры: `refresh_lyrics`, `loudness_stale`, `mix_exclusion`, `mix_added`, `mix_removed`

## Localization — RU/DE/EN
- `L10nKey` — все ключи; `Strings+RU/DE/EN` — тексты; `LocalizationManager` — `localization[.key]`; `AppLanguage`

## Online — сеть
- `HTTP` — запросы, `OnlineFailure`, `JSON`; `YouTube`, `SoundCloud` — поиск и звук; `Deezer` — каталог
- `OnlineTrack` — модель; `OnlineSearch`, `SearchStore` — общий поиск; `RemoteCovers` — обложки
- `SongResolver`, `SongRanking`, `SongText` — подбор звука к треку; `RemoteAudio`, `FragmentedAudio` — fMP4 → M4A
- `PlaylistLink`, `PlaylistImporter`, `ExportifyCSV` — импорт плейлистов; `Lyrics` — LRCLIB и разбор LRC
- `ArtistProfiles` — фото и фанаты артиста из Deezer и биография; `Wikipedia` — поиск статьи; `ReleaseDates` — дата выхода

## Recommendations — миксы и релизы
- `RecommendationStore` — состояние; `Mixes`, `MixProfile` — подбор; `Dislikes`; `Subscriptions` — подписки

## Services
- `ExploreService` — чарты и жанры Deezer; `ListeningStatsService` — статистика; `UpdatesService` — лента и версия
- `LibraryLayoutStore` — порядок категорий; `UserProfileStore` — имя и аватар

## Theme — вид
- `ThemeManager`, `Appearance` — тема и акцент; `AppearanceStore`, `Wallpaper`, `WallpaperPhotoStore` — обои
- `WallpaperPainter` — сглаживание и перекраска обоев в тона обложки, как на ПК; `WallpaperPixels` — расчёты над пикселями;
  `WallpaperCrop` — кадр своего фото и `WallpaperSmoothing`
- `GlassSurface` — Liquid Glass iOS 26 и замена для iOS 18 (единственное место с API iOS 26); `Metrics` — размеры, `Motion`
- `ColorSampler`, `CoverTones`, `LCH`, `RGB` — цвета обложки; `PlaceholderArtwork`, `UIImage+Downscale`

## UI/Components
- `ScreenScaffold` — рамка экрана и `SectionView`; `ScreenEnvironment` — активная вкладка, отступы, скрытие клавиатуры
- `AppBackground`, `WallpaperView` — фон; `Crossfade` — плавная смена поверх старого
- `LensBar` — капсула с линзой под пальцем, на ней `TabBar` и `LensPicker` (все переключатели); `DirectionalPan` — жест по одной оси
- `MiniPlayer`, `TrackSlide` (сдвиг при смене трека), `PlaybackControls`, `SeekBar`, `RoutePicker`
- `LyricsCard`, `EngineStatusView`, `AboutArtistCard` — карточки плеера; `SleepTimerMenu`
- `TrackRow`, `TrackMenu`, `CoverView`, `CoverShelf`, `AvatarView`, `StateViews` — списки, обложки, пустые состояния
- `PressableButtonStyle`, `RoundGlassButton`, `SettingControls` — кнопки, слайдер, переключатель и переходы между треками

## UI/Shell — слои главного окна, снизу вверх
- `RootView` — порядок слоёв; `RouteView` — экран для `AppRoute`
- `TabPages`, `TabPager` — вкладки рядом друг с другом, свайпы между ними и от левого края
- `DrawerLayer` — меню профиля и затемнение; `MenuLayer` — экраны из меню поверх таб-бара
- `PlayerLayer` — плеер, жест закрытия и переход обложки в мини-плеер

## UI/Screens
- `HomeScreen`, `SearchScreen`, `LibraryScreen`, `CategoryScreen`, `PlaylistScreen`, `RecentsScreen`
- `PlayerScreen`, `LyricsScreen`, `QueueSheet`, `EqualizerScreen`; `ArtistScreen`, `ReleaseScreen`, `FeedScreens`
- `MixScreen`, `StatsScreen`, `UpdatesScreen`, `ProfileDrawerView`, `ProfileEditSheet`, `QuickAddSheet`
- `Explore/`: `ExploreOverview`, `ExploreTopicScreen`, `GenreScreen`, `OnlinePlaylistScreen`, `ExploreParts` (общее)
- `Settings/`: `SettingsScreen`, `AppearanceSection`, `WallpaperPicker`, `PhotoCropScreen`, `SoundSection`, `BackupSection`, `SettingsAccordion`

## Сборка
- `project.yml` — XcodeGen; `.github/workflows/build-ios.yml` — IPA без подписи и релиз; `scripts/make_source.py` — `apps.json`
