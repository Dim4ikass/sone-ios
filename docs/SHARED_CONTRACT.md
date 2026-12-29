# Общий контракт Sone: ПК и iOS

Единая спецификация общей логики. Источник — код ПК-версии (`music-player`, Tauri + Rust), файлы указаны в скобках.
Изменилась общая логика — в том же коммите правится этот файл и его копия `sone-ios/docs/SHARED_CONTRACT.md`.
Пометка **iOS** — поведение, которое уже есть в `sone-ios` и отличается от ПК.

## 1. База SQLite, схема v7
Файл ПК: `<app_data>/library.sqlite3`. Версия — `PRAGMA user_version`, миграции `001.sql`…`007.sql` по порядку (`db/mod.rs`),
в обоих репозиториях они одинаковые. Готовые не менять, только добавлять новую. Версия вне `0..=7` — отказ открыть.
Соединение: `foreign_keys=ON`, `synchronous=NORMAL`, WAL. 002 и 004 пересоздают `tracks`: `foreign_keys=OFF`, транзакция,
`foreign_key_check`, `ON`. ID треков при этом сохраняются.

**tracks** — `id` INTEGER AUTOINCREMENT
- `source` `local|youtube|soundcloud|spotify|deezer`; `title`, `artist`, `album`, `format` TEXT NOT NULL; `duration_sec` REAL NOT NULL
- `file_path` UNIQUE, `year`, `sample_rate`, `bit_depth`, `cover_path`, `added_at` (сек), `modified` TEXT (`размер:mtime_нс`, по умолчанию `''`)
- `external_id`, `source_url`, `cover_url`, `resolved_url` (найденный поток для spotify/deezer), `generic_cover` 0/1
- `cached_path`, `cached_size_bytes`, `last_accessed_at` (мкс; `0` — удалить, когда трек освободится), `preview` 0/1, `loudness_gain_db`
- UNIQUE(`source`,`external_id`). CHECK: `local` ⇒ есть `file_path`, нет `cached_path`; иначе нет `file_path`, есть `external_id` и `source_url`
- `preview=1` — результат поиска или рекомендация, не часть библиотеки. Избранное, плейлист и воспроизведение сбрасывают его в 0

**Коллекции**
- `folders` (`id` TEXT, `title`)
- `playlists` (`id` TEXT = 32 hex, `title`, `folder_id` → folders SET NULL, `source_url` UNIQUE, `legacy`, `exclude_from_mixes`, `custom_cover_path`)
- `playlist_tracks` (`playlist_id`, `track_id`, `position`, `added_at` мс); PK(playlist,track), UNIQUE(playlist,position), каскадное удаление
- `favorites` (`track_id` UNIQUE, `added_at` мс). Новые сверху: `added_at DESC, rowid DESC`
- `saved` (`kind` `collection|folder|artist`, `id`) — закреплённое в медиатеке, порядок `rowid DESC`
- `library_folders` (`id`, `path` UNIQUE), `folder_tracks` (`folder_id`, `track_id`)
- Новое место в плейлисте: `position = max+1`, `added_at = max(сейчас_мс, max(added_at)+1)`, поэтому время в списке не повторяется

**Идентификаторы в `saved.id` и UI**: избранное `pl-favorites`; папка на диске `local-<library_folders.id>`; альбом `album-["Артист","Альбом"]`
(JSON без пробелов); артист `artist-<имя>`; миксы `mix-daily|weekly|releases`.

**Прочее**
- `play_history` (`id`, `track_id` SET NULL, `started_at` сек, `listened_sec` REAL > 0, `source_playlist_id` SET NULL)
- `mixes` (`kind` PK, `updated_at`, `fallback`), `mix_tracks` (`kind`, `track_id`, `position`, `release_date`)
- `disliked_recommendations` (`entity_type` `track|artist`, `key`, `title`, `artist`, `source_id`, `created_at`); PK(entity_type,key).
  Ключ артиста — первое имя до `", "`, trim, нижний регистр. Ключ трека — `<ключ артиста>\u{1f}<название в нижнем регистре>`
- `artist_subscriptions` (`artist_key` UNIQUE, `name`, `deezer_id`, `cover_url`, `subscribed_at`)
- `artist_releases_cache` (`artist_key`, `release_id`, `title`, `cover_url`, `record_type`, `release_date`, `unread`, `discovered_at`), `artist_release_checks` (`artist_key`, `deezer_id`, `checked_at`)
- `lyrics_cache` (`track_id`, `synced_lrc`, `plain_text`, `source`, `updated_at`)
- `settings` (`key`, `value`): `cache_limit_bytes`, `mix_revision`, `eq_enabled`, `eq_preset`, `eq_preamp_db`, `eq_bands_json` (10 чисел),
  `normalization_enabled`, `crossfade_secs`, `gapless_enabled`, `hotkeys_enabled`, `hotkeys_json` (последние два — только ПК)
  - **iOS**: `crossfade_secs` — целые секунды 0…10 (0 — выключено), дробные значения ПК округляются. `gapless_enabled` от него не зависит
  - **iOS**: `loudness_target` — уровень, для которого посчитаны `loudness_gain_db`. На iOS это −14 dBFS RMS, на ПК −17, поэтому поправки
    между версиями не переносятся: экспорт iOS очищает их и удаляет ключ, импорт iOS их не читает
  - **iOS и Android** сохраняют явные отметки альбомов в `liked_album:deezer:<id>` и `liked_album:local:<название>\n<артист>`. Имена для локального ключа нормализуются через `Credits.key`. Значение JSON содержит `title`, `artist` и доступные данные релиза. При переносе отметок в бэкапе сохраняется только публичная обложка Deezer с хостов e-cdns-images.dzcdn.net и cdn-images.dzcdn.net в размере 250×250 без параметров. Отметки не участвуют в sync v1.
  - **iOS**: `playlist_note:<id плейлиста>` — описание, строка JSON в кавычках, до 500 символов. ПК ключ не читает, но хранит и отдаёт в бэкапе
- Плейлист в папке не входит в `saved`; при удалении папки её плейлисты возвращаются в `saved` и в корень

**Триггеры** (других триггеров и view в базе и бэкапе быть не должно)
- `refresh_lyrics` — сменились артист, название или альбом: удалить `lyrics_cache` трека
- `loudness_stale` — сменились `modified` или `resolved_url`: `loudness_gain_db = NULL`
- `mix_exclusion`, `mix_added`, `mix_removed` — изменения, влияющие на миксы: `mix_revision+1` и очистка `mixes`

## 2. Бэкап `.sonebackup`
Один файл SQLite, снятый через `VACUUM INTO`, без аудиокэша (`backup.rs`). Обложки и локальные файлы в него не входят.

**Экспорт ПК**: у кэшированных треков `cached_path=NULL`, `cached_size_bytes=0`, `last_accessed_at=NULL`; проверка целостности;
запись в `<имя>.part`, fsync, переименование. Имя `sone-ГГГГ-ММ-ДД.sonebackup`.

**Проверка при импорте**
1. Только чтение, `trusted_schema=OFF`. `user_version > 7` → `backup_too_new`; `< 1` → `invalid_backup`.
2. `integrity_check(1)` = `ok`, `foreign_key_check` пуст.
3. Копия через `VACUUM INTO`, миграция копии до v7.
4. Все таблицы и колонки эталонной схемы v7 есть в копии (лишние допустимы). Триггеры и view — только из эталона.

**Импорт ПК заменяет библиотеку целиком**: сначала снимок текущей в `library.sqlite3.bak`, затем перенос одной транзакцией.
Свой кэш сохраняется только там, где совпали `id`, `source` и `external_id`. `mix_revision = 1 + max(обоих)`.
Диалог ПК принимает `sonebackup`, `bak`, `sqlite3`.

**iOS сливает бэкап со своей библиотекой** (`BackupImporter.swift`): треки сопоставляются по (`source`,`external_id`) или `file_path`,
плейлисты по `source_url` или `id`; у импортированных плейлистов состав заменяется. Из `settings` берутся `eq_*`, `playlist_note:*`, поддерживаемые дизайны и отметки `liked_album:*`.
Своя обложка `ios:` на телефоне важнее той, что в бэкапе.

**Пути**
- `file_path`, `library_folders.path`, `cover_path`, `custom_cover_path`, `cached_path` на ПК — абсолютные пути Windows. На другом устройстве это метка, а не файл.
- iOS хранит чужие пути с префиксом `pc:`, свои — с `ios:`. При экспорте iOS снимает `pc:`, удаляет папку `ios:Documents`,
  обнуляет `cover_path` и поля кэша (`custom_cover_path` вида `ios:<файл>` остаётся, сама картинка не едет), ставит `modified=''` локальным трекам, чтобы сканер заново прочитал теги и обложку.
- ПК после импорта обнуляет `cover_path` онлайн-треков и `custom_cover_path` плейлистов, если файла нет прямо в своей папке обложек (`covers::recover`).

## 3. Адаптивный фон по обложке
Код: `lib/palette.ts`, `lib/recolor.ts`, `lib/color.ts`, `components/layout/Backdrop.tsx`. Цвет — OKLCH (`l` 0..1, `c`, `h`).

**Палитра** (`dominant`): обложка рисуется в 32×32.
1. Пиксель учитывается при `c ≥ 0.03` и `l ≥ 0.1`, вес `w = c − 0.018`. Веса идут в 36 корзин оттенка, сглаживание `[1,2,3,2,1]`.
2. `main` — кластер ±24° вокруг лучшей корзины: средние `l`, `c` и оттенок по весам.
3. Цветных пикселей ≤ 5 % или `w_main / число пикселей < 0.0016` → обложка серая: все тона графит `(0.5, 0.012, 262°)`, акцента нет.
4. `second` — лучшая корзина дальше 36° от первой, если она > 0.16 от главной.
5. Хрома тонов `c = clamp(main.c · 1.3 · clamp(0.5/main.l, 1, 1.5), 0.045, 0.2)`.
6. Тона: midtone — `main.h`. Второй оттенок (не дальше 62° от главного) идёт в shadow, если `second.l < main.l`, иначе в highlight.
   Тон без второго цвета сдвигается до 10° к 264° (shadow) или к 90° (highlight).

**Профили** (shadow / midtone / highlight): `c = min(тон.c · доля, максимум)`

| Профиль | l | доля c | максимум c | middle |
| --- | --- | --- | --- | --- |
| dark | 0.13 / 0.40 / 0.69 | 0.62 / 1 / 0.72 | 0.09 / 0.175 / 0.13 | 0.36 |
| light | 0.72 / 0.87 / 0.985 | 0.70 / 0.55 / 0.12 | 0.12 / 0.085 / 0.014 | 0.5 |
| stage (плеер) | 0.20 / 0.42 / 0.52 | 0.75 / 1 / 0.9 | 0.10 / 0.17 / 0.15 | 0.5 |

Тёмно-жёлтый (`l < 0.62`, ближе 40° к 92°) сдвигается к янтарю: `h − 12°·(1 + cos(off·π))`, `off` — доля от 40°.

**Перекраска** (`recolor`), один проход:
1. Яркость пикселя `0.2126 R + 0.7152 G + 0.0722 B` по sRGB-значениям; родной цвет отбрасывается.
2. Уровни картинки по копии 96×54: `low` — 0.5-й процентиль, `high` — 99.7-й, `median`. `range = max(0.2, high − low)`, `x = (яркость − low)/range`.
3. `m = clamp((median − low)/range, 0.02, 0.98)`, `bend = clamp(m(1−middle)/(middle(1−m)), 0.15, 3)`, `t = x/(x + bend(1−x))`.
4. Цвет по `t` из таблицы на 256 уровней. `l` и `c` — парабола через значения в 0, 0.5, 1. Оттенок: `away = |2t−1|`,
   `h = h_mid + turn(h_mid, h_край)·away²·(2−away)`. Вне sRGB уменьшается только хрома (`fit`, 9 делений пополам).

Смена трека: ждать 180 мс, затем новый фон проявляется поверх старого за 900 мс. Для «Однотонных» — цвет `t = middle`.
Настройка `adaptive` включена по умолчанию. Эко-режим показывает картинку в родных цветах и без сглаживания.

**Акцент**: оттенок `main`, старт `l` 0.8 (dark) / 0.48 (light), `c = clamp(main.c·1.1, 0.08, 0.17)`; `l` идёт шагом 0.01 (в dark ещё `c·0.97`), пока контраст < 4.9.

**`Hintergrund glätten`** (RU «Сглаживание обоев», EN «Wallpaper smoothing»), ключ `smoothing`, по умолчанию `light`.
Один раз размывает готовую картинку после перекраски; радиус — доля ширины, края рисуются с запасом 3 радиуса.

| Ключ | DE | RU | Радиус |
| --- | --- | --- | --- |
| `off` | Aus | Выкл | 0 |
| `light` | Leicht | Лёгкое | ширина / 1600 |
| `strong` | Stark | Сильное | ширина / 480 |

На iOS и Android фоновые изображения и личные фото автоматически получают лёгкое сглаживание (`light`, длинная сторона / 600).
Настройки сглаживания на телефоне больше нет. В Blockwelt пиксельная графика остаётся резкой.

## 4. Встроенные обои
На iOS и Android во всех стилях кроме Blockwelt первый слот содержит картинку, второй — анимированный вариант, третий — двухцветный градиент. Локальные ключи выбора сохранены. Изображения `studio-*.jpg` совпадают на обеих платформах. Ниже описаны обои ПК.

Код: `lib/wallpapers.ts`, `state/prefs.ts`. Выбор хранится отдельно для каждой темы. Диапазон — 3-й и 97-й процентили яркости, 0..255.

| Ключ | DE | RU | dark | light |
| --- | --- | --- | --- | --- |
| `default` | Standard | Стандартные | `dark.jpeg` 2–60 | `light.jpeg` 199–249 |
| `waves` | 3D-Wellen | 3D-волны | 13–67 | 200–234 |
| `silk` | Flüssige Seide | Жидкий шёлк | 18–79 | 195–237 |
| `geometry` | Geometrie | Геометрия | 37–83 | 186–232 |
| `aurora` | Polarlicht | Сияние | 23–84 | 199–233 |
| `paper` | Papierlagen | Слои бумаги | 9–51 | нет |

- Файлы: `public/wallpapers/<ключ>-<тема>.webp`; копии 1792 px и миниатюры (`-thumb`) в `src/assets/wallpapers/`. Копия берётся, если окну хватает 1792 px.
- Ещё два значения: `plain` (Einfarbig, «Однотонные») и `custom` (Eigenes Foto, «Своё фото»). `paper` в светлой теме → `default`.
- Своё фото: ширина ≤ 3840 и ≤ 3840·2560 пикселей. JPEG в этих пределах хранится без изменений, остальное — JPEG 0.97.
- Линза стекла без перекраски. dark: `high > 150` hard, `> 80` soft, иначе clear. light: `low < 70` hard, `< 130` soft, иначе clear.
  Если для темы вышло hard, а для другой нет — стекло и текст берут токены другой темы. Текст на обоях светлый при `(low+high)/2 < 124`.

## 5. Источники и импорт
**Нормализация ссылок** (`sources/mod.rs`, `spotify.rs`, `ytdlp/metadata.rs`): до 4096 символов, http(s) → https, без порта, логина и фрагмента.
- **Spotify**: `open.spotify.com/{track|playlist|album}/{id}`, `id` — 22 буквы и цифры; допустим префикс `intl-xx` или `embed`; query отбрасывается.
- **YouTube**: `youtube.com`, `www.`, `music.`, `m.`, `youtu.be`. Есть `list` → `https://www.youtube.com/playlist?list=…`,
  иначе видео из `v`, `youtu.be/…`, `/shorts/…`, `/embed/…` → `https://www.youtube.com/watch?v=…`. Символы id: `A-Za-z0-9_-`. Любой другой адрес — `invalid_url`.
- **SoundCloud**: `soundcloud.com`, `www.`, `m.`, `on.`, `api.`, `api-v2.`; query и завершающий `/` отбрасываются.

**Чтение плейлистов**
- Spotify: `https://open.spotify.com/embed/{kind}/{id}` → JSON из `<script id="__NEXT_DATA__">` → `/props/pageProps/state/data/entity`, список `trackList`.
  Длительность в мс. Альбом: у альбома — его название, иначе `album.name`, иначе название трека. Без своей картинки — картинка плейлиста и `generic_cover=1`.
- YouTube и SoundCloud: на ПК yt-dlp `--dump-json`. Пропускаются эфиры, 18+, приватные и удалённые. Без тега артиста `Артист - Название` делится по
  ` - `, ` — `, ` – `; у канала убирается ` - Topic`, у названия YouTube — хвост вида `(Official Video)`.

**Сохранение**: плейлист ищется по `source_url` (нормализованная ссылка или `csv:<имя файла в нижнем регистре>`). Повторный импорт только
добавляет новые треки в конец; название, папка и свои добавления не меняются. Трек — upsert по (`source`,`external_id`), строка не пересоздаётся.
Пустой результат — `empty_import`.

**Exportify CSV** (`csv.rs`): UTF-8 (BOM допустим), до 16 МБ, `""` внутри кавычек, поля с переносами строк. Колонки ищутся без учёта регистра, все обязательны:
- `Track Name`; `Artist Name(s)` | `Artist Names` | `Artists`; `Album Name`
- `Duration (ms)` | `Duration` | `Duration ms` | `Duration_ms`
- `Track URI` | `Spotify URI` | `Spotify Track URI` | `Track ID` — `spotify:track:<id>`, ссылка или сам id

Длительность: `м:сс` / `ч:мм:сс`, иначе мс; число < 10000 в колонке `Duration` — секунды. `;` между артистами → `, `. Трек: `source=spotify`, `generic_cover=1`.
Пустые строки пропускаются, любая неверная — `invalid_csv` на весь файл. Название плейлиста — имя файла.

**ПК** поддерживает ZIP Exportify с методами Store и Deflate, до 16 МиБ на CSV и 64 МиБ суммарно. Каждый непустой CSV становится плейлистом, Liked Songs попадает в избранное и при отдельном импорте.

**iOS**: CSV без единого трека — не `invalid_csv`, а отдельное сообщение (0 треков); в ZIP такие файлы пропускаются и считаются. ZIP из Exportify — каждый CSV как отдельный плейлист (`_` → пробел), файл любимых треков — в избранное, отдельным CSV тоже.
Его имя (без папок, `.csv`, регистра и `(1)`; `_` и `-` = пробел): `liked songs`, `saved tracks`, `favorites`, `my music`, `lieblingssongs`,
`favoriten`, `любимые треки`, `любимые`. Список строк или M3U — ключ
`text:<название в нижнем регистре>`, VK — `https://vk.com/music/playlist/<владелец>_<id>`; песни из них ищутся по названию в Deezer, YouTube и SoundCloud.

**Подбор звука для spotify/deezer** (`cache/resolve.rs`, `ytdlp/candidates.rs`): сохранённый `resolved_url` → поиск YouTube → SoundCloud, до 3 кандидатов на шаг.
- Отсев при разнице длительности > 15 с (и после загрузки). Порядок: число недостающих слов названия и первого артиста,
  чужая версия (`cover, remix, slowed, sped up, live, karaoke`), разница длительности.
- SoundCloud: только все слова на месте, не чужая версия и разница ≤ 6 с.
- Если трек youtube или soundcloud больше не открывается, найденная замена (±25 с) тоже пишется в его `resolved_url`.
  Замена — только адрес, отличный от `source_url`. ПК использует сохранённую замену и проверяет длительность до публикации кэша.

**Обложки** (`sources/covers.rs`), по порядку до первой удачной:
1. Файл `cover_path` уже есть.
2. Spotify с `generic_cover` или без `cover_url`: `thumbnail_url` из `https://open.spotify.com/oembed?url=…`.
3. `cover_url`, если она не общая (или с `i.ytimg.com`).
4. Кадр видео `https://i.ytimg.com/vi/<id>/mqdefault.jpg` — сам трек YouTube или `resolved_url`.
5. Spotify без `resolved_url`: поиск YouTube, кадр лучшего кандидата.

Хосты: `*.ytimg.com, *.sndcdn.com, *.scdn.co, *.spotifycdn.com, *.dzcdn.net`, только https. Размер ≤ 512 КБ, JPEG/PNG/WebP по сигнатуре.
Уменьшенные версии: SoundCloud `-t300x300`, Spotify `ab67616d00001e02` вместо `ab67616d0000b273`. После успеха `generic_cover=0`.
Очередь ПК: 6 видимых и 2 фоновых потока, при `rate_limited` пауза 60 с, один повтор. Локальные треки берут обложку только из тегов.

## 6. Статистика прослушивания
**Запись** (`audio/session.rs`): одна строка `play_history` на запуск трека. `started_at` — момент запуска. `listened_sec` растёт на продвижение позиции вперёд,
перемотка не засчитывается. Сохраняется при паузе, остановке и смене трека; повторно — UPDATE той же строки. Минимума нет, нужно лишь > 0.

**Расчёт** (`db/stats.rs`), период `week` = 7 или `month` = 30 дней:
- Начало — местная полночь `дней − 1` дней назад, сегодня входит. Предыдущий период — столько же дней до него.
- `totalMinutes`, `previousTotalMinutes` — `round(сумма listened_sec / 60)`; `playCount` — число строк.
- `buckets` — все местные дни периода, включая пустые: `round(сек/60)`.
- `topTracks` — 5 треков по числу строк, не по времени.
- `topArtists` — 5 артистов по времени, от 30 с, при равенстве по имени. Совместный трек засчитывается каждому артисту полностью.
  `trackId` — самый слушаемый трек артиста, от него берётся обложка.
- Период `all` — с первой записи, без сравнения с прошлым, среднее — на дни с первой записи. Точка графика — день (до 45 дней),
  7 дней до сегодня (до 300) или календарный месяц. Часы дня — по `started_at`. Серия — местные дни подряд с записью, сегодня может быть ещё пустым.
  Схема и бэкап не меняются.

**Разбор артистов** (`credits.rs`): делят `feat.`, `feat`, `ft.`, `ft`, `featuring` и `, `. ` & `, ` x `, `×` делят, только если одна из частей уже есть в библиотеке
отдельно и ни одна следующая не начинается с `the `. 26 имён-исключений (`Simon & Garfunkel`, `Tyler, The Creator`…) не делятся. Ключ — без регистра и лишних пробелов.

## 7. Оффлайн-кэш
Код: `cache/`. Только онлайн-треки, файл `<cache>/<id>.audio`; временная папка `<id>-<мкс>.part`.
- Лимит `cache_limit_bytes`, по умолчанию 2 ГиБ (2147483648), должен быть > 0. Занято — сумма `cached_size_bytes`.
- **iOS**: автокэш по Wi-Fi заполняет свой кэш избранным и последними треками до 90 % лимита. В базу и бэкап он ничего не пишет
- Попадание: `cached_path` равен ожидаемому пути, обычный файл, размер равен `cached_size_bytes`. Иначе поля кэша обнуляются.
- Публикация: загрузка → проверка (декодируется, перематывается) → fsync → переименование → один UPDATE с `format`, `duration_sec`, `resolved_url`.
- Вытеснение LRU по `last_accessed_at, id`, пока сумма больше лимита. Играющий трек не удаляется: при очистке он получает `last_accessed_at=0` и уходит позже.
- При попадании `last_accessed_at` обновляет только играющий трек, предзагрузка — нет. Предзагружаются 2 следующих трека; загрузка текущего важнее фоновых.
- «Скачать плейлист»: по порядку, затем обложка и текст каждого трека; одна задача за раз, пауза 1 с между загрузками. Лимит и вытеснение действуют и здесь.
- При запуске удаляются `.audio` без записи в базе и `.part` старше 15 минут.
- Тексты: `.lrc` рядом с файлом (≤ 1 МБ) → `lyrics_cache` → LRCLIB `/api/get`, затем `/api/search` (разница ≤ 8 с, синхронные важнее).

## 8. Синхронизация
Протокол, `entity_id`, состав `payload` и правила слияния — `sone-sync/SYNC_PROTOCOL.md`, здесь не повторяются. Файл `.sonebackup` остаётся v7:
ни токена, ни журнала синхронизации в нём нет. Токен хранится только в Keychain / Credential Manager.

Чего нет в базе v7, формат одинаков на всех платформах:
- **pinned_item**, `home/favorites`, `home/playlist/<id>`, `home/station/<id станции>`:
  `{ "target": "playlist", "position": 0, "playlist_id": "<32 hex>" }`, у станции вместо `playlist_id` — `"station": { "id", …поля radio_station }`.
- **radio_station**, `<id станции>`: `{ "name", "stream", "logo", "country", "codec", "bitrate", "tags": [], "added_at" }`. `added_at` в мс, новые сверху.
- **playback_resume**, `current`: `{ "track", "position_sec", "station", "queue": { "list": [{ "track", "playlist_id" }], "order", "index", "shuffle", "repeat" } }`.
  Радио: `station` с `id`. Чужое место предлагается карточкой на Главной и само не играет.

**iOS**
- Метка своего файла — `ios:<путь от папки приложения>`, например `ios:Documents/a.flac`. Треки очереди, которых нет в библиотеке, в `queue` не попадают.
- Изменения находит сравнением библиотеки с журналом (`sync_state`, `sync_files`, `sync_items` в том же файле базы, вне миграций). Экспорт удаляет эти таблицы.
- История от удаления записей на устройстве не стирается на сервере. Чужой `local`-трек, пропавший здесь, tombstone не получает.
- Элемент, который сервер отклонил (`422`, больше 32 КБ), ждёт следующего запуска или кнопки «Синхронизировать сейчас».
