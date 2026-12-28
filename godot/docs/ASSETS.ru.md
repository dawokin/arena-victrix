# СТОРОННИЕ ПАКИ: ЧТО ЕСТЬ И ГДЕ ЭТО РАБОТАЕТ

Раунд 45. В проект добавлены три пака (авторы и лицензии — в `CREDITS.md`):

| пак | путь | что внутри |
|---|---|---|
| Obilis — Roman Gladiator 3D Asset Pack | `res://assets/models/obilis_gladiators/` | 31 модель `.glb` (плюс зеркало `.fbx`), 26 albedo-текстур, 4 анимации |
| ShortSolutions — Roman Gladiator 3D Sample Pack | `res://assets/models/shortsolutions_sample/` | сэмпл-пак, **не распространяется** (исключён из git) |
| sownddddd — Ancient Rome Icon Pack | `res://assets/icons/ancient_rome/` | 46 иконок 256×256, цветные и серые копии |

## 1. Инвентарь Obilis (31 модель)

**Оружие и щиты — 8.** `Gladius_Sword`, `Pugio_Dagger`, `Thraex_Sica`,
`Retiarius_Trident` (древко −0.77…1.07 м), `Scutum_Shield` (0.72 × 1.162 × 0.231 м,
выпуклость по +Z), `Thraex_Parmula_Shield` (0.518 × 0.618 м),
`Starter_Wooden_Sword` (рудис 0.779 м), `Starter_Wooden_Shield` (0.544 × 0.767 м).

**Доспехи и шлемы — 14.** `Murmillo_Helmet`, `Thraex_Helmet`,
`Dimachaerus_Helmet`, `Retiarius_Galerus`, `Imperial_Gold_Cuirass`,
`Iron_Lorica_Cuirass`, `Bronze_Shoulder_Plate`, `Leather_Shoulder_Plate`,
`Manica_Arm_Guard`, `Ocrea_Greave`, `Leather_Arm_Wraps`, `Leather_Leg_Wraps`,
`Leather_Chest_Harness`, `Starter_Loincloth`.

**Пропсы арены и виллы — 5.** `Arena_Brazier` (1.514 м), `Atrium_Fountain`
(2.291 × 1.9 м), `Smith_Anvil` (1.072 × 0.969 м), `Training_Palus` (1.158 × 1.905 м),
`Villa_Statue` (1.04 × 2.673 м). Низ у всех — ровно `y = 0`.

**Знамёна и штандарты — 4.** `Banner_Golden_Lion` (1.73 × 3.89 м),
`Banner_Imperial_Eagle` (1.8 × 3.837 м), `Banner_Senate_Laurel` (1.644 × 3.915 м),
`Eagle_Standard` (0.924 × 2.801 м).

**Анимации — 4** (`Animations/*.fbx`): `Anim_DualStrike`, `Anim_ShieldBash`,
`Anim_SlashHeavy`, `Anim_TridentThrust`. Игра не использует скелетные анимации
(бой полностью процедурный, `ProceduralAnimator`), поэтому файлы оставлены
источником референса и в игру не грузятся.

### Чего в паке НЕТ

Тела бойца и `Skeleton3D`. Каждый `.glb` — один статичный `Node3D` с одним
мешем. Поэтому «надеть» доспех на процедурного бойца нельзя: железо живёт на
стойках армарной, а бойцы различаются процедурной бронёй, шлемами и цветом
школы (раунды 40–41). Оружие, щиты и весь реквизит — настоящие модели пака.

## 2. Что где работает

| файл пака | где в игре |
|---|---|
| `Weapons_and_Shields/Gladius_Sword.glb` | меч в руке: игрок и враги с `weapon_id = gladius` (`WeaponMeshBuilder.build_weapon("sword")`) |
| `Weapons_and_Shields/Pugio_Dagger.glb` | кинжал: `twin_blades` (`build_weapon("dagger")`) |
| `Weapons_and_Shields/Thraex_Sica.glb` | кривая сика фракийца (`build_weapon("sica")`) |
| `Weapons_and_Shields/Retiarius_Trident.glb` | трезубец ретиария (`build_weapon("trident")`) |
| `Weapons_and_Shields/Starter_Wooden_Sword.glb` | деревянный рудис болванчиков на полигоне |
| `Weapons_and_Shields/Scutum_Shield.glb` | скутум в левой руке (`build_shield("scutum")`), доска на подставке в Колизее |
| `Weapons_and_Shields/Thraex_Parmula_Shield.glb` | пармула у трезубца/лука, доска на подставке |
| `Weapons_and_Shields/Starter_Wooden_Shield.glb` | деревянный щит на подставке учебного двора |
| `Armor_and_Helmets/*.glb` (все 14) | стойки армарной `ArmourRack*` на трибунах всех арен |
| `Arena_and_Villa_Props/Arena_Brazier.glb` | жаровня декора (`DecorBrazier`) с углями и тёплым светом |
| `Arena_and_Villa_Props/Training_Palus.glb` | тренировочный столб на полигоне и в Тевтобурге |
| `Arena_and_Villa_Props/Smith_Anvil.glb` | кузнечная наковальня (Карфаген, Тевтобург, полигон) |
| `Arena_and_Villa_Props/Villa_Statue.glb` | статуя на подиуме Колизея и в руинах Карфагена |
| `Arena_and_Villa_Props/Atrium_Fountain.glb` | сухой фонтан (Колизей, Карфаген, полигон) |
| `Banners_and_Standards/Banner_Golden_Lion.glb` | знамя на верхнем ярусе Колизея и полигона |
| `Banners_and_Standards/Banner_Imperial_Eagle.glb` | знамя Колизея и Тевтобурга |
| `Banners_and_Standards/Banner_Senate_Laurel.glb` | знамя Колизея, Карфагена, полигона |
| `Banners_and_Standards/Eagle_Standard.glb` | штандарт Тевтобурга и Карфагена |
| `Textures/*_albedo.png` (26) | внутрь `.glb` уже вписаны; отдельные копии — источник для правок |
| `Grayscale_Icons/All_Icons/*.png` (46) | HUD, кошелёк, карточки казармы, лобби — через `PackIcons` и `modulate` |

## 3. Правила, которые держит смоук-тест

* Манифест `scripts/game/PackAssets.gd` — единственный источник путей и размеров:
  длина модели по +Y, смещение хвата, глубина щита, радиус пропса.
* Масштаб оружия считается от игровой длины клинка (`weapon_len`), а не на глаз:
  гладиус 0.85 м модели встаёт в 0.95 м клинка забега.
* Модели, которых в паке нет (`hasta`, `labrys`, `mace`, `bow`, `greatsword`,
  `falcata`, `cestus`), собираются процедурно — как до раунда 45.
* Декор стоит **только** за кольцом боя (`fight_r + 1.0`) и на подставке
  `y = 0.02` — выше песка (`0.0`) и выше разметки (`0.015`), поэтому мерцать
  нечему; коллизий у декора нет вовсе, невидимых стен не появляется.
* Иконки остаются серыми на диске, цвет даёт `modulate`:
  золото `#e6c15c` (оружие, активные слоты), рубин `#d94a3d` (атака, криты),
  сталь-бирюза `#5fa8c4` (защита), серый `#6b655a` (откат).
* Слот `Q` перекрашивается вместе с оружием: `PackIcons.SPECIALS`.
* Чернильный контур (`borderlands_ink`) — полноэкранный проход, поэтому новые
  модели он обводит без правок материалов.

## 4. Чего нет на этой машине

`shortsolutions_sample/` в git не лежит (лицензия запрещает
распространение). `PackAssets` проверяет каждый путь через
`ResourceLoader.exists()` и при отсутствии файла возвращает `null`; вызывающий
код остаётся на процедурном меше. Игра без этих файлов запускается и играет.
