# INTEGRATION_GUIDE.md — Руководство по интеграции плагинов и ассетов в Arena Victrix

Этот документ предназначен для AI-агента (например, на **Arena AI**) или разработчика, который будет подключать добавленные плагины, шлейфы оружия и боевые анимации в проект **Arena Victrix** (`godot/`).

> **Примечание по версии движка:** в `godot/project.godot` указан профиль `4.4` (`Forward Plus`). Все установленные аддоны проверены на совместимость с **Godot 4.3+** (Phantom Camera `v0.9.3.1` — последний релиз ветки 4.3, `v0.9.4+` требует строго 4.4+; Debug Draw 3D `1.4.5`; Input Helper `v4.4.1`).

---

## 1. Установленные плагины, скрипты и их пути

| Инструмент | Путь в проекте | Версия | Тип | Лицензия | Статус в `godot/project.godot` |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Phantom Camera** | `res://addons/phantom_camera/` | `v0.9.3.1` | EditorPlugin + Autoload (`PhantomCameraManager`) | MIT | Включён в `[editor_plugins]` и `[autoload]` |
| **Debug Draw 3D** | `res://addons/debug_draw_3d/` | `1.4.5` | GDExtension (`debug_draw_3d.gdextension`) | MIT | Загружается автоматически (не требует `[editor_plugins]`) |
| **Input Helper** | `res://addons/input_helper/` | `v4.4.1` | EditorPlugin + Autoload (`InputHelper`) | MIT | Включён в `[editor_plugins]` и `[autoload]` |
| **WeaponTrail3D** | `res://scripts/vfx/WeaponTrail3D.gd` | `1.0` | Собственный GDScript (`class_name WeaponTrail3D`) | Project | Подключается как узел в сцене |
| **Структура анимаций** | `res://assets/animations/combat/` | — | Папки `sword_shield/`, `spear/`, `heavy/`, `common/` + `README.md` | — | Готово к наполнению `.glb`/`.fbx` |

**Проверка `godot/project.godot`:**
- В `[autoload]` сохранены все существующие синглтоны (`Save`, `Loc`, `SFXManager`, `Music`, `Tokens`, `App`, `NetworkManager`) и добавлены `PhantomCameraManager` и `InputHelper`.
- В `[editor_plugins]` включены `res://addons/phantom_camera/plugin.cfg` и `res://addons/input_helper/plugin.cfg`.

---

## 2. Пошаговая интеграция в *Arena Victrix*

### 2.1. Phantom Camera — плавная камера, кооп-зум и screen shake
**Целевые файлы:** `res://scripts/game/Arena.gd` (и при желании вынести отдельный узел `CameraRig` / `CameraRig.gd`).

1. **Инициализация хоста камеры:**
   - К основному `Camera3D` арены добавьте дочерний узел `PhantomCameraHost`.
   - Создайте `PhantomCamera3D` (например, `ArenaPCam`) в сцене арены или программно в `Arena.gd`.
2. **Соло-режим (плавное слежение за игроком):**
   - Установите `follow_mode = PhantomCamera3D.FollowMode.SIMPLE` (или `GLUED` + `follow_damping = true`).
   - Назначьте `follow_target = player_node`.
   - Настройте `follow_offset` под текущий топ-даун ракурс арены (например, `Vector3(0, 14, 10)`) и `look_at_target = player_node` либо фиксированный `rotation_degrees`.
3. **Кооп-режим (`NetworkManager` / `ENetMultiplayerPeer`):**
   - При наличии второго активного игрока переключите режим на:
     ```gdscript
     pcam.follow_mode = PhantomCamera3D.FollowMode.GROUP
     pcam.append_follow_targets(player_1)
     pcam.append_follow_targets(player_2)
     pcam.auto_follow_distance = true
     pcam.auto_follow_distance_min = 12.0
     pcam.auto_follow_distance_max = 26.0
     pcam.auto_follow_distance_divisor = 12.0
     ```
   - При выходе/смерти второго игрока верните `FollowMode.SIMPLE` на живого игрока.
4. **Screen shake и зум на критах / парированиях / добиваниях:**
   - Добавьте `PhantomCameraNoiseEmitter3D` как дочерний узел арены или используйте ресурс `PhantomCameraNoise3D` на `pcam.noise`.
   - На крит или парирование вызывайте короткий `emit()` на `PhantomCameraNoiseEmitter3D` с малой длительностью (`0.12–0.2 с`) и затуханием.
   - Для микро-зума на добивании временно меняйте `pcam.fov` через `create_tween()` (например, с базового FOV к `fov - 6.0` и обратно за `0.25 с`) либо переключайте `priority` между `ArenaPCam` и временной `FinisherPCam`.

---

### 2.2. WeaponTrail3D — шлейфы ударов
**Целевые файлы:** `res://scripts/vfx/WeaponTrail3D.gd`, `res://scripts/game/WeaponMeshBuilder.gd`, `res://scripts/game/GladiatorController.gd`, `res://scripts/game/Enemy.gd`.

1. **Точки привязки в `WeaponMeshBuilder.gd`:**
   - При сборке каждого меша оружия добавляйте два `Marker3D`:
     - `TrailBase` (у гарды / начала лезвия)
     - `TrailTip` (у острия / ударной кромки)
   - Сохраняйте их как метаданные (`weapon.set_meta("trail_base", base_marker)`) или возвращайте через структуру.
2. **Подключение `WeaponTrail3D`:**
   - Создайте экземпляр `WeaponTrail3D.new()`, добавьте его в корень бойца или арены (`top_level = true` уже включён внутри скрипта, чтобы шлейф не ехал вместе с телом).
   - Назначьте `trail.base_point` и `trail.tip_point`.
3. **Управление по фазам атаки (`STRIKE`):**
   - В фазе `WINDUP` / `IDLE` / `RECOVERY`: `trail.emitting = false`.
   - В фазе `STRIKE`:
     - Обычный удар: `trail.set_preset_normal()` (золотой)
     - Крит / поджог (`ArmorHeatComponent` / крит-урон): `trail.set_preset_crit()` (оранжевый)
     - Парируемая атака врага (окно `AttackTelegraph` / `EnemyTelegraphComponent`): `trail.set_preset_parry()` (зелёный)
     - Затем `trail.emitting = true`.
   - При прерывании атаки (стан, смерть, парирование) вызывайте `trail.emitting = false` и при необходимости `trail.clear_trail()`.

---

### 2.3. Debug Draw 3D — отладочный слой по `F3`
**Целевые файлы:** `res://scripts/dev/DevTools.gd`, `res://scripts/combat/AttackTokenManager.gd`, `res://scripts/game/ArenaBuilder.gd`.

1. **Переключатель по клавише `F3`:**
   - Добавьте флаг `var debug_draw_enabled: bool = false` в `DevTools.gd`.
   - В `_unhandled_input(event)`: при нажатии `KEY_F3` (если `!OS.has_feature("release")` или включён dev-режим) переключайте `debug_draw_enabled` и при выключении очищайте временную геометрию.
2. **Что отрисовывать в `_process(delta)` при `debug_draw_enabled == true`:**
   - **Жаровни / колеи / зоны опасности (`hazards`):**
     `DebugDraw3D.draw_cylinder(hazard.global_transform, hazard.radius, 0.2, Color.ORANGE_RED)`
   - **Слоты / атакующие токены `AttackTokenManager` (`Tokens`):**
     `DebugDraw3D.draw_sphere(enemy.global_position + Vector3.UP * 2.2, 0.2, Color.RED if has_token else Color.GRAY)`
     и линию до цели `DebugDraw3D.draw_line(enemy.global_position, target.global_position, Color.YELLOW)`.
   - **Углы `Backstab`:**
     рисуйте сектор/два луча позади цели через `DebugDraw3D.draw_line(...)` с углом ±`backstab_half_angle`, чтобы визуально проверять проверку спины.
   - **Хитбоксы оружия / ударов:**
     `DebugDraw3D.draw_sphere(hit_origin, hit_radius, Color.CYAN)` или `DebugDraw3D.draw_box(...)`.
   - В релизных сборках держите вызовы за проверкой `if OS.is_debug_build() and debug_draw_enabled:`.

---

### 2.4. Input Helper (+ опциональные Input Prompts)
**Целевые файлы:** `res://scripts/game/TutorialDirector.gd`, `res://scripts/game/TutorialSteps.gd`, `res://scripts/ui/AbilitySlot.gd`, `res://scripts/ui/ArenaHUD.gd`.

1. **Подписка на смену устройства ввода:**
   ```gdscript
   func _ready() -> void:
       InputHelper.device_changed.connect(_on_device_changed)
       _on_device_changed(InputHelper.device, InputHelper.device_index)

   func _on_device_changed(device: String, _device_index: int) -> void:
       # device: InputHelper.DEVICE_KEYBOARD, DEVICE_XBOX_CONTROLLER, DEVICE_PLAYSTATION_CONTROLLER, ...
       _refresh_prompts(device)
   ```
2. **Отображение актуальных кнопок в `AbilitySlot.gd` и `TutorialDirector.gd`:**
   - Получайте текущую привязку через `InputHelper.get_keyboard_input_for_action(action_name)` или `InputHelper.get_joypad_input_for_action(action_name)`.
   - Используйте `InputHelper.get_label_for_input(event)` для текстового бейджа (`WASD`, `Shift`, `Q`, `G`, `E`, `LMB`, `RMB`, `Esc` / кнопки геймпада).
3. **Опционально — иконки *Kenney Input Prompts*:**
   - При добавлении PNG-иконок положите только используемые кнопки в `res://assets/ui/input_prompts/` и сопоставьте их с `event` из `InputHelper` внутри `AbilitySlot.gd` и `TutorialDirector.gd`.

---

### 2.5. Анимации (`res://assets/animations/combat/`) и Retarget

> **Круг 49 — раздел выполнен, запреты сняты по решению владельца проекта.**
> Раньше здесь стояло жёсткое «не пересоздавать `Skeleton3D`/`PhysicalBone3D`» и
> «клип смерти — только в первой фазе». Оба запрета отменены: анимация имеет
> право владеть костями рига, а смерть — вести тело на всём спуске и передавать
> его рэгдоллу по таймлайну, а не «до первого кадра физики».

**Целевые файлы:** `res://scripts/game/CombatClips.gd`,
`res://scripts/game/Fighter.gd`, `res://scripts/game/CharacterRigBuilder.gd`,
`res://scripts/game/Ragdoll.gd`, `res://tools/make_combat_clips.py`,
`res://assets/animations/combat/`.

1. **Файлы.** В `godot/assets/animations/combat/` лежат четыре `.glb`, каждый —
   `Skeleton3D` на 22 кости + скиннинг-меш + именованные клипы:

   | файл | школа | клипы |
   |---|---|---|
   | `common/humanoid_combat.glb` | все | `idle_combat`, `walk_combat`, `hit_react`, `parry`, `death`, `victory` |
   | `sword_shield/gladius_combat.glb` | меч, кинжал, гладий, фальката | `swing_1`, `swing_2`, `swing_3` |
   | `spear/hasta_combat.glb` | гаста, трезубец, пика | `thrust_1`, `thrust_2`, `sweep` |
   | `heavy/labrys_combat.glb` | лабрис, булава, двуручник | `overhead`, `slam`, `cleave` |

2. **Кости названы по профилю.** Скелет собран из имён
   `SkeletonProfileHumanoid` (`Hips`, `Spine`, `Chest`, `Neck`, `Head`,
   `LeftShoulder`, `LeftUpperArm`…`RightHand`, `LeftUpperLeg`…`RightToes`),
   поэтому ретаргет — это `BoneMap` с профилем `SkeletonProfileHumanoid`, а не
   самодельная таблица. Отображение «кость профиля → узел процедурного рига»
   (`RightUpperArm` → `arm_r`, `RightLowerArm` → `fore_r`, `Chest` → `torso`)
   лежит в `CombatClips.PROFILE_TO_RIG`. **Иерархию `Skeleton3D` пересобирать
   можно** — она собрана генератором именно под профиль.

3. **Стойка и стык с аниматором.** Локальные повороты костей записаны в тех же градусах YXZ, в
   каких живёт риг (`CharacterRigBuilder.STANCE_*`), а нулевой и последний кадр
   каждого клипа — это боевая стойка. Поэтому клип стыкуется с аниматором без
   пересчёта и без рывка.

4. **Подмешивание в бою.** `Fighter._apply_combat_clip()` сэмплирует клип в
   момент, который задаёт FSM (`clip_state()`: замах → `state_t`, удар →
   `windup + state_t`, восстановление/окно комбо → хвост клипа), и подмешивает
   позу с весом, который плавно едет к 1 за ~0.12 с. Вес 0 — чистый аниматор,
   вес 1 — чистый клип: клип ведёт руку, корпус и голову только в окне удара.

5. **Смерть → рэгдолл.** `die()` сначала применяет клип `death` в последней
   трети (`_apply_death_pose()`), и только потом зовёт `RagdollScript.spawn()`.
   Рэгдолл собирается по текущим глобальным трансформам рига, поэтому труп
   падает **из позы клипа**, а не из боевой стойки. `AnimationPlayer` клипов при
   этом не конфликтует с физикой: он живёт на отдельном скрытом инстансе
   glTF-сцены и пишет только в кости этого инстанса, а риг читает позу через
   `CombatClips.apply()`.

6. **Проверка.** `python3 godot/tools/make_combat_clips.py` пересобирает все
   четыре файла из стандартной библиотеки Python (без зависимостей), а
   `gltf-validator` (Khronos) даёт `0 errors / 0 warnings`. В CI это ловит
   `SmokeTest` — фаза `round 49` (см. §3).

7. **Если файлы ещё не импортированы**, `CombatClips.create()` возвращает
   `null`, `clip_weight` остаётся 0, и боец живёт на процедурном аниматоре, как
   до этого раунда. Ничего не падает и не «залипает».

---

## 3. Проверочный чеклист после интеграции
1. Открыть `godot/project.godot` в Godot 4.3/4.4 и убедиться, что нет ошибок в Output / Debugger (автозагрузки `PhantomCameraManager`, `InputHelper` и GDExtension `debug_draw_3d` инициализируются).
2. Проверить соло-камеру и имитацию коопа (`FollowMode.GROUP`).
3. Проверить срабатывание `WeaponTrail3D` строго в фазе `STRIKE` и переключение цветов (золото / оранжевый / зелёный).
4. Проверить переключение отладочной отрисовки по `F3` в debug-билде.
5. Проверить автоподмену подсказок клавиатура ↔ геймпад через `InputHelper.device_changed`.
6. Проверить боевые клипы: четыре `.glb` импортируются как сцены со `Skeleton3D` (22 кости), скином и именованными клипами; в `strike` рука идёт по клипу (`Fighter.clip_name` = `swing_*`/`thrust_*`/…), а в `die()` тело сначала получает позу клипа `death`, и только потом его забирает рэгдолл.
7. Пересобрать клипы генератором (`python3 godot/tools/make_combat_clips.py`) и прогнать `gltf-validator` — ожидается `0 errors / 0 warnings`.
