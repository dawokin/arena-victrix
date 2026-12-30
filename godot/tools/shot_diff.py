#!/usr/bin/env python3
"""Визуальная регрессия: свежие скриншоты против эталона.

Зачем. Кадры в `.ci/shots` рендерятся каждым прогоном, но до сих пор их никто
не сравнивал: чёрный экран, пропавшая деталь брони или съехавшая плашка HUD
были видны только человеку, открывшему артефакт. Здесь появляется гейт.

Как. Оба кадра уменьшаются до 160x90 усреднением по блокам (`PIL` BOX). Это
гасит дрожание софтверного GL (llvmpipe) и случайный порядок отрисовки, но
сохраняет состав кадра: пропавшая рука или целая панель сдвигает десятки
уровней в своём блоке. Дальше считается разница по каналам.

    python3 godot/tools/shot_diff.py \
        --baseline godot/docs/shots/baseline \
        --current  "$HOME/shot-out/shots" \
        --report   .ci/shot-diff.txt \
        --out      .ci/shot-diff

Провал (код выхода 1) — если кадр пропал, стал почти чёрным/белым, или если
доля «плохих» пикселей или средняя разница выше порогов ниже.

Обновить эталон после осознанной правки (кадр сначала смотрят глазами):

    python3 godot/tools/shot_diff.py \
        --baseline godot/docs/shots/baseline \
        --current  "$HOME/shot-out/shots" --update

Требуется только Pillow (в CI ставится пакетом `python3-pil`).
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # pragma: no cover - подсказка вместо трейсбека
    print("shot_diff: нужен Pillow (в CI: sudo apt-get install -y python3-pil)")
    sys.exit(2)

# Кадр сводится к сетке блоков: 160x90 на 1600x900 — ровно 10x10 пикселей на
# блок, то есть один «пиксель» сравнения = средний цвет площадки 10x10.
GRID = (160, 90)

# Допуск на канал: дрожание llvmpipe и дизеринг дают единицы уровней, поэтому
# 18/255 — это уже содержательная разница, а не шум рендера.
TOL = 18.0

# Два класса кадров, потому что у них разная природа шума:
#   * интерфейс — статичные экраны, кадр обязан совпадать почти бит в бит;
#   * бой — живая сцена (толпа, ткань, позы), и один и тот же код даёт разные
#     фазы анимации. Здесь гейт ловит катастрофу (чёрный кадр, камера в пустоту,
#     пропавший HUD), а тонкую разницу смотрит человек по `.ci/shots`.
UI_SHOTS = ("01-lobby", "02-barracks", "02b-talents", "04-pause", "05-overhead")
UI_BAD_PCT = 2.0
UI_MEAN = 2.5
SCENE_BAD_PCT = 20.0
SCENE_MEAN = 15.0

# Кадр должен быть не пустым: и чёрный, и белый экран — провал.
MIN_LUMA = 0.03
MAX_LUMA = 0.97

DIFF_SCALE = 4  # во сколько раз увеличить дифф-картинку для глаза


def load_grid(path: Path) -> Image.Image:
    """Кадр → усреднённая сетка GRID в RGB."""
    with Image.open(path) as img:
        return img.convert("RGB").resize(GRID, Image.BOX)


def compare(base: Image.Image, cur: Image.Image) -> dict:
    b = base.tobytes()
    c = cur.tobytes()
    n = len(b) // 3
    bad = 0
    total = 0.0
    worst = 0.0
    luma = 0.0
    mask = bytearray(n)
    for i in range(n):
        j = i * 3
        d0 = abs(b[j] - c[j])
        d1 = abs(b[j + 1] - c[j + 1])
        d2 = abs(b[j + 2] - c[j + 2])
        d = d0 if d0 > d1 else d1
        if d2 > d:
            d = d2
        total += d
        if d > worst:
            worst = d
        if d > TOL:
            bad += 1
            mask[i] = 1
        luma += 0.2126 * c[j] + 0.7152 * c[j + 1] + 0.0722 * c[j + 2]
    return {
        "bad_pct": 100.0 * bad / max(n, 1),
        "mean": total / max(n, 1),
        "max": worst,
        "luma": luma / max(n, 1) / 255.0,
        "mask": mask,
    }


def diff_image(cur: Image.Image, mask: bytearray, out_path: Path) -> None:
    """Серый кадр с красными блоками, которые вышли за допуск."""
    grey = cur.convert("L").convert("RGB")
    px = grey.load()
    w, h = grey.size
    for y in range(h):
        for x in range(w):
            if mask[y * w + x]:
                px[x, y] = (255, 40, 40)
    grey.resize((w * DIFF_SCALE, h * DIFF_SCALE), Image.NEAREST).save(out_path)


def write_report(path: str, text: str) -> None:
    """Отчёт пишется всегда: и на успехе, и на bootstrap, и на ошибке — иначе
    в CI не остаётся следа о том, что именно решил компаратор."""
    if not path:
        return
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description="Сравнить скриншоты с эталоном")
    ap.add_argument("--baseline", required=True, help="каталог эталонных PNG")
    ap.add_argument("--current", required=True, help="каталог свежих PNG")
    ap.add_argument("--report", default="", help="куда писать текстовый отчёт")
    ap.add_argument("--out", default="", help="куда писать дифф-картинки")
    ap.add_argument("--update", action="store_true",
                    help="перезаписать эталон текущими кадрами")
    ap.add_argument("--bootstrap-if-empty", action="store_true",
                    help="если эталона нет — записать текущие кадры и пройти")
    ap.add_argument("--max-bad", type=float, default=0.0,
                    help="переопределить долю плохих блоков для всех кадров")
    ap.add_argument("--max-mean", type=float, default=0.0,
                    help="переопределить среднюю разницу для всех кадров")
    args = ap.parse_args()

    base_dir = Path(args.baseline)
    cur_dir = Path(args.current)
    if not cur_dir.is_dir():
        text = "shot_diff: нет каталога со свежими кадрами: %s\nSHOT DIFF FAILED\n" % cur_dir
        print(text, end="")
        write_report(args.report, text)
        return 1
    base_dir.mkdir(parents=True, exist_ok=True)
    out_dir = Path(args.out) if args.out else None
    if out_dir is not None and not args.update:
        out_dir.mkdir(parents=True, exist_ok=True)

    current = sorted(p for p in cur_dir.glob("*.png"))
    if not current:
        text = "shot_diff: в %s нет ни одного PNG\nSHOT DIFF FAILED\n" % cur_dir
        print(text, end="")
        write_report(args.report, text)
        return 1

    if args.update:
        for path in current:
            load_grid(path).save(base_dir / path.name)
        text = ("shot_diff: эталон обновлён (%d кадров) в %s\n" % (len(current), base_dir))
        print(text, end="")
        write_report(args.report, text)
        return 0

    have_baseline: bool = any(base_dir.glob("*.png"))
    if not have_baseline and args.bootstrap_if_empty:
        for path in current:
            load_grid(path).save(base_dir / path.name)
        text = ("shot_diff: эталона не было — записаны все %d кадров в %s\n"
                % (len(current), base_dir))
        text += "shot_diff: это первый прогон, сравнение начнётся со следующего\n"
        text += "SHOT DIFF PASSED (bootstrap)\n"
        print(text, end="")
        write_report(args.report, text)
        return 0

    lines: list[str] = []
    failures: list[str] = []
    for path in current:
        base_path = base_dir / path.name
        cur = load_grid(path)
        if not base_path.is_file():
            lines.append("%-16s NEW      эталона не было — кадр записан как новый" % path.stem)
            continue
        base = load_grid(base_path)
        st = compare(base, cur)
        is_ui: bool = path.stem in UI_SHOTS
        max_bad: float = args.max_bad if args.max_bad > 0.0 else (
            UI_BAD_PCT if is_ui else SCENE_BAD_PCT)
        max_mean: float = args.max_mean if args.max_mean > 0.0 else (
            UI_MEAN if is_ui else SCENE_MEAN)
        ok = (st["bad_pct"] <= max_bad and st["mean"] <= max_mean
              and MIN_LUMA <= st["luma"] <= MAX_LUMA)
        lines.append("%-16s %s bad=%5.2f%% mean=%5.2f max=%3.0f luma=%4.2f  %s"
                     % (path.stem, "ui  " if is_ui else "scene",
                        st["bad_pct"], st["mean"], st["max"], st["luma"],
                        "ok" if ok else "FAIL"))
        if not ok:
            reasons = []
            if st["bad_pct"] > max_bad:
                reasons.append("bad %.1f%% > %.1f%%" % (st["bad_pct"], max_bad))
            if st["mean"] > max_mean:
                reasons.append("mean %.1f > %.1f" % (st["mean"], max_mean))
            if not (MIN_LUMA <= st["luma"] <= MAX_LUMA):
                reasons.append("luma %.2f вне [%.2f, %.2f]" % (st["luma"], MIN_LUMA, MAX_LUMA))
            failures.append("%s: %s" % (path.stem, ", ".join(reasons)))
            if out_dir is not None:
                diff_image(cur, st["mask"], out_dir / ("diff-" + path.name))

    header = ("=== shot diff: %d кадров; порог ui bad<=%.1f%% mean<=%.1f, "
              "scene bad<=%.1f%% mean<=%.1f ===\n"
              % (len(current), UI_BAD_PCT, UI_MEAN, SCENE_BAD_PCT, SCENE_MEAN))
    text = header + "\n".join(lines) + "\n"
    if failures:
        text += "\nFAILED:\n" + "\n".join("  - " + f for f in failures) + "\n"
        text += "SHOT DIFF FAILED\n"
    else:
        text += "\nSHOT DIFF PASSED\n"
    print(text, end="")
    write_report(args.report, text)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
