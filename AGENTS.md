# Sone для iOS

Музыкальный плеер на SwiftUI. Разработка идёт на Windows без Xcode, приложение собирает только CI.
Это единственный источник правил для всех ИИ-агентов (Claude Code, Codex CLI, Gemini/Antigravity).

## Язык
- Отвечать всегда по-русски, на каком бы языке ни был вопрос.
- Комментарии в коде и сообщения коммитов — на английском, как в существующем коде.

## Старт сессии и экономия токенов
- Начинать с `AGENTS.md` и `docs/AI_INDEX.md` (все файлы и что в них доступно, до 18 КБ). Затем — только файлы, нужные для задачи.
- `ARCHITECTURE.md` — назначение модулей и связи между ними, читать при необходимости.
  Для задач по темам и дизайну — сразу его раздел «Точки расширения для тем/дизайнов».
- `docs/SHARED_CONTRACT.md` — только при работе с базой, бэкапом, фонами или импортом.
- Не читать `C:\Projects\music-player`, если данные есть в `docs/SHARED_CONTRACT.md`.
- Не сканировать весь проект без необходимости. Искать точечно, большие файлы читать частями.

## Структура
- `Sone/App` — запуск и навигация; `Sone/Core` — логика без экранов; `Sone/SharedUI` — общие компоненты;
  `Sone/Features/<Функция>` — экраны и их сервисы. Новый файл класть в подходящий слой.
- Новые файлы держать до ~250 строк. Больше 280 — делить по смыслу в той же папке (кроме `Strings+*` и `L10nKey`).
- Добавил, перенёс или удалил файл — поправь его строку в `ARCHITECTURE.md` в том же коммите.

## Ограничения сборки
- Никаких сторонних SPM-зависимостей, только системные фреймворки и `libsqlite3`.
- `SWIFT_VERSION` 5.0, минимальная версия iOS 18.0.
- Любой API из iOS 26 — строго под `#if compiler(>=6.2)` и `#available(iOS 26, *)`, с заменой для iOS 18.
- `Sone.xcodeproj` и `Sone/Info.plist` создаёт XcodeGen из `project.yml`. В git их нет, руками не создавать.
  Новые файлы внутри `Sone/` подхватываются сами. Имена файлов должны быть уникальны во всём модуле.
- Структуре с простым `private var x = …` и параметрами нужен явный `init`: старые компиляторы не дают
  вызвать автоматический из другого файла.

## Риски Xcode
Проверка на Windows идёт компилятором 6.4 по заглушкам. Xcode может отказать там, где она прошла:
- Автоматический `init` структуры с `private var x = …` новый компилятор отдаёт другому файлу, старый — нет.
- Заглушки беднее SDK: неоднозначные перегрузки, лимит времени на разбор большого `body` и `Sendable` видит только Xcode.
- Режим языка Swift 5: строгой конкурентности нет, предупреждение о main actor в Swift 6 станет ошибкой. Не копить их.
- `Binding(get:set:)` ловит изолированное состояние. Привязываться к свойству хранилища: `$store.value`.
- `#available` не прячет символ от старого SDK, нужен ещё и `#if compiler(>=6.2)`. Ветка `#else` обязана собираться.
- iOS 18: жест UIKit внутри `ScrollView` спорит с прокруткой. Свайпы — только через `DirectionalPan`.
- В метке `PhotosPicker` и в замыканиях `@Sendable` не вызывать свои методы `View`: они привязаны к main actor.

## Тексты и база
- Каждый текст интерфейса — ключ в `L10nKey` и строка в `Strings+RU`, `Strings+DE` и `Strings+EN`.
  Плейсхолдеры (`%@`, `%d`) во всех трёх языках одинаковые и в одном порядке.
- Схема базы общая с Windows-версией. Готовые миграции `Sone/Core/Database/00x.sql` не менять, только добавлять новую.

## Проверка — обязательна для любого агента перед каждым коммитом
`powershell -File scripts/typecheck.ps1` (по ходу работы быстрее с `-Quick`)
- Нужны 0 ошибок, 0 предупреждений и совпадение ключей RU/DE/EN. Скрипт обновляет и `docs/AI_INDEX.md`: коммитить вместе с кодом.
- Проверка идёт по самодельным заглушкам фреймворков Apple и доказывает только согласованность с ними.
  Новый API сначала добавить в заглушки (`%LOCALAPPDATA%\sone-ios-dev\stubs`), сигнатуру брать из документации:
  `https://developer.apple.com/tutorials/data/documentation/<path>.json`. Угадывать нельзя.
- Интерфейс, звук и фоновое воспроизведение на Windows не проверить. Говорить об этом в отчёте прямо.

## Git
- Работать в `main`. Сборку пользователь запускает сам, вручную через Codemagic.
- После `git push` не ждать и не отслеживать GitHub Actions (`.github/workflows/build-ios.yml` запускается сам).
- Ветку `ci/codemagic-ios` трогать только по запросу: влить в неё `main`, не перезаписывая `codemagic.yaml`.

## Sone UI · iOS and Android
**Startseite vollständig mitscrollen lassen. Begrüßung und Profilbild wandern mit den Kacheln bis aus dem sichtbaren Bereich. Kein fester Header-Rest, keine leere reservierte Fläche nach dem Scrollen, keine Schnittkante unter der alten Titelposition, kein Blur und kein Ersatzschleier oben oder unten. Der anfängliche Sicherheitsabstand darf die Scrollfläche nicht begrenzen. Dieses bestätigte Verhalten bei späteren Design-, Layout-, Performance- oder Navigationsänderungen erhalten. Nur auf ausdrücklichen neuen Nutzerwunsch ändern.**

**Keine Fenster-in-Fenster-Optik. Auf allen Geräten und in allen Designs einschließlich Studio und Vorschauen hat jeder Bereich eine visuelle Ebene. Keine zweite sichtbare Außenkarte, Glasplatte, Kontur oder Schatten um bereits eigenständig gestaltete Elemente. Individuelle Kachelflächen erhalten. Zwischen den Startkacheln bleibt der Hintergrund sichtbar. Zusammengehörige normale Listenzeilen dürfen eine gemeinsame Karte haben. Bei visuellen Änderungen beide Plattformen dauerhaft auf diese Regression prüfen.**

**Querformat ausschließlich im vollständig geöffneten Hauptplayer erlauben. Für alle Designs inklusive Studio und alle Geräteklassen sonst Hochformat anfordern, auch bei Mini-Player, Tabs, Details, Einstellungen und separaten Menüs. Beim Minimieren oder Schließen sofort ins Hochformat zurückkehren. Keine Drehung erzwingen, keine globalen Einstellungen ändern. Systemgrenzen bei großen Displays und Mehrfensterbetrieb respektieren.**

- Keep both screen edges sharp at rest, while scrolling and during navigation. No full-width blur, native scroll-edge effects, darkening, bands or replacement gradients above or below the content. This includes nested pages, sheets, lists, menus, lyrics, queue, EQ, speed and imports.
- Place the initial safe inset inside the scrolling content of root pages including Search and Library. Only genuinely fixed detail controls may reserve space. Before release, independently check scrolling geometry (small drag, title gone, tiles crossing, reverse and last item) and both sharp edges in every design. Do not silently replace a verified reference.
- Never add a broad top overlay to the player. Keep artwork and vinyl sharp to their intended edge. Never blur, fade or darken the space behind, beside or between the floating mini player and tab bar. Keep individual controls' materials inside their own shapes. Reserve scroll space for the final item without painting the inset. Check system scroll-edge effects too.
- Verify rest, first scroll and reverse motion with high-contrast content, portrait on root pages and both orientations on the main player, every design including Studio. Each detail page has one back action and preserves the native back gesture. Visible playback time must follow the actual playback clock from the first frame throughout interactive transitions, independently of artwork and deferred effects.
