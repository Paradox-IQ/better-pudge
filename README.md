# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком и сейвом союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook and Shard save, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.0.2** (`497725` bytes, SHA-256 `6463C119CCD5`)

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

## What's New in v1.0.2 / Что нового в v1.0.2

### Русский
- Переработано преследование в комбо: убрано залипание после замаха атаки, Пудж стабильно бежит на опережение и не тормозит на краю удара.
- Улучшена логика тычек на бегу: удар наносится только когда враг рядом и не успеет выйти из зоны гниения за время замаха.
- Исправлено гниение в бою: учитывается реальный радиус касания, убрано преждевременное выключение при погоне, ускорено повторное включение и исправлено выключение после отпускания комбо.
- Добавлен экспериментальный бодиблок при преследовании (выключен по умолчанию, включается в настройках комбо под пунктом Движение).

### English
- Reworked Combo chase: removed backswing movement lockups so Pudge reliably leads fleeing enemies instead of stalling at attack range edge.
- Improved running melee attacks: Pudge only stops to hit when close enough that the target cannot escape Rot during windup.
- Fixed combat Rot toggle: uses real hit reach, stops turning off prematurely mid-chase, re-enables immediately upon re-entering range, and reliably turns off on combo release.
- Added experimental chase bodyblocking (off by default, toggleable in Combo Settings right under Movement).
