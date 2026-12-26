# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком и сейвом союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook and Shard save, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.0.3** (`513667` bytes, SHA-256 `F3FFC372FDBA`)

---

## Download / Скачать

- **Direct Download (Latest):** [`pudge_pro.lua`](https://github.com/Paradox-IQ/better-pudge/releases/latest/download/pudge_pro.lua)
- **Changelog / История обновлений:** [`CHANGELOG.md` (RU + EN)](CHANGELOG.md)
- **Feature Guide / Описание функций:** [English (`FEATURES_EN.md`)](FEATURES_EN.md) | [Русский (`FEATURES.md`)](FEATURES.md)
- **Raw Mirror Fallback:** [`pudge_pro.lua` (raw)](https://raw.githubusercontent.com/Paradox-IQ/better-pudge/main/pudge_pro.lua)

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Heroes -> Hero List -> Pudge Pro` (3 вкладки: **Основные настройки**, **Настройки комбо**, **Настройки панели** / **Main Settings**, **Combo Settings**, **Panel Settings**).
- **RU:** Обязательно **отключите встроенный скрипт Pudge** в Umbrella, чтобы не было конфликтов приказов.
- **EN:** Make sure to **disable Umbrella's built-in Pudge script** to avoid order conflicts.
- **RU:** Встроенный `General -> Kill Stealer` может перебивать атаки или тратить тот же предмет на снятие Linken's Sphere. При конфликтах выключайте главный `Enable` в `General -> Kill Stealer` на время матча.
- **EN:** Built-in `General -> Kill Stealer` may interrupt attacks or spend the same Linken's breaker. If conflicts occur, disable the main `Enable` toggle in `General -> Kill Stealer` during matches.

---

## What's New in v1.0.3 / Что нового в v1.0.3

### Русский
- Добавлен переключатель Предметы при хуке врага (выключен по умолчанию, в разделе Предметы): при удержании клавиши Хук врага применяются выбранные боевые, нейтральные и командные предметы, включая Shiva и Blade Mail во время канала ульты.
- Применение предметов при хуке врага всегда сохраняет ману на Meat Hook и Dismember, учитывает метки ВКЛ/ВЫКЛ в инвентаре, защиту от Линки и отражений и не тратит Blink.
- Переработана защита от Рубика: мгновенное перекрытие гниением срабатывает сразу после реального вылета хука (даже во время полёта, притягивания, комбо или если Рубик в тумане войны/на КД/далеко), без преждевременного срабатывания до замаха, с корректным циклом выкл-вкл если гниение уже активно.
- Доработан экспериментальный бодиблок при преследовании: сужено смещение перед целью, чтобы не оставлять зазор для прохода, добавлен срез траектории по направлению взгляда врага и плавный заход с плеча без спама приказами (по умолчанию остаётся выключенным).

### English
- Added an Items on Enemy Hook toggle (off by default, under Items): while holding Enemy Hook, uses enabled combat, neutral and team items, including Shiva and Blade Mail during Dismember channel.
- Enemy Hook item casting always reserves mana for Meat Hook and Dismember, respects inventory ON/OFF badges and Linken/reflect guards, and never casts Blink.
- Reworked Anti-Rubick: instant Rot flick triggers right on actual Hook launch (even mid-flight, mid-pull, during Combo, or when Rubick is in Fog of War/far away/on short CD), avoids premature pre-cast-point flicks, and properly cycles OFF-ON when Rot is already active.
- Refined experimental chase bodyblocking: tightened front weave so Pudge no longer leaves a pass-through gap, added live facing-angle cut-offs and tighter shoulder overtakes without order flooding (remains off by default).
