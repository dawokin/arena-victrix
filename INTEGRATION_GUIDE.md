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
**Целевые файлы:** `res://scripts/game/CharacterRigBuilder.gd`, `res://scripts/game/ProceduralAnimator.gd`, `res://scripts/game/Ragdoll.gd`, `res://assets/models/obilis_gladiators/`.

1. **Подготовка файлов:**
   - Разместите `.glb` / `.fbx` анимации в соответствующих подпапках `res://assets/animations/combat/` согласно [README.md](godot/assets/animations/combat/README.md).
2. **Настройка Retarget в Godot 4.3/4.4:**
   - Откройте импорт `.fbx`/`.glb` → вкладка **Import** → **Actions** → **Advanced...**
   - Выберите `Skeleton3D` → включите **Retarget → Bone Map**.
   - Создайте `BoneMap` и назначьте профиль **`SkeletonProfileHumanoid`**.
   - Проверьте, что все ключевые кости (`Hips`, `Spine`, `Chest`, `Neck`, `Head`, `LeftUpperArm`…`RightHand`, `LeftUpperLeg`…`RightFoot`) сопоставлены (зелёные точки).
   - Нажмите **Reimport**.
   - Экспортируйте клипы как `.res` / `AnimationLibrary` (по подпапкам: `sword_shield`, `spear`, `heavy`, `common`).
3. **Сохранение `PhysicalBone3D` / Ragdoll и сокетов рук:**
   - **Не пересоздавайте** иерархию `Skeleton3D` и `PhysicalBone3D` при ретаргете — используйте только `BoneMap` на уровне импорта `AnimationLibrary`.
   - Проверьте, что `BoneAttachment3D` для оружия (`weapon_r` / правая рука) и щита (`shield_l` / левая рука) не сбрасывают свои `bone_name` / `bone_idx`.
   - Для смерти проигрывайте клип `death` только в первой фазе или сразу передавайте управление в `Ragdoll.gd`, отключая `AnimationTree` / `AnimationPlayer` перед `physical_bones_start_simulation()`, чтобы анимация не конфликтовала с физикой.

---

## 3. Проверочный чеклист после интеграции
1. Открыть `godot/project.godot` в Godot 4.3/4.4 и убедиться, что нет ошибок в Output / Debugger (автозагрузки `PhantomCameraManager`, `InputHelper` и GDExtension `debug_draw_3d` инициализируются).
2. Проверить соло-камеру и имитацию коопа (`FollowMode.GROUP`).
3. Проверить срабатывание `WeaponTrail3D` строго в фазе `STRIKE` и переключение цветов (золото / оранжевый / зелёный).
4. Проверить переключение отладочной отрисовки по `F3` в debug-билде.
5. Проверить автоподмену подсказок клавиатура ↔ геймпад через `InputHelper.device_changed`.
