# Визуальный раунд: лобби, песок, жаровни, телеграф, тела и щиты

Три блока правок: превью экранов, окружение арены и «коробочность» бойцов.
Всё, что ниже, реально отрендерено движком — кадры лежат в `docs/shots/` и
обновляются в CI на каждый прогон.

## 1. UI: превью арен и строка режимов

| Что было | Что стало |
|---|---|
| в превью арен попадала «подпись», впечатанная в лист | кроп только по верхней чистой иллюстрации: `PREVIEW_Y = 86`, `PREVIEW_H = 138`, шаг `x = 35 + i * 323` |
| `TextureRect` растягивался по размеру карточки | `expand_mode = EXPAND_IGNORE_SIZE`, `stretch_mode = STRETCH_KEEP_ASPECT_COVERED` |
| четыре карточки режимов вразнобой | один `HBoxContainer`, у каждой `SizeFlags.SIZE_EXPAND_FILL` |

Файлы: `tools/slice_ui_atlases.py` (нарезка), `scripts/ui/LudusMenu.gd`
(строка режимов). Превью теперь `303 × 138` — ровно та полоса листа, где нет
ни рамки, ни подписи.

## 2. Арена: песок и жаровни (`ColosseumBuilder.gd`)

**Песок.** Один диск с `SAND_SHADER`; никаких наложенных пятен, поэтому
з-файтинга нет в принципе.

* база — тёплый охристый (`sand_a`), мягкая крупная промывка по `FastNoiseLite`;
* мелкая процедурная зернистость: два масштаба шума (1.85 и 5.1) + слабая
  «загребающая» рябь `sin(ang * 130 + r * 4)`;
* **чёткие концентрические кольца** вокруг `S · P · Q · R`: радиусы
  `6.5 / 9.05 / 11.5 / 14.2 / 16.8`, ширина `0.026` у широких и `0.009` у
  волосяных, сглаживание по `fwidth(r)` — на любом зуме линия остаётся линией
  и не мерцает;
* кромка арены затемняется к стене (пыль у подножия трибун).

**Жаровни.** Было: квадратные «табуреты». Стало: круглая бронзовая чаша
(`MeshKit.lathe`, 22 сегмента) на трёхногой треноге с копытами, обод-валик,
10 шипов по краю, 7 раскалённых углей и 2 языка пламени внутри, мягкий
`OmniLight3D` (`#ff9a4a`, энергия 2.2, радиус 9.5). Каждая жаровня — один
узел `Brazier<i>`, дети: `Leg0..2`, `Hoof0..2`, `Bowl`, `Rim`, `Spike0..9`,
`Coal0..6`, `Flame0..1`, `Glow`. Итого 4 жаровни на диагоналях, 12 ног,
40 шипов, 28 углей, 4 источника света — всё это проверяется автотестом.
`Arena._animate_fires` качает угли, пламя и энергию света по собственному
`base` каждого узла, поэтому жаровни «дышат» вразнобой.

## 3. Телеграф атаки (`AttackTelegraph.gd` + `MeshKit.gd`)

Плоский красный прямоугольник удалён вместе с шейдером
`shaders/arena_telegraph.gdshader`. Зона — настоящий меш, собранный
`SurfaceTool` с порядком обхода по часовой (Godot считает лицевые грани по
часовой), нормали генерируются `generate_normals()`.

| тип удара | фигура |
|---|---|
| `CONE` — меч, топор, фальката | веер `90°–140°`, внутренний радиус `0.18·R`, толщина кромки `0.20 м` |
| `STRIP` — копьё, трезубец | узкий клин с закруглённым остриём, гребнем и яркой боковой кромкой |
| `CIRCLE` — слэм босса | полный круг с вырезом `0.12·R` и ярким внешним ободом |

Меш лежит на песке в `y = 0.03`, повёрнут на `PI` (модель смотрит в `+Z`).
Материал: `TRANSPARENCY_ALPHA`, `SHADING_MODE_UNSHADED`,
`vertex_color_use_as_albedo = true`, `CULL_DISABLED`, тени выключены.
Вершины несут цвет: заливка `alpha 0.20`, кромка `alpha 0.85` и на четверть
ярче. Прогресс (`set_progress`), вспышка (`strike`) и затухание
(`fade_out(0.15)`) — это `albedo_color.a`, никаких униформ.

Мягкий блик на оружии (`WeaponGlint`) получил радиальную альфа-текстуру
(`Fx.soft_dot()`), поэтому больше не читается как белый квадрат.

## 4. Тела, оружие и щиты

**`MeshKit.gd`** — новый инструментарий: `lathe` (тело вращения по профилю),
`lathe_arc` (изогнутая пластина), `loft` (многосекционный лофт с выпуклостью
спереди/сзади), `prism` (ромбическое сечение по кольцам), `diamond_blade`,
`arc_sector`, `spear_wedge`, `radius_band`.

**Торс и бёдра** (`CharacterRigBuilder.gd`): таз — лофт на 14 секторов,
кираса — лофт на 16 секторов с выпуклостью `0.22` спереди и `0.10` сзади,
две нагрудные рельефные плашки (`SternumRidgeL/R`), пояс `Cingulum` с пряжкой
и заклёпками, 11 кожаных `Pteruges` с бронзовыми наконечниками — они
закрывают тазобедренные шарниры, поэтому в ragdoll нет щелей.

**Конечности:** бедро/голень/плечо/предплечье — сужающиеся лофты вместо
капсул, налокотники и наколенники (`KneeCap`, `Patella`, `ElbowCapL/R`),
поножи радиусом `0.088`.

**Оружие** (`WeaponMeshBuilder.gd`): кинжал, гладиус и двуручник — на
`MeshKit.diamond_blade` (ромбическое сечение, остриё, гарда, навершие),
фальката — один изогнутый клинок (`_curved_blade`, парабола по семи кольцам),
хаста — листовидное остриё с втулкой, трезубец — три зуба на общей втулке.

**Щиты:** парма — купол `lathe` + тор-обод + умбон; скутум — изогнутое
полотно `lathe_arc` (радиус `0.36 м`, дуга `96°`, полувысота `0.43`), обод,
 центральное ребро жёсткости, крылья, умбон и рукоять сзади. Полотно выгибается на `0.55 м`
(проверяется тестом: это не плоская доска).

**Ragdoll** (`Ragdoll.gd`): таблица `JOINT_LIMITS` (°) — таз-грудь `30/20`,
грудь-голова `40/30`, плечо `74/40`, локоть `68/6`, бедро `48/18`,
колено `58/4`; у каждого шарнира мягкие `bias 0.30 / softness 0.90 /
relaxation 1.05`, `angular_damp 1.35`. На каждом шарнире висит кожаный шар
(`JOINT_BALL`), который закрывает стык: труп читается как тело, а не как
рассыпанные капсулы.

## 5. Второй проход детализации

После первого прохода силуэты стали читаемыми, но плоскими, поэтому добавлен
второй слой мелочей — и свет, который их проявляет.

### Шлем (галея)

| узел | что это |
|---|---|
| `Dome` | точеный купол `MeshKit.lathe` (18 секторов), сужается к макушке |
| `Comb` + `Finial` | гребень, на котором держится плюмаж, и бронзовая шишечка |
| `Rim` + 10 × `Rivet<i>` | бровный обод с заклёпками |
| `Brow` | жёсткий козырёк над глазами |
| `FaceMask` | изогнутая пластина `lathe_arc` (132°) с двумя тёмными `EyeSlit` |
| `Grille0..2` | решётка на лице у NPC (у игрока открытое лицо) |
| `NeckGuard` | отогнутый назад назатыльник (изогнутая пластина) |
| `CheekGuardL/R` | нащёчники — две изогнутые пластины по бокам |
| `CrestBase` | бронзовое седло плюмажа |

### Доспех, руки, ноги

* `Collar` — бронзовый воротник, `StrapBuckle0/1` — пряжки наплечных ремней;
* `FlankPlateL/R` — изогнутые боковые пластины кирасы, `CuirassHem` — обод по низу;
* `PauldronRimR/L` — обод по краю наплечника, `Manica0..3` — четыре кожаных
  обруча на руке с мечом (маника);
* `BracerTopR/L`, `BracerCuffR/L`, `WristBandR/L` — бронзовые обручи наручей;
  `ThumbR/L` и `KnucklesR/L` — большой палец и костяшки на кулаке;
* `ThighStrap` + `ThighStud` — ремень на бедре, `GreaveRidge`, `GreaveTop`,
  `GreaveCuff` — ребро и обручи поножи;
* `SandalStrap0..2` и `Toe0..2` — сандалии с ремешками и пальцы на обеих ногах;
* `CapeFold*` — складки плаща, `CapeClasp0/1` — золотые застёжки.

### Оружие и щит

* `GripWrap0..3` — кожаная обмотка рукояти, `Pommel` — точёная головка,
  `Fuller` — приподнятое ребро клинка (у мечей, кинжала и фалькаты);
* шарики на концах гарды, втулка и ребро на листе копья, сауротер
  (пятовый шип) у хасты, бородки на зубьях трезубца;
* щит: 16 заклёпок по ободу пармы, кольцо вокруг умбона, 10 заклёпок и
  эмблема-накладки на скутуме, кожаная окантовка боков.

### Арена и свет

* на стене появились **пилястры** (каждая четвёртая секция) с базой и
  капителью, **карниз** с рядом дентикул, у знамён — кисти по нижнему краю;
* над каждой жаровней поднимается **поток искр** (`GPUParticles3D`, 16 штук,
  аддитивные билборды с радиальной текстурой, градиент от золота к нулю);
* зрители — не капсулы, а фигурки с головой (один `MultiMesh`, слитый меш);
* добавлен **заполняющий свет** со стороны камеры (`Fill`, 0.22, без теней):
  доспех и лица перестали проваливаться в силуэт против солнца.

## 6. Скриншоты

| файл | что видно |
|---|---|
| `docs/shots/01-lobby.png` | превью без «подписи», четыре карточки режимов в один ряд |
| `docs/shots/03-arena.png` | охристый песок с кольцами вокруг `S·P·Q·R`, жаровни на диагоналях |
| `docs/shots/06-rig.png` | крупный план: лофт-торс, птеруги, сужающиеся конечности, изогнутый клинок |
| `docs/shots/07-ragdoll.png` | труп из 11 тел с шарнирами и шарами в стыках |
| `docs/shots/08-telegraph.png` | золотой веер игрока (122°) и красный клин укола |

## 7. Проверки (CI, последний прогон: **266 проверок, 0 падений**)

```
ok  the four mode cards share one row and expand equally (4/4)
ok  lobby draws an artwork for every arena (4)
ok  every arena artwork uses EXPAND_IGNORE_SIZE + KEEP_ASPECT_COVERED (4/4)
ok  the body is lofted: cuirass, pelvis, cingulum, limbs and joint guards are all present
ok  cuirass normals face outward (1.00)
ok  thigh is a smooth tapered loft, not a capsule
ok  the cuirass is a 16-sided multi-ring loft: 384 vertices
ok  the scutum is a curved sheet (bows 0.55 m), not a flat board
ok  the blade has a diamond section (thin in Z) with guard and point
ok  the sand shader paints anti-aliased concentric rings
ok  the old blotchy mottle is gone from the sand shader
ok  four braziers on the diagonals: 4
ok  every brazier is a round bronze bowl: 4
ok  each bowl stands on a three-legged tripod: 12 legs
ok  ten rim spikes on every brazier: 40
ok  each bowl is filled with glowing coals: 28
ok  every brazier casts a warm OmniLight3D: 4
ok  a slashing attack paints an arc sector
ok  the sector is real geometry: 408 vertices
ok  the tell lies on the sand at y = 0.03
ok  the tell is an unshaded alpha material driven by vertex colours
ok  the fill is a soft 0.15-0.25 alpha: 0.20
ok  the outer lip is a bright thin band: 0.85
ok  a thrust paints a narrow spike instead of a fan
ok  a slam paints a full ring
ok  every ragdoll joint carries an explicit limit
ok  the galea has a dome, comb, mask, eye slits, cheek guards and neck guard (0 missing)
ok  the helmet rim is studded with rivets (10)
ok  the cuirass wears a collar, buckles, flank plates and a hem (0 missing)
ok  the sword arm is banded with a four-hoop manica (4)
ok  both feet have sandal straps (6) and toes (6)
ok  both hands have a thumb and knuckles
ok  the hilt has 4 leather wraps, a turned pommel and a blade fuller
ok  the shield face is riveted (16)
ok  every brazier smoulders with ember particles: 4
ok  the wall carries pilasters (14) and a cornice
ok  every spectator is a body with a head, not a bare capsule
```
