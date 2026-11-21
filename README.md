# ARENA VICTRIX

3D top-down gladiator combat game built with React, TypeScript, Three.js and Vite.

**Status:** pre-release prototype/demo. An Electron desktop shell and Linux x64 unpacked build are in place; the packaged app has been opened to its lobby locally. This is not yet a Steam-ready release.

## Requirements

- Node.js 22.12 or newer (tested with 22.23.5)
- npm 10 or newer

## Как запустить (важно)

`index.html` в корне — это **исходник Vite**, он ссылается на `/src/main.tsx`, который браузер не умеет выполнять. При двойном клике будет белая страница. Запускайте так:

- Windows: двойной клик по `play.bat`; Linux/macOS: `./play.sh` (сами ставят зависимости, поднимают dev-сервер и открывают браузер)
- или `npm ci && npm run dev` и открыть http://localhost:5173
- или `npm run build` и открыть `dist/index.html` двойным кликом (одиночный самодостаточный файл)

## Управление: прицеливание

- Курсор мыши пересчитывается в точку на арене **каждый кадр**, поэтому при беге камера не «уводит» прицел в сторону.
- Рывок копьём (Shift) всегда идёт строго к курсору, независимо от WASD и от того, куда смотрит персонаж; перекат (остальное оружие) идёт по WASD.
- Во время рывка/переката персонаж проходит сквозь тела (копьё пробивает), удар проверяется по пути движения, а у стены рывок скользит вдоль неё.

## Удар и движение

- Движение никогда не блокируется ударом. Как только прошёл сам «удар» анимации, любое нажатие WASD обрывает фазу восстановления (оружие плавно возвращается в стойку бега).
- Шаг вперёд при ударе (выпад) работает полностью только с места; на бегу он слабый и не тянет персонажа к курсору против его движения.

## Способности и анимации

- Все способности имеют полноценные позы: подготовка → действие → восстановление (пилумы: замах и бросок с выпадом; вихрь: присед, раскрытые руки и вытянутый клинок; боевой клич: вдох, грудь колесом, удар кулаком вниз; сейсмический прыжок: присед, полёт с наклоном, тяжёлое приземление; сбор союзников: клинок в небо и взмах). Щит при ударе щитом выбрасывается вперёд.
- Позы накладываются без накопления (`clearCastPose`/`applyCastPose` в `rig.ts`), наклоны и перекаты работают вокруг осей тела, а не мира.
- Вихрь наносит второй настоящий удар (45% урона) на середине оборота. Пилумы оставляют светящийся след и проверяются по всему пути полёта.
- Анимации (удар, способность, перекат, рывок) теперь хранятся отдельно для каждого бойца и передаются партнёру в снимке мира: в кооперативе и дуэли оба видят анимации друг друга.
- Перекат — кувырок вперёд через бёдра (раньше «бочка» вбок вокруг стоп), поза рывка копья не затягивается дольше самого рывка.
- Прыжок теперь у каждого бойца свой (в коопе партнёр не тащит хоста по воздуху), минимальная дальность 3.2, способности нельзя применять в полёте.

## Индикатор атаки, лучники, боссы, ауры

- **Цвет оружия вместо зоны на земле.** Клин/радиус атаки перед ударом убран. Пока враг замахивается, его оружие целиком заливается цветом: **зелёное** — удар можно парировать, **красное** — нельзя. Пульс ускоряется к моменту удара (`setWeaponTint` в `rig.ts`).
- **Лучники — два режима** (`ranged.ts`): *одиночный* выстрел (быстрый, зелёная стрела лишь с шансом 15%) и *мультишот* (3–5 стрел, заряжается 1,75 с, **всегда** минимум одна зелёная, 2 на поздних волнах; после него лучник восстанавливается дольше).
- **У каждой локации свой босс** (включая Колизей): своё имя, оружие, цвет, аура, финишер и **собственная фирменная атака**: Верус (Колизей) — залп пилумов; Амилькар (Карфаген) — песчаные взрывы; Вульфхер (Германия) — зов бури (молнии); Ярл (Дунай) — ледяные шипы; Колосс (Помпеи) — метеоритный дождь. Фирменные атаки нельзя парировать (оружие светится красным при касте).
- **Ауры вместо круга** у элитных врагов и боссов (`aura.ts`): анимированный спрайт на земле у ног в духе Warcraft III / DotA — светящееся основание, вращающиеся рунные кольца, сигил, расходящиеся волны; цвет по аффиксу или боссу. При замахе аура «разгоняется».
- В кооперативе гостю теперь отправляется настоящее оружие врагов (раньше все выглядели с дубинками).

## Рывок на Shift, баланс способностей и новый пул E/R

- **Рывок имел «нулевой» CD** (баг): таймер перезарядки не запускался после траты заряда, и заряд возвращался в следующем же кадре. Теперь заряд тратится вместе с запуском таймера (`spendDashCharge` / `tickDashCharges` в `catalog.ts`): перекат — 2,0 с на заряд, рывок копья — 2,8 с, у Dash III −25%, доп. заряды из апгрейдов восстанавливаются по очереди. HUD показывает реальный таймер.
- **Баланс (было → стало):** Вихрь — урон 34 → 30 + 12 вторым ударом, CD 6,5 → 7,0 · Боевой клич — реально +30% скорости атаки и +25% урона на 6 с (в коде было 25%/20% на 5 с при описании «+40%»), CD 11 → 12 · Сейсмический удар — CD 7,5 → 8,5 (неуязвимость в полёте + массовый стан) · Пилумы теперь действительно пробивают (до 3 врагов, −20% урона за тело; раньше исчезали после первого).
- Урон от стрел и других источников теперь тоже проходит через общий множитель получаемого урона (раньше стрелы игнорировали защитные перки).
- **5 новых способностей** в общем пуле E/R (появляются в карточках повышения уровня, первой — на клавишу E): *Строй «Черепаха»* (−60% урона, иммунитет к стану, −30% скорости, 3,5 с, CD 13) · *Горсть песка* (конус 6 м: стан 0,9 с + замедление 3 с, CD 8,5) · *Цепь ретиария* (притягивает первого врага на линии, 24 урона + стан; промах возвращает 65% перезарядки; боссы не притягиваются, CD 8) · *Жажда гладиатора* (лечит 6% и +22% вампиризма на 5 с, CD 15) · *Сосуд греческого огня* (бросок до 11 м, 40 урона + поджог 9 урона/с, не вредит игрокам, CD 9).

## Android

Есть Android-версия с сенсорным управлением (стик + большая кнопка атаки + кнопки способностей, переключатель «Авто-атака», компактные меню без прокрутки), упаковкой через Capacitor и облачной сборкой APK в GitHub Actions. Подробности и команды — в [ANDROID.md](./ANDROID.md): `npm run android:doctor`, `npm run android:apk`.

## Обучение, подсказки и фикс поворота героя

- **Обучение** (`tutorial.ts`, `TutorialOverlay.tsx`): уровень-тренажёр с 17 шагами и заданиями; запускается карточкой «Обучение» в лобби. Манекены и спарринг-партнёры создаются сценой, смерти нет, прогресс не сохраняется.
- **В основной игре подсказок нет**: убраны всплывающие подсказки у зрителей/врагов, плашки-промпты, легенда клавиш.
- **Фикс (Android):** герой переставал поворачиваться по ходу движения — призрачные события мыши после тапов каждый кадр перезаписывали направление взгляда. Теперь при сенсорном управлении события мыши игнорируются.

## Run locally

```bash
npm ci
npm run dev
```

## Verify/build

```bash
npx tsc --noEmit
npm run build
npm run test:game
```

The production browser build is written to `dist/` as a self-contained HTML file.

## Desktop QA builds

```bash
npm run desktop:run
npm run steam:linux
npm run steam:windows
```

The Steam-named scripts create unpacked QA folders (`release/linux-unpacked` and `release/win-unpacked`); they do not upload to SteamPipe or configure a Steamworks app/depot. Windows still needs a native clean-machine launch test before claiming support. The `appId` in `electron-builder.yml` is a provisional reverse-DNS bundle identifier, not a Steam app ID; replace it with the final stable identifier. Fill in the real developer/publisher and support metadata before release (the package currently has no author field).

Platform app icons are in `build/icons/`; regenerate them with `python scripts/generate-app-icon.py` (requires Pillow).

## Current game modes

- Solo wave combat and progression
- Two-player co-op and 1v1 duel via room code
- Five arena locations, unlocks, weapons, upgrades and boss encounters

## Release notes

Before publishing, choose whether this is a demo, Early Access title, or full release; the menu currently labels the content as a demo. A Steam release still needs a tested Windows build (plus any other advertised OS), a production multiplayer plan or revised online claims, clean-machine QA, store assets, rights/licensing review, Steamworks onboarding, and SteamPipe depots/uploads. The current wrapper does not include Steamworks API features such as achievements, Cloud saves, or Steam Networking. See [STEAM_RELEASE_CHECKLIST.md](STEAM_RELEASE_CHECKLIST.md).

Current multiplayer uses PeerJS's default signaling configuration. Do not promise reliable online multiplayer until the chosen service is tested and operated for production. Game settings, records and progression currently use browser local storage; Steam Cloud integration is not present.
