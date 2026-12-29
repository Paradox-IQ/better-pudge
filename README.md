# Better Pudge (`Pudge Pro`)

Better Pudge (Pudge Pro) для Umbrella (Dota 2): самостоятельный герой с точным Meat Hook, умным комбо Blink/Hook в Dismember, защитой от Линки и отражений, хуком союзников, Анти-Рубиком, метками инвентаря и автообновлением.

Better Pudge (Pudge Pro) for Umbrella Dota 2: standalone hero with accurate Meat Hook, smart Blink/Hook into Dismember combo, Linken's and reflection guards, ally Hook, Anti-Rubick, inventory badges, and built-in auto-updater.

Latest Version: **v1.0.4** (`534665` bytes, SHA-256 `8CAE41CBCFB8`)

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

## What's New in v1.0.4 / Что нового в v1.0.4

### Русский
- Исправлен расчёт первого столкновения хука с боковыми крипами, отмены разрешённых хуков через другого врага в режиме Хук врага и отмена хука по движущемуся телепорту.
- Устранена отмена чужого телепорта, циклона и действий Dodger старым контролем хука, добавлен пересчёт союзного контроля в замахе и перебор нескольких точек телепорта.
- Исправлены повторы и ложные срабатывания защиты от Рубика, защита ручного гниения при задержке ответа, выключение гниения при открытии меню/чата и повторная попытка выключения.
- Поправлены резерв маны на хук в комбо, выбор общей цели для предметов и хука, проверка восстанавливающейся Линки перед прыжком, условия Soul Ring, гранаты, сосуда, командных предметов и урона с учётом брони.
- Улучшено преследование цели: убрано торможение при сорванном замахе и ложном автоударе, шаг к цели у вышки в комбо не замирает, и не сдаёт назад при встречном беге врага.
- Переключены метки инвентаря на подтверждение отпусканием кнопки мыши, усилена безопасность автообновления (отложенная установка вне матча, проверка синтаксиса и защита копий) и поправлена документация.

### English
- Fixed Hook first-contact collision against side creeps, false cancels of allowed clump-enemy hooks in Enemy Hook mode, and self-cancels on moving teleport targets.
- Prevented stale Hook cast guard from cancelling external teleports, Cyclones or Dodger actions, added windup re-checks for allied control, and added fallback across multiple TP targets.
- Fixed duplicate and false Anti-Rubick Rot flicks, delayed manual Rot ownership, Rot safety-off when opening menu/chat, and retries for dropped Rot OFF orders.
- Fixed independent Hook mana reservation, unified Enemy Hook item/Hook targeting, recovering Linken's check before Blink, Soul Ring/Blood Grenade/Essence Distiller/team item rules, and armor-adjusted lethal checks.
- Improved melee chase: cleared stalled windups and unrequested auto-attack locks, prevented tower freeze on foot approach to R, and prevented backward steps when enemies run toward Pudge.
- Switched inventory badges to key-up confirmation, hardened the auto-updater (deferred out-of-match auto install, syntax check, safe copy handling), and corrected feature docs.
