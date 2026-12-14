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

## 6. Раунд 12: обход граней, крышки и сокеты

Три корня «просвечивающего» тела и кривого оружия оказались в математике мешей,
а не в материалах.

### 6.1 Обход треугольников (`MeshKit.gd`)

Godot 4 считает лицевой гранью **обход по часовой стрелке** (документация
`ArrayMesh`/`SurfaceTool`, раздел «Winding order»), то есть
`(b − a) × (c − a)` должен смотреть **от** видимой стороны.

| функция | было | стало |
|---|---|---|
| `lathe` | `a, b, c` и `a, c, d` — векторное произведение смотрело **внутрь**, все тела вращения были вывернуты наизнанку | `a, c, b` и `a, d, c` |
| `_cap` | нижняя крышка выворачивалась (верхняя была верной) | для `faces_up = false` порядок `centre, p1, p0` |
| `loft` | та же ошибка, что у `lathe` | `p00, p11, p01` и `p00, p10, p11` |
| `_ellipse_normal` | мёртвая переменная `grow`, вертикальная составляющая нормали с **обратным знаком** — грудь и спина освещались «изнутри» | тангенс берётся численно из `_ellipse_point`, знак вертикали исправлен |

`loft` теперь закрывает торцы эллиптическими крышками (`_ellipse_cap`,
`cap_bottom`/`cap_top` по умолчанию `true`). Куйраса, таз и бедро — замкнутые
объёмы: шейного отверстия, в которое был виден песок, больше нет (96 вершин с
нормалью ±Y на одной кирасе).

### 6.2 Плечи, стыки и сокеты (`CharacterRigBuilder.gd`)

* наплечник: радиус `0.155 → 0.125`, масштаб `1.30/0.52/1.28 → 1.14/0.58/1.10`,
  центр `±0.045 → ±0.012` по X и `0.045 → 0.048` по Y: нижняя кромка уходит
  внутрь дельтовидного шара (r = 0.108), а не висит над ним;
* второй слой `0.115 → 0.095`, обод `0.176 → 0.140`;
* добавлен кожаный рукав `SleeveL/R` (тор `0.096`) поверх плечевого сустава —
  щели между наплечником и рукой нет ни в одном угле;
* `WeaponMount`/`ShieldMount` заменены на `RightHandSocket` (внутри кисти
  `RightHand`) и `LeftForearmSocket` (внутри `LeftHand`), обе — в центре кулака;
* поворот сокетов **выводится из стойки**: `_socket_basis` инвертирует цепочку
  `RightArm · RightForearm` и решает, куда должны смотреть локальные `+Y` (клинок)
  и `+Z` (плоскость клинка). Никаких магических `WEAPON_PITCH = 90`, которые на
  деле разворачивали клинок назад. Итог: клинок `(−0.09, 0.29, 0.95)` — вперёд и
  на 17° вверх, плоскость клинка смотрит на мечную сторону.

### 6.3 Оружие и щиты (`WeaponMeshBuilder.gd`)

* рукоять (`_grip`) центрирована на начале координат: цилиндр `y ∈ [−0.10, 0.10]`,
  намотки `−0.086 … 0.052`, перекрестье `y = 0.105`, головка `y = −0.128`,
  клинок начинается с `0.125`. Меш `(0,0,0)` — середина рукояти, ровно в кулаке;
* щиты строятся в **одной** системе: рукоять в начале координат, выпуклая
  сторона по `+Z`, верх по `+Y`. `scutum`: полотно сдвинуто на
  `arc_z = 0.12 − 0.36`, поэтому обод лежит на `z = 0`, а вершина дуги на
  `z = 0.12` (раньше полотно висело в 0.36 м от собственного крепления, а умбон и
  заклёпки оставались у груди); `parma`: купол развёрнут на `+Z` (`rotation.x = +90°`).

### 6.4 Щит в бою (`ProceduralAnimator.gd`)

Щит висит в системе **груди**, но поворачивался на `Basis(UP, _shield_yaw)` —
локальный угол без поворота бойца. При стойке −132° доска смотрела на 120° в
сторону от противника, то есть «боком и за плечом». Теперь
`Basis(UP, yaw + _shield_yaw)`: в стойке −12° (доворот к мечной стороне), в
блоке 0° — строго перед центром торса, с подъёмом 5 см и выносом 9 см вперёд.

### 6.5 Жаровни, знамёна и свет

* языки пламени: `0.13–0.18 × 0.42–0.60` → `0.19–0.23 × 0.24–0.32` — высокий
  эмиссивный шар с верхней камеры вытягивался в длинный оранжевый клин;
* искры: подъём `1.55 → 0.75 м/с`, жизнь `1.6 → 1.1 с`, разброс `26° → 40°`,
  гравитация `−0.30 → −0.55`; столб искр больше не выходит за силуэт чаши;
* знамёна висели в `wall_r + 0.1`, то есть **внутри** 0.8-метровой толщины
  стены: наружу торчала только кромка — та самая «длинная плоская красная
  полоска», которую было видно рядом с жаровнями. Теперь они на
  `wall_r − 0.46`, с именами `Banner<i>`, `BannerTrim<i>`, `BannerTassel<i>_<j>`,
  а `wall_r` вынесен в метаданные узла `Colosseum` для автотеста;
* песок: альбедо `#c89654` / `#a87a44` (в шейдере `0.78/0.59/0.33`), солнце
  `0.32 ×` от локации (0.67), `glow` `0.25 → 0.12`, `glow_bloom` `0.05`,
  `glow_hdr_threshold` `1.6 → 1.9`. Песок больше не выгорает в кислотно-жёлтый,
  кольца, `S·P·Q·R` и бойцы читаются контрастно; эмиссии у песка нет.

## 7. Скриншоты

| файл | что видно |
|---|---|
| `docs/shots/01-lobby.png` | превью без «подписи», четыре карточки режимов в один ряд |
| `docs/shots/03-arena.png` | охристый песок `#c89654` с кольцами вокруг `S·P·Q·R`, жаровни на диагоналях без оранжевых «клиньев» |
| `docs/shots/06-rig.png` | крупный план: закрытая кираса, посаженные наплечники, щит перед грудью выпуклой стороной от себя, клинок в правом кулаке |
| `docs/shots/07-ragdoll.png` | труп из 11 тел с шарнирами и шарами в стыках |
| `docs/shots/08-telegraph.png` | золотой веер игрока (122°) и красный клин укола |

## 8. Проверки (CI, последний прогон: **313 проверок, 0 падений**)

> Раунд 13 добавил 35 проверок звука (пул голосов, все 13 `.ogg`, `loop=false`,
> таблицы «оружие → удар», громкость шины `SFX`, карта триггеров и меню-тема).
> Подробности — в `docs/AUDIO.ru.md`.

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

# раунд 12
ok  the cuirass is capped top and bottom, so the neck is not a hole (96 cap normals)
ok  the weapon socket is called RightHandSocket and is parented to the fist
ok  the shield socket is called LeftForearmSocket
ok  weapon is mounted on RightHandSocket inside the right fist
ok  shield is mounted on LeftForearmSocket inside the left fist
ok  the sword is held by the grip: hilt spans -0.15 .. 1.09 m around the fist
ok  the blade points forward and 17° up (dot 0.92, rise 0.30)
ok  the scutum is a curved sheet (bows 0.55 m), not a flat board
ok  the shield faces the enemy, convex side out (dot 0.98)
ok  the shield hangs in front of the torso centre (0.25 m ahead, 0.02 m aside)
ok  the sand albedo is the warm ochre #c89654 (c89654)
ok  the sun and glow no longer blow the sand out (sun 0.67, glow 0.12)
ok  the sand is lit, not emissive
ok  no brazier or body mesh stretches past 3.2 m (worst 0.00 m in none)
ok  banners hang on the inner wall face, not sunk into it (20/20)
```
