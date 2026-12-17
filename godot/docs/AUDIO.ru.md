# Звук: 13 сухих SFX, позиционные голоса и карта триггеров

Раунд 13. Все эффекты арены — тринадцать готовых OGG-сэмплов, без нарезки и без
сгенерированных тонов. Один автолоад `SFXManager` владеет шиной `SFX`, держит
словарь потоков и пул голосов, а боевые скрипты просят звук по **событию**, а не
по файлу: таблица «оружие → тип удара» живёт в одном месте.

## 1. Что лежит в `res://assets/audio/sfx/`

Ровно тринадцать файлов, ни одного лишнего (ни `slices/`, ни временных дублей —
это проверяет смоук-тест):

| Файл | Когда играет |
| --- | --- |
| `swing_light.ogg` | замах лёгким/средним оружием: гладиус, фальката, хаста, тризубец |
| `swing_heavy.ogg` | замах тяжёлым: лабрис, булава, кувалда, двуручный меч; третий удар серии |
| `hit_slash.ogg` | попадание режущим: гладиус, фальката, лабрис |
| `hit_pierce.ogg` | попадание колющим: хаста, тризубец, стрела/пилум |
| `hit_blunt.ogg` | попадание дробящим: булава, цестус, кувалда; удар по игроку без оружия |
| `hit_backstab.ogg` | удар в спину и критический урон; смерть бойца |
| `net_grapple.ogg` | бросок сети и толчок/захват (G) |
| `shield_block.ogg` | блок щитом (скутум/парма), отказ в покупке |
| `parry_perfect.ogg` | идеальный парир — «зелёный удар» |
| `berserk_dash.ogg` | рывок (Shift/пробел) и берсерк (F) |
| `brazier_burn.ogg` | шипы жаровни, огненные способности, взрыв |
| `crowd_cheer.ogg` | старт волны, зачистка волны, выполненный контракт, рёв трибун |
| `ui_economy.ogg` | покупка в казарме, денарии/лавры, клики по кнопкам меню |

## 2. Автолоад `SFXManager` (шина `SFX`)

* Project Settings → Autoload: `SFXManager="*res://scripts/core/SFXManager.gd"`
  (заменил прежний `Sfx`, старый файл удалён — все вызовы переведены).
* Тринадцать `AudioStreamOggVorbis` грузятся прямо в словарь `_cache`;
  `loop = false` выставляется и в рантайме, и в `.import` (см. § 4).
* Пул **14 голосов** (в рамках требуемых 12–16):
  * 6 × `AudioStreamPlayer` — интерфейс, экономика, меню (не позиционные);
  * 8 × `AudioStreamPlayer3D` — арена: удары, щиты, сети, жаровни, трибуны.
    `unit_size = 7`, `max_distance = 48`, `ATTENUATION_INVERSE_DISTANCE`,
    голоса стоят под `Node3D`-контейнером, позиция берётся из точки события.
* Каждый триггер рандомизирует высоту тона: `pitch_scale = pitch * randf_range(0.94, 1.06)`.
* Дебаунс 28 мс по ключу «звук + точка (0.5 м)»: мультиудар в одном кадре не
  складывается в кашу, а два разных удара в разных точках слышны оба.
* Громкость: шина `SFX` = ползунок «Звуки» (`SaveManager`: `"volume"`, по
  умолчанию 80). `SFXManager.apply_volume()` — единственный владелец шины,
  `MusicManager.apply_volumes()` делегирует ему.

Публичное API:

```gdscript
SFXManager.play(id, db, pitch)              # плоский звук (фолбэк)
SFXManager.play_ui(id, db, pitch)           # интерфейс
SFXManager.play_at(id, pos, db, pitch)      # позиционный голос в арене
SFXManager.weapon_swing_at(weapon_id, pos, db, pitch, combo)
SFXManager.weapon_hit_at(weapon_id, pos, db, pitch)
SFXManager.swing_sound(weapon_id)           # "swing_light" / "swing_heavy"
SFXManager.hit_sound(weapon_id)             # "hit_slash" / "hit_pierce" / "hit_blunt"
SFXManager.hook_buttons(root, db)           # клик на все кнопки поддерева
```

## 3. Карта триггеров по файлам

35 записей в `SFXManager.TRIGGERS`; смоук-тест печатает её в лог
(`.ci/sfx-triggers.txt`) и проверяет, что она покрывает все тринадцать сэмплов.

### GladiatorController
`scripts/game/GladiatorController.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| attack_light | `swing_light` | 3D | -4.0 dB |
| attack_heavy | `swing_heavy` | 3D | -2.0 dB |
| attack_combo_finisher | `swing_heavy` | 3D | -2.0 dB |
| attack_miss | `swing_light` | 3D | -10.0 dB |
| hit_slash | `hit_slash` | 3D | -2.0 dB |
| hit_pierce | `hit_pierce` | 3D | -2.0 dB |
| hit_blunt | `hit_blunt` | 3D | -2.0 dB |
| hit_backstab | `hit_backstab` | 3D | -1.0 dB |
| hit_crit | `hit_backstab` | 3D | -3.0 dB |
| block_absorbed | `shield_block` | 3D | -4.0 dB |
| parry_perfect | `parry_perfect` | 3D | -2.0 dB |
| shove_grab | `net_grapple` | 3D | -3.0 dB |
| net_throw | `net_grapple` | 3D | -2.0 dB |
| dash | `berserk_dash` | 3D | -6.0 dB |
| berserk | `berserk_dash` | 3D | -2.0 dB |
| player_hurt | `hit_blunt` | 3D | -4.0 dB |
| brazier_burn | `brazier_burn` | 3D | -6.0 dB |
| crowd_contract_approval | `crowd_cheer` | 3D | -6.0 dB |
| phoenix_revive | `ui_economy` | 3D | -1.0 dB |

### Enemy
`scripts/game/Enemy.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| block_absorbed | `shield_block` | 3D | -4.0 dB |
| enemy_swing_light | `swing_light` | 3D | -10.0 dB |
| enemy_swing_heavy | `swing_heavy` | 3D | -9.0 dB |
| enemy_hit | `hit_pierce` | 3D | -6.0 dB |
| enemy_ranged_shot | `hit_pierce` | 3D | -6.0 dB |

### Fighter
`scripts/game/Fighter.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| fighter_died | `hit_backstab` | 3D | -3.0 dB |

### Arena
`scripts/game/Arena.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| brazier_burn | `brazier_burn` | 3D | -5.0 dB |
| wave_started | `crowd_cheer` | 3D | -10.0 dB |
| wave_cleared | `crowd_cheer` | 3D | -4.0 dB |
| run_conquered | `ui_economy` | 2D | -2.0 dB |

### WaveDirector
`scripts/game/WaveDirector.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| boss_wave | `crowd_cheer` | 3D | -4.0 dB |
| denarii_gained | `ui_economy` | 2D | -10.0 dB |

### SaveManager
`scripts/core/SaveManager.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| laurels_gained | `ui_economy` | 2D | -8.0 dB |
| purchase_denied | `shield_block` | 2D | -6.0 dB |

### BarracksUI
`scripts/ui/BarracksUI.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| upgrade_purchase | `ui_economy` | 2D | -4.0 dB |

### SFXManager.hook_buttons
`scripts/ui/LudusMenu.gd, scripts/ui/BarracksUI.gd, scripts/ui/PauseMenu.gd, scripts/ui/GameOver.gd`

| Событие | Звук | Пространство | Громкость |
| --- | --- | --- | --- |
| menu_click | `ui_economy` | 2D | -12.0 dB |
## 4. Импорт: `loop=false` у всех тринадцати

`tools/fix_sfx_imports.py` (аналог `fix_music_imports.py`) проходит по
`assets/audio/sfx/*.ogg.import`, ставит `loop=false` и `valid=false`, чтобы
следующий `--import` пересобрал поток. Скрипт падает с кодом 1, если в папке
появился лишний сэмпл, потерялся `.import` или завелась подпапка.

CI: шаг «Force loop=false on the dry SFX» после импорта проекта, отчёт —
`.ci/sfx-imports.txt`; отдельная строка проверяет, что все тринадцать флагов
одновременно равны `loop=false`.

## 5. Музыка меню

* `LudusMenu._ready()` → `Music.play_state(Music.State.MENU)`; в
  `MusicManager` добавлено перечисление `enum State { MENU, LUDUS, … }` и
  `state_name()`, строковые константы сохранены.
* Меню-тема играет зациклено (`MusicManager.set_loop()` форсирует `loop=true`
  для всех «постельных» состояний, джинглы победы/поражения остаются одноразовыми).
* Громкость `Music`-шины берётся из `SaveManager` (`"music_volume"`, 70).
* Web/HTML5: `LudusMenu._input()` на первом клике/клавише вызывает
  `Music.unlock_audio()` — отложенное состояние стартует после жеста.

## 5.1 Раунд 23: почему музыка не слышалась на запуске

Причин было три, и все три — в самом директоре:

| Что было | Что стало |
|---|---|
| один общий `_volume_tween` на всех: `_start_track()` сначала плавно поднимал **новый** плеер, а следующей строкой плавно гасил **старый** — и убивал твин нового. Новый трек оставался на `-60 dB`, то есть формально играл, а в колонках была тишина | **свой твин на каждый плеер** (`Dictionary player → Tween`): гасится только тот плеер, который гасим, входящий доезжает до `BED_DB` |
| сохранённая громкость читалась как проценты, поэтому старое значение `0.7` (доля) превращалось в 0.7 % ≈ `-43 dB` — «музыки нет» | `Music.sanitise_volume()`: любое значение в `(0, 1]` считается долей и умножается на 100; шина и ползунок показывают 70 % |
| если твин всё же не доехал (дерево на паузе, стоп-кадр загрузки), труба оставалась молчать до смены состояния | `Music.ensure_audible()`: проверяет активный плеер и поднимает его до `BED_DB`; вызывается на первом клике/клавише и через 2.25 с после старта. Запуск меню-темы идёт с `force`, поэтому «первый экран = тот же state» больше не глушит музыку |

## 6. Проверки

Раунд 13 добавил 35 проверок в `tools/SmokeTest.gd` (фаза `sfx` и блок
меню-темы):

* 6 плоских + 8 позиционных голосов, все на шине `SFX`, 3D-голоса под `Node3D`;
* ровно 13 `.ogg` в папке, имена совпадают с `TRACKS`, нет подпапок;
* 13 потоков в словаре, каждый — `AudioStreamOggVorbis`, `loop == false`;
* все 13 `.ogg.import` содержат `loop=false`;
* таблицы: `gladius/falcata/hasta/trident → swing_light`, `labrys/mace → swing_heavy`,
  третий удар серии → `swing_heavy`; `gladius/falcata/labrys → hit_slash`,
  `hasta/trident → hit_pierce`, `mace/cestus → hit_blunt`;
* шина `SFX` следует за ползунком (40 → −7.96 dB) и `volume_percent()` читает `Save`;
* позиционный удар встаёт в точку (4, 1, −7), высота тона внутри 0.94–1.06,
  поток — `hit_slash.ogg`;
* `hook_buttons()` вешает клик на кнопку, нажатие играет `ui_economy`;
* неизвестный id молча игнорируется;
* карта триггеров покрывает все 13 сэмплов (35 записей);
* меню: `Music.State.MENU` → `"MENU"`, лобби стартует тему, поток зациклен,
  шина `Music` совпадает с сохранённой громкостью, `unlock_audio()` доступен.
* раунд 23 (3 проверки): наследие `0.7` читается как 70 %, меню-постель
  реально слышна (`> -20 dB`), после `play_state("COMBAT", {force})` новый
  трек доезжает до слышимой громкости (не глушится твином уходящего), а
  искусственно заглушённая постель поднимается через `ensure_audible()`.
