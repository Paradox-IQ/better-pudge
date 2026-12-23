# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком и сейвом союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook and Shard save, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.0.1** (`485362` bytes, SHA-256 `9C8F75CD4701`)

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

## What's New in v1.0.1 / Что нового в v1.0.1

### Русский
- Исправлено преследование и Hit and Run в комбо: Пудж теперь липнет к цели впритык и не отходит назад в ближнем бою.
- Убрана мёртвая зона между тычками: после завершения замаха Пудж сразу шагает к цели с упреждением по направлению её бега.
- В комбо Пудж больше не застревает перед деревом на прямой к врагу и обходит препятствие через обычный поиск пути.

### English
- Fixed melee chase and Hit and Run in Combo: Pudge now sticks tightly to the target and never steps backward in close range.
- Removed the dead zone between swings: right after attack windup finishes, Pudge immediately steps toward and leads moving enemies.
- In Combo mode, Pudge no longer stalls behind a blocking tree on the straight line and paths around it smoothly.
