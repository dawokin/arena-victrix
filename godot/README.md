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

Тест поднимает настоящую игру: компилирует все скрипты, проверяет шрифт (латиница +
кириллица), проходит лобби, казармы (покупка/возврат), все три арены, спавн/убийство
врагов, деплой волны, геометрию арены, все 9 способностей, буны, опыт, огонь на арене,
паузу, тренировочный режим и сохранение — 79 проверок, `failures: 0`.

## Скриншоты

`docs/shots/` — кадры, отрендеренные движком в CI (лобби, казармы, бой, пауза,
вид арены сверху).

## Структура

```
godot/
├── project.godot            # 1600×900, Forward+, автозагрузки Save/Loc/Sfx/App
├── export_presets.cfg       # Linux/X11, embed_pck (один файл на выходе)
├── scenes/Boot.tscn         # точка входа
├── scripts/
│   ├── core/                # Boot, SaveGame, Loc (RU/EN), Sfx, App (роутер экранов)
│   ├── data/                # Upgrades, Locations, Enemies, Arsenal, Waves, Boons, Contracts
│   ├── game/                # Run, Arena, Fighter, Player, Enemy, ArenaBuilder, WaveDirector…
│   ├── ui/                  # Ui (тема), Hud, Lobby, Barracks, PauseMenu, LevelUp, GameOver
│   └── tools/SmokeTest.gd   # headless-интеграционный тест (--smoke)
├── assets/fonts/            # Inter 400/600, Latin+Cyrillic, OFL
└── docs/VERIFICATION.ru.md  # подробная инструкция по проверке на Linux
```

## Управление

`WASD` — движение, `ЛКМ` — комбо из 3 ударов, `ПКМ` — блок/парирование,
`Shift`/`Space` — рывок, `Q` — спецудар, `E`/`R` — способности, `F` — берсерк,
`G` — толчок, `Esc` — пауза.

## Проверка

Полный чек-лист приёмки (установка, бинарник, автотест, сверка экранов со
скриншотами, типовые проблемы) — [`docs/VERIFICATION.ru.md`](docs/VERIFICATION.ru.md).
