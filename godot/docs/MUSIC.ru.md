# Музыкальная система Arena Victrix

Саундтрек лежит в `res://assets/audio/music/` (в репозитории — `godot/assets/audio/music/`,
19 треков, 51 МБ). Ничего не прописано руками в коде: папка сканируется при старте,
каждый `.ogg` относится к игровому состоянию по имени файла. Положили новый трек —
он подхватится на следующем запуске, менять код не нужно.

## 1. Сопоставление: файл → состояние

Таблица печатается самим движком в логе автотеста (`--- soundtrack mapping ---`),
ниже — её реальный вывод.

| Трек | Состояние | Биом (арена) |
|---|---|---|
| `Arena Victrix Prelude.ogg` | `MENU` — главное меню, тихая подготовка | любая |
| `Noble Roman Hero.ogg` | `MENU` — то же, но в Колизее (героическая тема) | Колизей |
| `Training Courtyard.ogg` | `LUDUS` — казармы/лудус, спокойная подготовка | любая |
| `Arena Victrix Combat.ogg` | `COMBAT` — динамичная тема волны | любая |
| `Arena Victrix Combat (Phase 2 Remix - Take 2) 2.ogg` | `COMBAT` | Колизей |
| `Roman Naval Battle.ogg` | `COMBAT` | Колизей |
| `Imperial Palace Duel.ogg` | `COMBAT` | Колизей |
| `Exotic Beast Hunt.ogg` | `COMBAT` | Карфаген (пустыня) |
| `Tavern Mud-Pit Brawl.ogg` | `COMBAT` — драка в таверне | любая |
| `Arena Victrix Boss.ogg` | `BOSS` — выход босса | любая |
| `Barbarian Warlord Boss.ogg` | `BOSS` | Германия (шторм/лес) |
| `Desert Warlord Boss.ogg` | `BOSS` | Карфаген (пустыня) |
| `Nordic Frost Boss.ogg` | `BOSS` | Север/лёд |
| `Final Colossus Boss.ogg` | `BOSS` — финальный колосс | Колизей |
| `Boss Intro Stinger.ogg` | `STINGER` — короткий кью на появление босса (поверх темы) | любая |
| `Nocturnal Ancient Ruins.ogg` | `INTERMISSION` — передышка между волнами | любая |
| `Roman Catacombs.ogg` | `INTERMISSION` | Колизей |
| `Arena Victory Fanfare.ogg` | `VICTORY` — фанфара на экране победы, **без зацикливания** | любая |
| `Arena Defeat Stinger.ogg` | `DEFEAT` — трагическая тема поражения, **без зацикливания** | любая |

`SHOP` (выбор буна между волнами) отдельного трека не имеет и берёт пул
`INTERMISSION` — по брифу это и нужно: «менее напряжённый ambient для драфта».

Боссы распознаются по архетипу (`champion`) и по именам из брифа
(`warlord`, `dune_tyrant`, `storm_chief`, `frost_jarl`, `cinder_colossus`,
`Arena.BOSS_TYPES`), поэтому новый босс в данных автоматически получает тему.

### Как файл попадает в состояние

1. **Явная таблица** `MusicManager.EXPLICIT` — точное имя (в нижнем регистре, без
   `.ogg`). Проверяется первой, поэтому «Roman Naval Battle» — это `COMBAT`,
   хотя в названии есть «naval», а не «battle»-первым-словом.
2. **Ключевые слова** (`STATE_KEYWORDS`) — по словам, а не по подстрокам:
   «colosseum» больше не ловится на ключ «loss» (это была реальная ошибка,
   которую поймал автотест). Порядок важен: `BOSS → STINGER → VICTORY → DEFEAT →
   SHOP → INTERMISSION → MENU → LUDUS → COMBAT`.
3. **Биом** (`EXPLICIT_LOCATION`, затем `LOCATION_KEYWORDS`): `colosseum`,
   `carthage`, `germania`, `frost`, `ash`. Треки биома играют в своей арене,
   общие — в любой; в пул попадают и те, и другие, чтобы ротация не зацикливалась
   на одном файле.
4. Если для состояния нет ни одного трека — пул берётся у «родственного»
   состояния (`LUDUS → MENU`, `SHOP → INTERMISSION`).

## 2. Настройки импорта: зацикливание

* Фоновые темы — `loop=true`, фанфары/поражение/стингер — `loop=false`.
* В `.import` это приводит `tools/fix_music_imports.py` (в CI выполняется сразу
  после импорта проекта, результат складывается в `.ci/music-imports.txt`):

```bash
python3 godot/tools/fix_music_imports.py godot
# soundtrack: 19 tracks, patched=N, already_ok=M, no_import=0
```

* Дополнительно `MusicManager` принудительно выставляет флаг у загруженного
  потока (`set_loop`), так что даже забытый `loop=false` в импорте не даст
  оборванной тишины в бою. Это проверяется автотестом
  («beds are forced to loop», «jingles do not loop»).
* Для работы из редактора есть и `tools/FixMusicImports.gd`
  (`godot --headless --path godot --script tools/FixMusicImports.gd`).

## 3. `MusicManager.gd` — автозагрузка

`project.godot` → `[autoload]` → `Music="*res://scripts/core/MusicManager.gd"`
(после `SFXManager`, до `App`).

* **Библиотека = папка + манифест.** `scan_library()` читает имена из
  `res://assets/audio/music` (снимая суффиксы `.ogg.import` и `.ogg.remap` —
  в собранной игре `DirAccess` показывает только ремап). Если каталог пуст
  (PCK/веб/урезанная сборка), библиотека строится из `MusicManager.MANIFEST`
  — 19 имён, сверяются с папкой отдельной проверкой смоук-теста. Без этого
  в экспорте библиотека была пустой, `pick_track()` возвращал `""`,
  `play_state()` молча ничего не играл — арена оставалась без музыки.
* **Два `AudioStreamPlayer` на шине `Music`** + третий для стингеров. Смена
  состояния = `Tween`-кроссфейд **1.25 с** (EASE_IN_OUT): уходящий уводится в
  −60 дБ и останавливается, приходящий поднимается до −7 дБ (темы) / −4 дБ
  (фанфары).
* Шины: `Music` и `SFX` (в `default_bus_layout.tres`), обе идут в `Master`;
  если файл раскладки потеряется, `MusicManager` создаёт шины в рантайме.
  Пулы `SFXManager.gd` держат шину `SFX`, поэтому ползунок «Звуки» управляет
  только эффектами, а «Музыка» — только музыкой.
* **Громкости сохраняются**: `music_volume` (0–100, по умолчанию 70) и
  `volume` (0–100, по умолчанию 80, ключ оставлен ради совместимости сохранений)
  через `SaveManager.get_setting/set_setting`. Пока тянут ползунок — пишется в
  память, по отпусканию/перезапуску — в файл сохранения.
* **Web/HTML5 (Яндекс Игры)**: браузер не даёт запустить звук без жеста
  пользователя. На web первый запрос состояния ставится в очередь и
  проигрывается по первому клику/нажатию клавиши (`unlock_audio`), а не теряется.
* **Сторож кроссфейда.** После старта трека через `FADE + 0.15 с` проверяется,
  что приходящий голос реально поднялся: если его громкость осталась у
  `-60 dB` (твин убит сменой сцены, паузой или вторым треком в том же кадре),
  он поднимается до целевой вручную. Плюс `ensure_audible()` на первом
  вводе и на таймере после загрузки.
* **Диагностика в консоли** (временно): `[MUSIC] library states=[…]
  stingers=1 source=disk`, `[MUSIC] bus 'Music' -3.10 dB, bed -7.0 dB, fade
  1.25 s`, и строка на каждую смену: `[MUSIC] state=COMBAT track=… bus_db=…
  bed_target=-7.0 played=true loop=true`. Отказ («boss bed still holds»,
  «NO TRACK for this state») тоже печатается, а не проглатывается.
* **`force` в арене.** `Arena._ready()` и боссовая волна просят состояние с
  `force: true`: иначе после забега, закончившегося на `BOSS`, боевая тема не
  встала бы (защита «boss не перебивать»), и новая арена играла бы чужую тему.
* `set_ducked(true)` приглушает тему на 9 дБ, когда открыта пауза.
* Пауза игры не мешает музыке (`process_mode = ALWAYS` у менеджера и плееров).

## 4. Триггеры в сценах

| Где | Когда | Состояние |
|---|---|---|
| `Lobby.gd` (`_ready`) | главное меню | `MENU` |
| `Barracks.gd` (`_ready`) | казармы | `LUDUS` |
| `Arena.gd` (`_ready`) | вход на арену, с `loc` = `colosseum/carthage/germania` | `COMBAT` |
| `WaveDirector.gd` → `Arena.on_wave_started` | старт волны (если босса нет на арене) | `COMBAT` |
| `Arena.spawn_enemy` | в волне появился босс | `BOSS` + `play_stinger("intro")` |
| `Arena.on_fighter_died` | босс убит | `COMBAT` (force) |
| `Arena.on_wave_cleared` | волна зачищена | `INTERMISSION` |
| `Arena.offer_level_up` / `LevelUp.gd` | драфт буна | `SHOP` |
| `Arena.close_level_up` | бун выбран, бой продолжается | `COMBAT` (force) |
| `Arena.finish_run` / `Hud.show_end` / `GameOver.gd` | итоговый экран | `VICTORY` / `DEFEAT` (без цикла) |
| `PauseMenu.gd` | открыта пауза | `set_ducked(true)` |
| `Arena.quit_to_lobby` → `Lobby.gd` | выход в меню | `MENU` |

Ротация боя: при нескольких подходящих треках `pick_track` никогда не выбирает
тот, что играл предыдущим (`_last_track`), — проверено автотестом
(«combat rotation avoids repeats over 8 pulls»).

## 5. Ползунки громкости

* Лобби → «Настройки»: два ползунка, **Музыка** и **Звуки**.
* Пауза → «Настройки»: те же два ползунка.
* Оба показывают проценты и пишут в `SaveGame.settings`.

## 6. Проверка

Автотест (`/tmp/godot-bin --headless --path godot -- --smoke`) — **1171 проверка,
0 падений**; музыкальная фаза (`phase: music`) — **35 проверок**:

```
phase: music
  ok   Music bus exists
  ok   SFX bus exists
  ok   two crossfading players
  ok   both players route to the Music bus
  ok   name mapping: menu / ludus / combat / boss / intermission / shop / victory / defeat
  ok   biome keyword: colosseum / desert
  ok   music folder scan returns a library
  ok   the soundtrack covers MENU … DEFEAT   (7 строк)
  ok   every soundtrack file decodes: 19       (печатается длительность каждого трека)
  ok   beds vs one-shots: 16/3
  ok   the boss intro stinger is picked up
  ok   combat rotation avoids repeats over 8 pulls
  ok   music volume is stored in the save
  ok   play_state switches the active state
  ok   the incoming track is playing
  ok   boss/combat switch takes effect
  ok   crossfade swaps the active player
  ok   the crossfaded track plays
  ok   the outgoing track faded out: -60.0
  ok   beds are forced to loop
  ok   jingles do not loop
```

Кроссфейд проверяется на сгенерированных в самом тесте WAV-потоках, поэтому
тест не зависит от наличия файлов и проверяет именно механику менеджера.
Ротацию и сопоставление — на реальных 19 треках.

Фаза `audio-live` (раунд 33) проверяет то, что видит игрок:

```
phase: audio-live
  ok   the music manifest matches the folder exactly (19 files)
  ok   the manifest alone covers every state []
  ok   entering the arena requests the COMBAT bed (state=COMBAT)
  ok   the combat bed has a stream
  ok   the combat bed is playing
  ok   the bed faded up to -7.0 dB (floor -60)
  ok   a boss wave switches the bed to BOSS
  ok   the boss bed is not overridden without force
  ok   the next arena forces COMBAT back over a stale boss bed
```
