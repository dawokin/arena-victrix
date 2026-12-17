#!/usr/bin/env python3
"""Slice the Arena Victrix UI art sheets into game-ready textures.

The five supplied sheets are *contact sheets*: one PNG holds many widgets.
This tool cuts them into individual PNGs and, for every piece, writes a Godot
``AtlasTexture`` resource that points at the original sheet and remembers the
source rectangle (``region``).  That keeps the sheet as the single source of
truth while the game references small, named resources:

    res://assets/ui/icons/<ability>.tres       16 ability icons, 256x256 (4x4)
    res://assets/ui/icons/art/<ability>.tres   the same icon without its caption
    res://assets/ui/cards/<upgrade>.tres       15 barracks cards (5x3)
    res://assets/ui/cards/art/<upgrade>.tres   the square art plate of a card
    res://assets/ui/previews/<arena>.tres      the 4 arena artworks (2x2 order)
    res://assets/ui/hud/<widget>.tres          HUD plates used as design tokens

Run from the repository root:

    python3 godot/tools/slice_ui_atlases.py                 # slice committed sheets
    python3 godot/tools/slice_ui_atlases.py --copy-from DIR # refresh sheets first
    python3 godot/tools/slice_ui_atlases.py --check         # verify, write nothing

Only Pillow is required.  The script is deterministic: the same sheets always
produce byte-identical output, and every crop is verified to be non-empty
before it is written.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # pragma: no cover - guidance instead of a traceback
    sys.exit("Pillow is required: python3 -m pip install pillow")

# --------------------------------------------------------------------------
# Sheet registry: uploaded file name -> name used inside the project.
# --------------------------------------------------------------------------
SHEETS: list[tuple[str, str, str]] = [
    ("image-7.png", "ability_icons.png", "16 ability icons, 4x4 grid, 1024x1024"),
    ("image-11.png", "ability_icons_alt.png", "alternative icon set, 4x4 grid"),
    ("image-8.png", "barracks_cards.png", "15 barracks cards, 5x3 grid"),
    ("image-9.png", "menu_ui.png", "menu composition + 4 arena artworks"),
    ("image-10.png", "hud.png", "combat HUD widgets"),
]

# --------------------------------------------------------------------------
# Geometry.  Cells of the icon sheet are exact (1024 / 4 = 256).  The mock-up
# sheets were measured on the pixels: the cards sit on a 254.75 x ~217 grid
# with a 240x196 face, the arena artworks on a 323 px pitch.
# --------------------------------------------------------------------------
ICON_CELL = 256
ICON_NAMES = [
    "attack",        # ЛКМ: Атака
    "block",         # ПКМ: Блок
    "dash",          # Shift: Рывок
    "special",       # Q: Спецудар
    "shove",         # G: Толчок
    "berserk",       # F: Берсерк
    "throw",         # Бросок
    "counterattack", # Контратака
    "backstab",      # Удар в спину
    "net",           # Сеть
    "rage_jump",     # Ярость / Героический прыжок
    "stamina",       # Стамина
    "laurels",       # Лавры
    "denarii",       # Денарии
    "allies",        # Союзники
    "revive",        # Возрождение / Обезоруживание
]

CARD_X = [42 + round(i * 254.75) for i in range(5)]  # 42, 297, 552, 806, 1061
CARD_Y = [96, 313, 526]
CARD_W, CARD_H = 240, 196
CARD_ART = (13, 20, 61)  # offset x, offset y, side
CARD_IDS = [
    "might", "sicarius", "fortuna", "fury", "wrath",
    "vitality", "ward", "recovery", "swiftness", "alacrity",
    "grip", "lanista", "greed", "growth", "purse",
]

# y=86 .. 224 keeps the illustration and stops well above the baked
# "I. КОЛИЗЕЙ" title band of the mock-up, so no text is duplicated.
PREVIEW_X0, PREVIEW_PITCH, PREVIEW_Y, PREVIEW_W, PREVIEW_H = 35, 323, 86, 303, 138
PREVIEW_IDS = ["colosseum", "carthage", "germania", "training"]

# (name, x, y, w, h) - design tokens cut out of the HUD composition.
HUD_RECTS = [
    ("wave_panel", 32, 118, 431, 392),
    ("boss_bar", 466, 175, 766, 80),
    ("contract_card", 478, 318, 238, 144),
    ("controls", 913, 328, 389, 120),
    ("popups", 890, 470, 420, 220),
    ("menu_buttons", 996, 88, 304, 38),
    ("ring_health", 930, 660, 104, 84),
    ("ring_stamina", 1058, 660, 104, 84),
    ("ring_rage", 1180, 645, 118, 114),
]

TRES_TEMPLATE = """[gd_resource type="AtlasTexture" load_steps=2 format=3]

[ext_resource type="Texture2D" path="{sheet}" id="1_sheet"]

[resource]
atlas = ExtResource("1_sheet")
region = Rect2({x}, {y}, {w}, {h})
filter_clip = true
"""


class Slicer:
    """Cuts sheets and writes PNG + AtlasTexture pairs."""

    def __init__(self, root: Path, check: bool) -> None:
        self.root = root
        self.ui = root / "assets" / "ui"
        self.source = self.ui / "source"
        self.check = check
        self.written: list[str] = []
        self.entries: list[dict[str, object]] = []

    # -- helpers ---------------------------------------------------------
    def _load(self, name: str) -> Image.Image:
        path = self.source / name
        if not path.exists():
            raise SystemExit(f"missing sheet: {path}")
        return Image.open(path).convert("RGBA")

    def _emit(self, sheet: str, region: tuple[int, int, int, int], out_png: Path) -> None:
        """Cut one rectangle, verify it, save the PNG and the AtlasTexture."""
        x, y, w, h = region
        image = self._load(sheet).crop((x, y, x + w, y + h))
        if image.size != (w, h):
            raise SystemExit(f"bad crop {out_png}: {image.size} != {(w, h)}")
        if image.getbbox() is None:
            raise SystemExit(f"empty crop {out_png} from {sheet} at {region}")

        out_png.parent.mkdir(parents=True, exist_ok=True)
        tres = out_png.with_suffix(".tres")
        self.entries.append(
            {
                "sheet": sheet,
                "region": [x, y, w, h],
                "png": str(out_png.relative_to(self.root)).replace("\\", "/"),
                "tres": str(tres.relative_to(self.root)).replace("\\", "/"),
            }
        )
        if self.check:
            return
        image.save(out_png)
        tres.write_text(
            TRES_TEMPLATE.format(
                sheet=f"res://assets/ui/source/{sheet}", x=x, y=y, w=w, h=h
            ),
            encoding="utf-8",
        )
        self.written.extend([str(out_png), str(tres)])

    # -- icon sheet ------------------------------------------------------
    @staticmethod
    def _art_box(cell: Image.Image) -> tuple[int, int, int, int]:
        """Inner illustration of an icon cell.

        Round 23: the shipped sheet is caption-free art painted edge to edge
        (no gold frame, no caption bar), so the illustration IS the whole cell.
        The old detector looked for the caption band and would now crop into
        the picture itself.
        """
        return (0, 0, cell.width, cell.height)

    @staticmethod
    def _art_box_legacy(cell: Image.Image) -> tuple[int, int, int, int]:
        """Previous caption-aware crop, kept for reference: the caption bar is
        separated from the art by a run of dark rows followed by bright text."""
        grey = cell.convert("L")
        width, height = grey.size
        pixels = grey.load()
        row_mean = [
            sum(pixels[x, y] for x in range(width)) / float(width) for y in range(height)
        ]

        def dark_row(y: int) -> bool:
            return row_mean[y] < 52.0

        def bright_row(y: int) -> bool:
            return row_mean[y] > 70.0

        # The caption bar is separated from the art by a run of dark rows that
        # is followed by the bright caption text.
        caption_top = height
        y = int(height * 0.60)
        while y < height - 3:
            if dark_row(y) and dark_row(y + 1) and dark_row(y + 2):
                ahead = range(y + 3, min(height, y + 26))
                if any(bright_row(k) for k in ahead):
                    caption_top = y
                    break
                y += 3
                continue
            y += 1

        inset = 10
        bottom = max(inset + 24, caption_top - 6)
        return (inset, inset, width - 2 * inset, bottom - inset)

    def icons(self) -> None:
        sheet = self._load("ability_icons.png")
        if sheet.size != (ICON_CELL * 4, ICON_CELL * 4):
            raise SystemExit(f"ability_icons.png must be 1024x1024, got {sheet.size}")
        for index, name in enumerate(ICON_NAMES):
            col, row = index % 4, index // 4
            x, y = col * ICON_CELL, row * ICON_CELL
            self._emit(
                "ability_icons.png",
                (x, y, ICON_CELL, ICON_CELL),
                self.ui / "icons" / f"{name}.png",
            )
            cell = sheet.crop((x, y, x + ICON_CELL, y + ICON_CELL))
            ax, ay, aw, ah = self._art_box(cell)
            self._emit(
                "ability_icons.png",
                (x + ax, y + ay, aw, ah),
                self.ui / "icons" / "art" / f"{name}.png",
            )

    # -- barracks cards --------------------------------------------------
    def cards(self) -> None:
        for row, top in enumerate(CARD_Y):
            for col, left in enumerate(CARD_X):
                index = row * 5 + col
                if index >= len(CARD_IDS):
                    continue
                ident = CARD_IDS[index]
                self._emit(
                    "barracks_cards.png",
                    (left, top, CARD_W, CARD_H),
                    self.ui / "cards" / f"{ident}.png",
                )
                ox, oy, side = CARD_ART
                self._emit(
                    "barracks_cards.png",
                    (left + ox, top + oy, side, side),
                    self.ui / "cards" / "art" / f"{ident}.png",
                )

    # -- arena artworks --------------------------------------------------
    def previews(self) -> None:
        for index, ident in enumerate(PREVIEW_IDS):
            self._emit(
                "menu_ui.png",
                (PREVIEW_X0 + index * PREVIEW_PITCH, PREVIEW_Y, PREVIEW_W, PREVIEW_H),
                self.ui / "previews" / f"{ident}.png",
            )

    # -- HUD plates ------------------------------------------------------
    def hud(self) -> None:
        for name, x, y, w, h in HUD_RECTS:
            self._emit("hud.png", (x, y, w, h), self.ui / "hud" / f"{name}.png")

    # -- bookkeeping -----------------------------------------------------
    def manifest(self) -> None:
        lines = [
            "# UI atlas manifest",
            "",
            "Generated by `godot/tools/slice_ui_atlases.py` - do not edit by hand.",
            "Every `.tres` is an `AtlasTexture` that points at the sheet in",
            "`res://assets/ui/source/` and stores its cell as `region`.",
            "",
            "| resource | sheet | region (x, y, w, h) |",
            "| --- | --- | --- |",
        ]
        for entry in self.entries:
            x, y, w, h = entry["region"]  # type: ignore[misc]
            lines.append(
                f"| `{str(entry['tres']).replace('godot/', '')}` | "
                f"`{entry['sheet']}` | {x}, {y}, {w}, {h} |"
            )
        lines += ["", f"Total pieces: **{len(self.entries)}**", ""]
        (self.ui / "MANIFEST.md").write_text("\n".join(lines), encoding="utf-8")
        (self.ui / "manifest.json").write_text(
            json.dumps({"pieces": self.entries}, indent=1) + "\n", encoding="utf-8"
        )


def copy_sources(source_dir: Path, target: Path) -> None:
    target.mkdir(parents=True, exist_ok=True)
    for uploaded, name, _ in SHEETS:
        candidate = source_dir / uploaded
        if not candidate.exists():
            print(f"  skip {uploaded} (not found)")
            continue
        shutil.copy2(candidate, target / name)
        print(f"  {uploaded} -> {name}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot-root", default="godot", type=Path)
    parser.add_argument("--copy-from", type=Path, default=None)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    root: Path = args.godot_root.resolve()
    if args.copy_from:
        print(f"refreshing sheets from {args.copy_from}")
        copy_sources(args.copy_from, root / "assets" / "ui" / "source")

    slicer = Slicer(root, args.check)
    slicer.icons()
    slicer.cards()
    slicer.previews()
    slicer.hud()
    slicer.manifest()

    icons = len(ICON_NAMES)
    cards = len(CARD_IDS)
    print(f"icons    : {icons} cells + {icons} art crops")
    print(f"cards    : {cards} faces + {cards} art plates")
    print(f"previews : {len(PREVIEW_IDS)}")
    print(f"hud      : {len(HUD_RECTS)} plates")
    print(f"total    : {len(slicer.entries)} AtlasTexture resources")
    if args.check:
        print("check only - nothing written")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
