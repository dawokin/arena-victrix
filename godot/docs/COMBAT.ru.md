# Боёвка: телеграфы атак, нагрев брони, щит и токены

Реактивная система в духе DOOM: The Dark Ages для изометрического гладиаторского
экшена. Всё собрано из узлов-компонентов, которые вешаются на бойца, и из
`Resource`-конфигов атак: новый удар добавляется данными, а не правкой ИИ.

## 1. Дерево нод

### Враг-гладиатор (`Enemy.gd`, создаётся `Arena.spawn_enemy`)

```
Enemy : Fighter                      # тело, аниматор, ragdoll, полоска HP
├── Model                            # процедурная модель (CharacterRigBuilder)
│   ├── Pelvis / Chest / Head …
│   └── RightForearm/Weapon, LeftForearm/Shield
├── HealthPlate                     # квад + shaders/health_bar.gdshader
├── Telegraph : EnemyTelegraphComponent
│   ├── AttackTelegraph : Node3D (меш-сектор на песке, см. §3)
│   └── WeaponGlint  : MeshInstance3D (мягкий аддитивный блик на оружии)
└── ArmorHeat : ArmorHeatComponent
    └── OverheatRing : MeshInstance3D (кольцо-предупреждение)
```

### Игрок (`GladiatorController.gd`)

```
GladiatorController : Fighter
├── Model (щит на левом предплечье, оружие на правом)
├── PlayerRing     : MeshInstance3D   # золотое кольцо на песке
├── PlayerChevron  : MeshInstance3D   # шеврон над шлемом
├── HealthPlate    (скрыт — здоровье показывает HUD)
├── Shield : PlayerShieldComponent    # блок, окно парирования, заряд контрудара
└── (по нажатию Q при заряде) → Arena.fire_shield() → ShieldProjectile
```

### Autoload

```
/root/Tokens : AttackTokenManager     # не больше 3 одновременных замахов
```

## 2. Модули

| Модуль | Файл | Что делает |
|---|---|---|
| `AttackData` | `scripts/combat/AttackData.gd` | `Resource`: тип (`PARRYABLE` `#1CFF85` / `UNPARRYABLE` `#FF2A00`), `windup_duration`, `lock_on_time`, `active_duration`, `recovery_duration`, `damage`, `stagger_damage`, `shape_type` (конус/полоса/круг) и размеры фигуры |
| `EnemyTelegraphComponent` | `scripts/combat/EnemyTelegraphComponent.gd` | FSM `IDLE → WINDUP → LOCKED_ON → ACTIVE → RECOVERY` / `STAGGERED`; красит зону на песке, пульсирует блик на оружии, держит токен, эмитит `telegraph_started`, `attack_locked`, `attack_executed`, `attack_recovered`, `parried` |
| `ArmorHeatComponent` | `scripts/combat/ArmorHeatComponent.gd` | `current_heat` 0…100, остывание `cooling_rate`, нагрев от урона, `albedo`/`emission_energy_multiplier` брони, `is_overheated` + кольцо, `overload()` — AoE-взрыв |
| `PlayerShieldComponent` | `scripts/combat/PlayerShieldComponent.gd` | блок, окно парирования `0.2 с`, разбор входящего удара (`parry`/`block`/`break`/`hit`), заряд контрудара на 4 с, `is_shield_charging` |
| `AttackTokenManager` | `scripts/combat/AttackTokenManager.gd` | пул `max_tokens = 3`, `request_token` / `release_token`, автоочистка мёртвых держателей |
| `ShieldProjectile` | `scripts/combat/ShieldProjectile.gd` | брошенный щит: летит, бьёт первого, у перегретого — детонирует броню |
| `AttackPresets` | `scripts/combat/AttackPresets.gd` | фабрика трёх эталонных атак: `light` (парируемая), `heavy` (полоса, неперехватываемая), `slam` (круг 4.6 м) |

### Как это работает в бою

1. `Enemy.begin_attack()` просит токен и создаёт `AttackData` из своих статов.
2. `WINDUP`: зона растёт (`progress` 0→1), оружие мигает цветом типа атаки.
3. За `lock_on_time` до удара — `LOCKED_ON`: враг перестаёт доворачиваться,
   направление зафиксировано, от удара можно уйти в сторону.
4. `ACTIVE`: урон по дуге/полосе/кругу, окно парирования ещё открыто.
5. `RECOVERY`: токен возвращён, враг наказуем.
6. Парирование в окне → `STAGGERED` + `on_parried()`: атака отменена, токен
   возвращён, враг в стане на 1.1 с.

## 3. Геометрия зоны (`AttackTelegraph.gd`)

Зона — не квад и не шейдер, а настоящий меш, собранный `MeshKit` через
`SurfaceTool` и лежащий на песке в `y = 0.03` (выше з-файтинга, ниже глаз):

| тип атаки | фигура | вызов |
|---|---|---|
| `CONE` (меч, топор, фальката) | веер-сектор 90°–140° с внутренним вырезом | `MeshKit.arc_sector(inner, radius, arc_deg, 34, fill, rim, 0.20)` |
| `STRIP` (копьё, трезубец) | узкий клин с закруглённым остриём и гребнем | `MeshKit.spear_wedge(length, half_width, 0.28, fill, rim)` |
| `CIRCLE` (слэм босса) | полное кольцо с яркой внешней кромкой | `MeshKit.arc_sector(radius * 0.12, radius, 360, 56, …)` |

Вершины несут цвет: заливка `alpha 0.20`, кромка `alpha 0.85` и на четверть
ярче. Материал — `StandardMaterial3D`: `TRANSPARENCY_ALPHA`,
`SHADING_MODE_UNSHADED`, `vertex_color_use_as_albedo`, `CULL_DISABLED`,
тени выключены. Прогресс и вспышка удара — это `albedo_color.a`
(`set_progress(0…1)`, `strike()`, `fade_out(0.15)`), поэтому никаких униформ и
`ShaderMaterial` в кадре нет.

Поворот: `MESH_YAW = PI` — модель смотрит в `+Z`, меш рисуется в `−Z`.

`shaders/health_bar.gdshader` — полоска здоровья: `fill` это ровно `hp/max_hp`.

## 4. Что исправлено в этом раунде

* **Камера статичная и не поворачивается.** Наклон −75° зашит в трансформ один
  раз, `look_at` больше не вызывается; камера только медленно смещается по
  земле (35 % от смещения игрока, не дальше 5.5 м от центра), тряска — чистое
  смещение. Проверка: базис камеры через 0.7 с равен исходному.
* **Игрок выделяется.** Золотое кольцо на песке + золотой шеврон над шлемом
  (у NPC их нет — проверяется тестом).
* **Полоска здоровья врага.** Раньше она масштабировала квад с
  `BILLBOARD_ENABLED`: билборд переписывает базис модели каждый кадр, и
  заливка «уезжала» от реального значения. Теперь заливка — униформа шейдера,
  квад просто наклонён к камере; тест сравнивает `fill` c `hp_fraction()`.

## 4.1 Раунд 24: у способности есть тело, у билда — ранги

| Что было | Что стало |
|---|---|
| 9 способностей [E], клич, толчок и берсерк срабатывали «из ничего»: эффект есть, тела нет — только кольцо на песке | новое состояние бойца **`cast`** (`Fighter.cast_kind` / `cast_time`) и `GladiatorController._cast(kind, time)`: поза на 0.3–0.5 с по тем же трём фазам, что и удар — **виток (0–34 %), выброс (34–62 %), возврат в стойку**; эффект по-прежнему мгновенный, поэтому бой не «залипает» |
| одна поза на все случаи | **14 отдельных поз** в `CAST_POSES`: `burst` — широкий разворот корпуса на 41°, `slam` — замах над головой и удар в землю с просадкой 18 см, `buff` — грудь вверх, руки в стороны, `leap` — поджатые ноги в полёте, `proj` — бросок с замахом, `guard` — щит вперёд и присед, `heal` — рука к груди, `cone` — низкий веер, `bomb` — нижний бросок, `summon` — руки вверх, `shove` — толчок двумя руками, `bash` — таран плечом, `execute` — казнь, `berserk` — рёв |
| способность брали один раз и забывали | **ранги I–III**: та же карта в драфте = ранг; урон **×1.30 / ×1.69**, радиус и длительность **×1.12 / ×1.25**, перезарядка **×0.91 / ×0.82**. Карта драфта показывает `I / III`, `II / III`, `III / III` |
| кривая опыта 55 / 90 / 125 | **48 / 78 / 108**: первые буны приходят быстрее, дальше кривая растягивается |

## 4.2 Раунд 26: таланты меняют правила боя

Прокачка в казармах разделена на два регистра: улучшения поднимают числа,
таланты (`TalentsData.gd`) переписывают правила. Каждый талант владеет одним
событием ниже, и правило спрашивается через `Save.has_talent(id)` в том самом
скрипте, который это событие и производит.

| Событие | Точка входа | Талант |
|---|---|---|
| идеальное парирование | `GladiatorController._check_parry()` → `Arena.parry_shockwave()` | `parry_shockwave` — 1,2 с оглушения, 3,4 м (ур. II — 4,2 м), 20 / 34 урона |
| отражение снаряда щитом | `Projectile.reflect()` | `reflect_fire` — ×1.5 скорости и поджог 9 урона/с на 3 с |
| удар в спину | `GladiatorController._apply_hit_talents()` | `backstab_dash_reset` — рывок в ноль, +15 ярости |
| третье звено серии | `GladiatorController._apply_hit_talents()` | `combo_bleed` — кровотечение 5/7/9 урона/с, 5 с |
| казнь | `GladiatorController._land_execution()` | `execute_berserk_extend` — +1,5 с Берсерка, +15 % HP |
| блок в Берсерке | `PlayerShieldComponent.resolve_hit()` + `GladiatorController._berserk_thorns()` | `berserk_thorns` — блок не ломается, 25/40/55 % урона обратно |
| смерть в жаровне | `Enemy.die()` → `Arena.brazier_explosion()` | `brazier_explosion` — 26 урона и поджог своих в 3 м |
| крит/казнь при толпе > 70 % | `GladiatorController._maybe_crowd_drop()` | `crowd_drops` — 25 % шанс монеты или фляги |
| выполненный контракт | `Run.build_result()` | `double_contract_rewards` — лавры и денарии ×2 |
| смертельный удар | `GladiatorController.die()` | `phoenix_revive` — волна песка 5,5 м, 40 % HP, Берсерк 5 с |

Смерть от огня помечается в `Fighter.take_damage()` (`opts["brazier"]` →
`last_hit_brazier`): и тик жаровни в `Arena._update_hazards()`, и бросок тараном
считаются жаровней. Дропы — отдельная нода `Pickup.gd` (монета/фляга), которую
подбирают ходьбой. Полное описание — `docs/TALENTS.ru.md`.

## 4.3 Раунд 27: таран щитом — это тело, а не проезд

До раунда 27 щит в таране (`state == "bash"`) стоял на месте: скутум был
прибит к грудной клетке жёстким смещением, тело бросалось вперёд, а доска
ехала вместе с ним, не меняя ни позы, ни наклона. Теперь у заряда своя
хореография из трёх долей (`ProceduralAnimator._bash_pose()`):

| доля | окно | что делает тело | что делает щит | что делает меч |
|---|---|---|---|---|
| замах | 0 – 0.34 | вес на заднюю ногу, корпус отворачивается на −0.28 рад, таз садится на 9 см | доска уходит **в плечо** (`shield_drive` < 0, −10 см) | кисть уходит **за щит** (`BASH_WIND_ARM`) |
| удар | 0.34 – 0.64 | бросок корпуса: наклон до +22°, выпад 15 см, плечо вперёд | доска **выбивается вперёд** на `BASH_REACH` = 30 см, встаёт на ребро и **ведёт верхней кромкой** (килевой наклон +20°) | клинок **выходит из-за кромки** (`BASH_HIT_ARM`) |
| возврат | 0.64 – 1 | вес возвращается в стойку | доска **возвращается** к груди | меч приходит домой на такт позже |

`shield_drive` — это не позиция, а **пружина** (`Spring(0, 210, 21)`): если
состояние оборвётся раньше (или игрок врежется), цель становится 0 и скутум
сам доезжает до стойки, без щелчка. На ударе доска **висит на кулаке**: точка
хвата — это origin меша, поэтому скутум доворачивается вокруг руки, которая его
толкает, и кадр физически не может показать щит, улетевший от своей руки.

**Раунд 28: щит больше не сливается с бойцом.** Скутум — это 0.86 м крашеной
бронзы, и у него два способа врасти в тело, оба убраны:

* **килевой наклон в обратную сторону.** Доска наклонялась *верхней кромкой
  назад* (−16°), и её верхний край въезжал в наплечник и шлем. Теперь наклон
  **положительный** (`+20°` на пике): верх ведёт, низ тянется — как и должен
  таран;
* **подход к корпусу.** Центр доски держится не ближе `0.26 м` от оси тела на
  пике удара (`standoff`), а хват вынесен на `+0.10 м` вверх. Нижняя кромка на
  пике — в `0.20 м` от центра бойца, поэтому кираса, ремни и птеруги остаются
  читаемыми рядом со щитом, а не растворяются под ним;
* сама доска сдвинута с грудины на щитовую сторону (`BASH_ASIDE_PUSH` =
  −0.04 м), так что половина нагрудника видна в кадре постоянно;
* на пике доска **развёрнута на 16° от плоскости** (`ram_yaw`): щит, стоящий
  строго плашмя, читается как нарисованный на кирасе, а развёрнутый показывает
  и кромку, и толщину, и плечо, которое его толкает. `GladiatorController.BASH_TIME = 0.28`
совпадает с `ProceduralAnimator.BASH_TIME_ANIM` — лишние 40 мс нужны именно
на возврат; шаг самого тарана уменьшен (19 → 15 м/с), чтобы тело не убегало
от щита, а отброс цели — с 36/26 до 30/22: таран покупает оглушение, а не
дистанцию.

Доска остаётся прибитой к груди, но теперь **едет вместе с телом**: выпад
тянет её вперёд (`BOARD_LUNGE_FOLLOW` 0.8), а наклон корпуса подтягивает её к
кулаку и наклоняет по крену (`BOARD_LEAN_FOLLOW` 0.15, `BOARD_LEAN_PITCH`
0.55) — на рывке (наклон 26°) щит больше не отрывается от плеча.

## 4.4 Раунд 29: серия — это маятник, а не три сброса в стойку

До раунда 29 удар был одним флагом `is_attacking`: замах → удар → `recover`
(короткая пауза) → `idle`. На втором клике рука **возвращалась в стойку** и
начинала заново, поэтому серия читалась как три отдельных взмаха, а клик,
пришедший на 20 мс раньше, просто съедался. Теперь у удара есть явный автомат
из шести состояний (`GladiatorController._tick_attack_state()`, базовый
`Fighter._tick_attack_state()` остаётся для врагов и способностей):

| состояние | окно | что происходит | что видит игрок |
|---|---|---|---|
| `IDLE` | — | стойка, дыхание | клинок в гарде |
| `WINDUP` | 0.10 – 0.16 с (по весу: лабрис дольше, копьё короче) | замах **из той позы, в которой клинок стоит сейчас** | рука уходит в закрут, корпус на 35–50°, вес на 8 см вниз |
| `STRIKE` | 0.06 – 0.09 с | контакт + перелёт за точку удара; хитбокс и лента активны | взрыв на 75 мс, затем инерция |
| `RECOVERY_HOLD` | 0.18 – 0.28 с | **поза держится на конце дуги**, ±2° дыхания | меч не прыгает в гарду: он *стоит* там, куда его принесло |
| `COMBO_WINDOW` | 0.35 – 0.45 с | та же поза; клик — это следующий удар | окно, в котором серия продолжается |
| `RETURN_TO_IDLE` | 0.22 – 0.30 с | `Tween` `TRANS_CUBIC` / `EASE_OUT` уводит кисть, плечо, скрут корпуса и противовес щита домой | мягкий, «тяжёлый» возврат вместо щелчка |

**Стороны.** `combo_side` = `1` (справа налево) или `−1` (слева направо).
Каждый удар серии меняет знак, поэтому второй клик **начинает из конца
предыдущей дуги** и уходит в обратную сторону: непрерывный маятник, без
телепорта меша. Третий удар — завершающий (сверху, `FINISHERS`), он же и
сбрасывает маятник на правую сторону.

**Ввод не съедается.** Клик во второй половине `STRIKE` или в любом месте
`RECOVERY_HOLD` записывается в `attack_buffered` (таймер `CHAIN_BUFFER` =
0.18 с, но пока удар уже идёт к этому клику, намерение держится до своей
очереди) и запускает обратный удар ровно в момент, когда кончается поза.
Клик в `COMBO_WINDOW` бьёт **немедленно**. Клик в `RETURN_TO_IDLE` убивает
твин и начинает замах **с текущего угла руки** — поза берётся из `_from_pose`
в `ProceduralAnimator`, а не из стойки.

**Поза держится, а не замирает.** `ProceduralAnimator._attack_pose()` для
`recovery_hold`/`combo_window` отдаёт край дуги (`ea`/`ef`/`et` — контакт плюс
`FOLLOW_*`), а `_arms()` добавляет к нему ±2° инерции на кисть и предплечье:
клинок живёт, но не начинает новый взмах. `RETURN_TO_IDLE` — прямая смесь
края дуги и стойки по `return_t`, который и ведёт твин (кривая уже сглажена
`EASE_OUT`, поэтому прерывание можно резать в любой точке).

## 5. Проверки (CI: **538 проверок, 0 падений**)

```
phase: telegraph
  ok  light attack is parryable emerald #1CFF85
  ok  heavy attack is unparryable crimson #FF2A00
  ok  boss slam is a wide circle
  ok  parry window opens in the last stretch of the wind-up
  ok  token pool caps concurrent wind-ups at 3
  ok  a fourth attack is refused / released token can be taken again
  ok  enemy carries telegraph + armour heat
  ok  telegraph begins with a token / enemy holds an attack token while winding up
  ok  ground telegraph zone is shown
  ok  state WINDUP while winding up / zone fill progress grows: 0.50
  ok  zone uses the parryable colour
  ok  direction locks before the blow / blow lands in the active window
  ok  recovery returns the token
  ok  parry lands inside the window / a parry staggers the attacker
  ok  stagger releases the token / unparryable attack refuses the parry
  ok  player has a shield component / pressing block opens the parry window
  ok  parryable hit is parried / a parry charges the counter
  ok  unparryable hit breaks the block
  ok  armour heat accumulates / armour overheats at 100
  ok  overheated enemy has a warning ring / shield impact vents the overheated armour
  ok  damaged shield can be thrown / armour overload AoE runs without errors
  ok  player has a gold ground ring / player has a floating chevron
  ok  camera never rotates (static view) / camera only drifts slightly
  ok  enemy health bar matches hp: 0.50 vs 0.50 / damaged enemy shows its bar
```

Скриншот `docs/shots/08-telegraph.png`: неперехватываемая атака (багровый круг,
`progress = 0.77`) на песке — рядом видна бирюзовая парируемая зона.

> Замечание: DOF и SSAO включаются только на Forward+ (десктопная сборка).
> CI снимает скриншоты на OpenGL/Compatibility, поэтому в кадрах их нет —
> в логе рендера это предупреждение видно явно.
