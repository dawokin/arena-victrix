# Боевые анимации (`res://assets/animations/combat/`)

Эта папка предназначена для локальных `.glb` / `.fbx` анимаций из **Mixamo** или **Quaternius Universal Animation Library (CC0)**, которые будут ретаргетиться в Godot 4.3/4.4 через `BoneMap` → `SkeletonProfileHumanoid`.

## Ожидаемая структура и список файлов

### `sword_shield/` — Меч и щит (`gladius`, `falcata`, `sica`)
- `gladius_slash_light_1.fbx` / `.glb` — быстрый горизонтальный удар
- `gladius_slash_light_2.fbx` / `.glb` — обратный диагональный удар
- `gladius_slash_heavy.fbx` / `.glb` — мощный рубящий удар
- `gladius_thrust.fbx` / `.glb` — колющий выпад
- `falcata_cleave.fbx` / `.glb` — рубящий удар фалькатой
- `shield_bash.fbx` / `.glb` — удар щитом (можно использовать `Anim_ShieldBash.fbx` из пака Obilis)

### `spear/` — Копьё и трезубец (`hasta`, `trident`)
- `hasta_thrust_light.fbx` / `.glb` — быстрый укол копьём
- `hasta_thrust_heavy.fbx` / `.glb` — длинный выпад
- `trident_thrust.fbx` / `.glb` — тройной выпад трезубцем (можно использовать `Anim_TridentThrust.fbx` из Obilis)
- `trident_sweep.fbx` / `.glb` — широкий замах

### `heavy/` — Тяжёлое оружие (`labrys`, `mace`)
- `labrys_overhead.fbx` / `.glb` — удар сверху вниз
- `labrys_spin_cleave.fbx` / `.glb` — круговой разрубающий удар
- `mace_slam.fbx` / `.glb` — сокрушающий удар булавой
- `mace_combo_2.fbx` / `.glb` — второй удар комбо

### `common/` — Общие боевые состояния
- `idle_combat.fbx` / `.glb` — боевая стойка
- `walk_combat.fbx` / `.glb` — шаг в боевой стойке
- `run_combat.fbx` / `.glb` — бег с оружием
- `dodge_roll.fbx` / `.glb` — перекат / уклонение
- `dodge_dash.fbx` / `.glb` — рывок в сторону
- `block_idle.fbx` / `.glb` — удержание блока щитом/оружием
- `block_hit.fbx` / `.glb` — отдача при попадании в блок
- `parry.fbx` / `.glb` — активное парирование (короткий отвод оружия)
- `hit_react.fbx` / `.glb` — получение урона
- `death.fbx` / `.glb` — анимация смерти (до перехода в `Ragdoll.gd` / `PhysicalBone3D`)
- `victory.fbx` / `.glb` — победная поза

## Советы по импорту
- При скачивании из **Mixamo** выбирайте **In Place**, формат `FBX Binary (.fbx)` или без скина (`Without Skin`).
- Инструкция по настройке `Retarget → BoneMap → SkeletonProfileHumanoid` приведена в корневом [`INTEGRATION_GUIDE.md`](../../../../INTEGRATION_GUIDE.md).
