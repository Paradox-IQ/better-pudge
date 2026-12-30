# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.0.5** (`546269` bytes, SHA-256 `2814551E109C`)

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

## What's New in v1.0.5 / Что нового в v1.0.5

### Русский
- Переработан движок бодиблока по трёхзонной геометрии: обход с фланга если быстрее цели, разгон и обгон с плеча сбоку и плотный змей по самой дальней из трёх точек перед носом без стопов и задержек.
- Добавлен переключатель Бодиблок после хука в разделе После хука: если ульта недоступна, при удержании Комбо или Хук врага скрипт сам бодиблочит притянутого врага с гниением; в шестерёнке бодиблока доступны стиль (Агрессивный, Оптимальный, Плавный) и безопасные тычки, а Phase Boots откладываются во время блока спереди.
- Убрана задержка включения гниения и Flesh Heap после попадания хуком: гниение включается сразу при входе притягиваемой цели в радиус, а анимация окончания хука больше не стопорит комбо.
- Убраны лишние микрошаги вокруг стоячей цели вплотную после хука.

### English
- Reworked hero bodyblocking with 3-zone angle geometry: flanks behind only when faster, accelerates past the shoulder, and weaves across the enemy path using the farthest of 3 front points without STOP or HOLD orders.
- Added Bodyblock after Hook under After Hook: when Dismember is unavailable, holding Combo or Enemy Hook automatically bodyblocks the pulled enemy with Rot; Bodyblock gear offers style (Aggressive, Optimal, Smooth) and safe hits, and Phase Boots are deferred while blocking in front.
- Removed the post-Hook delay on Rot and Flesh Heap: Rot turns on immediately as the pulled target enters range, and Hook followthrough no longer stalls Combo.
- Removed unnecessary micro-steps around stationary targets in melee range after Hook.
