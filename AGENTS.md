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
Fixed headers must let scrolling content pass underneath with a progressive blur that fades smoothly into sharp content. Never use an opaque dark strip or a hard clipping edge. Apply this to screens, sheets and menus, including the player, queue, EQ and speed. Keep header controls sharp, readable and tappable. On older devices without blur support use a soft transparency gradient. Check both resting and scrolled states.
Keep the scrolled content fully defocused behind the entire status area, title and tallest control (including the avatar). Start the smooth fade to sharp content only BELOW the bottom edge of that row. Verify the first scroll movement and a high-contrast cover behind the title in every design.
