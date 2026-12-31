# Better Pudge - Changelog / История обновлений

Русский | English - [README](README.md) | [Гайд (RU)](FEATURES.md) | [Feature Guide (EN)](FEATURES_EN.md) | [Direct Download](https://github.com/Paradox-IQ/better-pudge/releases/latest/download/pudge_pro.lua)

## v1.1.0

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

## v1.0.5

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

## v1.0.4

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

## v1.0.3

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
- Отдельная клавиша хука союзников (без Shard), Rot в бою и во время R, авто-Flesh Heap и Анти-Рубик.
- Кликабельные переключатели предметов прямо в инвентаре (ВКЛ/ВЫКЛ), поддержка активных нейтральных артефактов, таймеры в мире и встроенное автообновление.

### English
- First release of Better Pudge v1.0.0: standalone Pudge Pro hero with smart Combo, accurate Meat Hook, and built-in auto-updater.
- Accurate Meat Hook: 4D corridor and creep-edge sniping, dash intercept, zigzag exit prediction, Eul/Astral/TP/Aegis timings, and safe cast-point cancel.
- Combo (Smart / R First / Q First): Blink into Dismember with Linken's, Lotus, Mirror Shield and Counterspell guards, pull-step approach, and early R.
- Dedicated ally Hook hotkey (no Shard required), combat and channel Rot, auto Flesh Heap, and Anti-Rubick.
- Clickable ON/OFF inventory item badges, active neutral item support, world countdown timers, and multi-mirror auto-updates.
