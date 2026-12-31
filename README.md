# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.1.0** (`578705` bytes, SHA-256 `72B337E900E0`)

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

## What's New in v1.1.0 / Что нового в v1.1.0

### Русский
- Усилен контроль удержания и отмены: после ручного STOP или HOLD старое удержание не оживает при открытии меню, отпускание отменяет только собственный шаг, а после хука сохраняется конкретная пойманная цель без переключения по курсору; если ульте осталось менее секунды перезарядки, скрипт дождётся первого доступного тика.
- Улучшены Blink в Dismember и защита от щитов: учитывается пересечение дальностей с безопасной боковой точкой у препятствий, перед ультой повторно проверяются Linken's Sphere, Lotus Orb, Mirror Shield и Counterspell, а снаряд для снятия Линки отслеживается до фактического контакта.
- Уточнён расчёт хука сквозь движущихся умирающих крипов и синхронизация с союзными Atos и Gleipnir; улучшено управление гниением по раздельным порогам здоровья и в невидимости, а бодиблок после хука строго соблюдает режимы Только атака и Выкл.
- Поправлены расход Soul Ring и Bloodstone с проверкой реального дефицита маны и доступного источника урона, резерв маны на хук до физического края и жесты клика по меткам инвентаря с точным восстановлением ролей предметов.
- Усилена защита автообновления: единая проверка принадлежности скрипта, версии, формата и синтаксиса перед записью, сохранение рабочей копии при недоступной автопроверке кода или изменении файла на диске, защита от перезаписи более новой версии и отличающихся дубликатов.

### English
- Hardened hold and cancel ownership: manual STOP or HOLD no longer revives after opening the menu, releasing a key cancels only our own follow-up, the hooked victim stays locked regardless of cursor movement, and Enemy Hook waits for a nearly ready Dismember on landing.
- Improved Blink into Dismember and shield guards: uses exact range intersection with safe side-landing around obstacles, re-checks Linken's Sphere, Lotus Orb, Mirror Shield and Counterspell before R, and tracks Linken's breaker projectiles until contact.
- Refined Hook timing through moving dying creeps and allied Atos or Gleipnir sync; improved Rot direction lead, separate channel vs combat HP thresholds and invisibility safety, and made post-Hook bodyblock respect Attack Only and Off movement modes.
- Fixed Soul Ring and Bloodstone resource checks by verifying actual mana deficit and available damage sources, extended Hook mana reserve to the physical catch edge, and tightened inventory badge click gestures and role restoration.
- Hardened the auto-updater: unified script identity, version, format and syntax checks before writing, safe preservation with manual update guidance when compile verification is unavailable or the local file changed, and protection against overwriting newer builds or differing duplicates.
