# Better Pudge - Changelog / История обновлений

Русский | English - [README](README.md) | [Гайд (RU)](FEATURES.md) | [Feature Guide (EN)](FEATURES_EN.md) | [Direct Download](https://github.com/Paradox-IQ/better-pudge/releases/latest/download/pudge_pro.lua)

## v1.0.2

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

## v1.0.1

### Русский
- Исправлено преследование и Hit and Run в комбо: Пудж теперь липнет к цели впритык и не отходит назад в ближнем бою.
- Убрана мёртвая зона между тычками: после завершения замаха Пудж сразу шагает к цели с упреждением по направлению её бега.
- В комбо Пудж больше не застревает перед деревом на прямой к врагу и обходит препятствие через обычный поиск пути.

### English
- Fixed melee chase and Hit and Run in Combo: Pudge now sticks tightly to the target and never steps backward in close range.
- Removed the dead zone between swings: right after attack windup finishes, Pudge immediately steps toward and leads moving enemies.
- In Combo mode, Pudge no longer stalls behind a blocking tree on the straight line and paths around it smoothly.

## v1.0.0

### Русский
- Первый релиз Better Pudge v1.0.0: самостоятельный герой Pudge Pro с умным комбо, точным хуком и автообновлением.
- Точный Meat Hook: 4D-проверка коридора и обход крипов, перехват рывков, выход из зигзага, тайминги под Eul/Astral/TP/Aegis и отмена при уходе цели.
- Комбо (Smart / R First / Q First): Blink в Dismember с защитой от Линки, Лотуса, Mirror Shield и Counterspell, шаг навстречу при притягивании и ранний R.
- Отдельная клавиша хука союзников (без Shard), сейв союзника ультой с Aghanim's Shard, Rot в бою и во время R, авто-Flesh Heap и Анти-Рубик.
- Кликабельные переключатели предметов прямо в инвентаре (ВКЛ/ВЫКЛ), поддержка активных нейтральных артефактов, таймеры в мире и встроенное автообновление.

### English
- First release of Better Pudge v1.0.0: standalone Pudge Pro hero with smart Combo, accurate Meat Hook, and built-in auto-updater.
- Accurate Meat Hook: 4D corridor and creep-edge sniping, dash intercept, zigzag exit prediction, Eul/Astral/TP/Aegis timings, and safe cast-point cancel.
- Combo (Smart / R First / Q First): Blink into Dismember with Linken's, Lotus, Mirror Shield and Counterspell guards, pull-step approach, and early R.
- Dedicated ally Hook hotkey (no Shard required), Aghanim's Shard ally Dismember save, combat and channel Rot, auto Flesh Heap, and Anti-Rubick.
- Clickable ON/OFF inventory item badges, active neutral item support, world countdown timers, and multi-mirror auto-updates.
