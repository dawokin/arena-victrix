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
