# Arena Victrix — Godot 4.4 edition

Полная переработка Arena Victrix на движке **Godot 4.4** (GDScript, Forward+, только
процедурные меши и звук — ни одного внешнего ассета кроме шрифта Inter).
Веб-версия на React/Three.js остаётся в корне репозитория как эталон.

## Быстрый старт

```bash
# 1. Godot 4.4 (нужна именно 4.4)
#    https://godotengine.org/download/linux/
godot --version        # 4.4.stable.official.4c311cbee

# 2. Импорт ресурсов (первый запуск)
godot --headless --path godot --import

# 3. Играть
godot --path godot
```

Готовый Linux-бинарник собирается в CI: вкладка **Actions** → прогон с зелёной
галочкой → блок **Artifacts** → `ArenaVictrix-linux-x86_64`.

## Автотест

```bash
godot --headless --path godot -- --smoke   # SMOKE TEST PASSED, exit 0
```

Рядом с ним три инструмента, которые в CI идут отдельными шагами:

```bash
godot --headless --path godot -- --audit   # смысл таблиц, переводов и путей
godot --headless --path godot -- --bench   # perf: кадр, физика, узлы, память, загрузка

# визуальная регрессия: сравнить свежие кадры с эталоном
xvfb-run godot --path godot --rendering-driver opengl3 --fixed-fps 30 -- --shots
python3 godot/tools/shot_diff.py --baseline godot/docs/shots/baseline \
    --current ~/.local/share/godot/app_userdata/"Arena Victrix"/shots
```

`--bench` пишет `user://perf.txt` (в CI — `.ci/perf.txt`) и сравнивает итог с
`godot/docs/perf/baseline.json`; базу пишет первый прогон. Гейтом служит медиана
кадра и структура сцены (узлы, объекты, память, утечка после возврата в лобби), а
не p95: время шага Godot считает по стенным часам, и вытеснение процесса на общем
раннере даёт p95 в 508 мс при медиане 8. Время дополнительно делится на
`calibration_ms` — фиксированный цикл, который каждый прогон меряет сам.
Под Xvfb тот же замер даёт draw calls, примитивы и видеопамять (там ~4.5 тыс.
вызовов, 1.9 млн примитивов, 160 МБ видео) — `.ci/perf-gl.txt`, без гейтов.

`shot_diff.py` сравнивает кадры с `godot/docs/shots/baseline/` (там `.gdignore`:
эталоны не должны попадать ни в импорт, ни в экспорт), а `--update` обновляет
эталон после осознанной правки. Строго судятся только интерфейсные
кадры (≤ 2 % блоков), боевые — мягко (≤ 20 %): гейт ловит пропавший HUD, чёрный
кадр или уехавшую камеру, а не дрожание листвы.

Тест поднимает настоящую игру: компилирует все скрипты, проверяет шрифт (латиница +
кириллица), проходит лобби, казармы (покупка/возврат), все три арены, спавн/убийство
врагов, деплой волны, геометрию арены, все 9 способностей, буны, опыт, огонь на арене,
паузу, тренировочный режим, сохранение и облик бойцов (оружие в ладони, щит на
предплечье, направление клинка, коленные шарниры, 4 сегмента плаща, сегменты гребня,
позы блока и замаха, положение щита перед грудью, ragdoll на смерть, контактная тень,
дуги HP/стамины, музыкальная система: шины, кроссфейд, сопоставление 19 треков,
ротация боя, громкости в сохранении, нарезка UI-арта: 16 иконок, 15 плашек
казарм, 4 артворка арен, 9 плат HUD, геометрия телеграфа на песке, лофт-тела
гладиаторов, изогнутые щиты, песок с кольцами, треногие жаровни с углями и
искрами, детали шлема/доспеха/обуви и пилястры с карнизом) — 1171 проверка,
`failures: 0`.

## Аудит контента

```bash
godot --headless --path godot -- --audit   # AUDIT PASSED, exit 0
```

Отдельный инструмент, который проверяет не поведение игры, а сами данные:
девять таблиц (уникальные `id`, положительные числа, hex-цвета, `windup +
recover ≤ cooldown`, ссылки между таблицами), 264 пары перевода `RU/EN`
(пустые строки, разные `%s`, кириллица в английской колонке), волны 1–40 на
каждой арене, пути `res://` и ключи `Loc.t("…")` в исходниках. Сегодня это
2441 проверка за ~50 мс. В самой игре тот же аудит открывается клавишей **F9**
(панель поверх любого экрана), в CI — шагом `Audit the content tables`, отчёт
кладётся в `.ci/audit-report.txt`. Все коды находок и способы починки —
`docs/CONTENT_AUDIT.ru.md`.

## Скриншоты

`docs/shots/` — кадры, отрендеренные движком в CI:

| файл | что на нём |
|---|---|
| `01-lobby.png` | лобби, выбор арены |
| `02-barracks.png` | казармы славы |
| `03-arena.png` | бой в Колизее: песок на шейдере, печать `S·P·Q·R`, жаровни, трибуны |
| `04-pause.png` | пауза и настройки |
| `05-overhead.png` | вся чаша Колизея сверху: трибуны, толпа, четыре жаровни |
| `06-rig.png` | крупный план бойцов: галея с гребнем, щит с умбоном, оружие в ладони, суставы и колени |
| `07-ragdoll.png` | ragdoll после смерти: тела и шарниры, труп на песке |
| `08-telegraph.png` | телеграф атаки на песке: багровый круг неперехватываемого удара и бирюзовая парируемая зона |
| `art-01-icons.png` | контрольный лист нарезки: 16 иконок способностей без подписей |
| `art-02-cards.png` | 15 плашек арта карточек казарм |
| `art-03-previews.png` | 4 артворка арен |
| `art-04-hud.png` | 9 плат боевого HUD (эталон пропорций) |

## Структура

```
godot/
├── project.godot            # 1600×900, Forward+, автозагрузки Save/Loc/SFXManager/Music/App
├── export_presets.cfg       # Linux/X11, embed_pck (один файл на выходе)
├── scenes/Boot.tscn         # точка входа
├── scenes/ArenaMain.tscn    # арена-сцена: WorldEnvironment + солнце + камера (FOV 42)
├── scripts/
│   ├── core/                # Boot, SaveManager (user://save_data.cfg), Loc (RU/EN), SFXManager, Music (тематический
│   │                        # директор: скан папки, кроссфейд 1.25 с, шины Music/SFX),
│   │                        # App (роутер экранов)
│   ├── data/                # Upgrades, Locations, Enemies, Arsenal, Waves, Boons, Contracts
│   ├── combat/              # AttackData, EnemyTelegraphComponent, ArmorHeatComponent,
│   │                        # PlayerShieldComponent, AttackTokenManager (autoload Tokens),
│   │                        # ShieldProjectile, AttackPresets,
│   │                        # AttackTelegraph (меш-телеграф на песке)
│   ├── game/                # Run, Arena, Fighter, GladiatorController, Enemy, WaveDirector…
│   │                        # MeshKit (SurfaceTool: лофт, латте, призма, сектор, клин),
│   │                        # CharacterRigBuilder (анатомия гладиатора),
│   │                        # ProceduralAnimator (стойка, бег, трёхфазные удары),
│   │                        # Ragdoll (11 тел + 10 шарниров на смерть),
│   │                        # WeaponMeshBuilder (клинки/древковое/щиты),
│   │                        # ArenaBuilder + ColosseumBuilder (песок на шейдере)
│   ├── ui/                  # Ui + ArenaTheme.tres, UiArt (нарезанные текстуры),
│   │                        # ArenaHUD, LudusMenu, BarracksUI, PauseMenu, LevelUp, GameOver
│   ├── dev/                 # ContentAudit (правила аудита), DevTools (F9 — панель аудита)
│   └── tools/               # SmokeTest.gd (--smoke), ShotTool.gd (--shots), AuditTool.gd (--audit)
├── ArenaTheme.tres          # единая тёмно-золотая тема (#120f0c / #8c672e / #eab308)
├── shaders/                 # health_bar (полоска HP)
├── assets/ui/               # нарезанный арт: source/ (листы), icons/, cards/,
│                            # previews/, hud/ — 75 AtlasTexture + MANIFEST.md
├── assets/fonts/            # Inter 400/600, Latin+Cyrillic, OFL
├── assets/audio/music/      # 19 треков (.ogg) — папка сканируется при старте
├── tools/fix_music_imports.py   # loop=true для тем, loop=false для фанфар
├── tools/fix_sfx_imports.py     # loop=false для всех 13 сухих эффектов
├── tools/slice_ui_atlases.py    # нарезка листов UI-арта в AtlasTexture
└── docs/
    ├── VERIFICATION.ru.md   # подробная инструкция по проверке на Linux
    ├── MUSIC.ru.md          # таблица «трек → состояние», триггеры, громкости
    ├── AUDIO.ru.md          # 13 SFX, пул 6 UI + 8 3D, карта триггеров по файлам
    ├── PARITY.ru.md         # план приведения к оригиналу: тема, имена, сохранение, камера
    ├── COMBAT.ru.md         # телеграфы атак, нагрев брони, щит, токены (схема нод + код)
    ├── CONTROLS.ru.md       # действия InputMap, переназначение клавиш, сейв
    ├── VISUAL.ru.md         # песок, жаровни, меш-телеграф, тела и щиты: что и как сделано
    ├── UI_ART.ru.md         # нарезка пяти листов, карта имён, что подставлено в экраны
    └── PLUGINS.ru.md        # Phantom Camera, WeaponTrail3D, F3-слой, Input Helper: что и где
```

## Управление

`WASD` — движение, `ЛКМ` — комбо из 3 ударов, `ПКМ` — блок/парирование,
`Shift`/`Space` — рывок, `Q` — спецудар, `E`/`R` — способности, `F` — берсерк,
`G` — толчок, `Esc` — пауза.

Это умолчания: пауза → «КЛАВИШИ» (или лобби → «КЛАВИШИ») открывает панель
переназначения. Действия живут в `InputMap` (`Controls.gd`), настройка — в сейве;
подробности — [`docs/CONTROLS.ru.md`](docs/CONTROLS.ru.md).

## Проверка

Полный чек-лист приёмки (установка, бинарник, автотест, сверка экранов со
скриншотами, типовые проблемы) — [`docs/VERIFICATION.ru.md`](docs/VERIFICATION.ru.md).
