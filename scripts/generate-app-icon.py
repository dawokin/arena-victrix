from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "icons"
SIZE = 1024
SCALE = 3
S = SIZE * SCALE


def scaled(points):
    return [(round(x * SCALE), round(y * SCALE)) for x, y in points]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    base = Image.new("RGBA", (S, S), "#160f0b")
    px = base.load()
    center = (S / 2, S / 2)
    max_dist = math.sqrt(2) * S / 2
    for y in range(S):
        for x in range(S):
            d = math.sqrt((x - center[0]) ** 2 + (y - center[1]) ** 2) / max_dist
            glow = max(0.0, 1.0 - d) ** 2
            px[x, y] = (
                int(22 + 20 * glow),
                int(15 + 13 * glow),
                int(11 + 8 * glow),
                255,
            )

    d = ImageDraw.Draw(base)
    # Beveled circular medallion.
    d.ellipse((62*SCALE, 62*SCALE, 962*SCALE, 962*SCALE), fill="#21150e", outline="#e3b441", width=22*SCALE)
    d.ellipse((93*SCALE, 93*SCALE, 931*SCALE, 931*SCALE), outline="#72501f", width=8*SCALE)
    d.arc((111*SCALE, 111*SCALE, 913*SCALE, 913*SCALE), 205, 335, fill="#f1d078", width=5*SCALE)

    # A compact, readable fan crest above the helmet.
    feather_colors = ["#76271c", "#a23820", "#c04c25", "#d39a32", "#c04c25", "#a23820", "#76271c"]
    angles = [-62, -43, -24, 0, 24, 43, 62]
    for idx, (angle, color) in enumerate(zip(angles, feather_colors)):
        theta = math.radians(angle)
        length = 288 if abs(angle) < 45 else 230
        bx = 512 + (idx - 3) * 17
        by = 390
        tip = (512 + math.sin(theta) * length, by - math.cos(theta) * length)
        perp = (math.cos(theta), math.sin(theta))
        half = 21 if abs(angle) < 45 else 17
        start_a = (bx - perp[0] * half, by - perp[1] * half)
        start_b = (bx + perp[0] * half, by + perp[1] * half)
        shoulder = (tip[0] - math.sin(theta) * 22, tip[1] + math.cos(theta) * 22)
        d.polygon(scaled([start_a, tip, shoulder, start_b]), fill=color)
        d.line(scaled([start_a, tip]), fill="#e2ad49", width=3*SCALE)

    # Helmet silhouette, with a dark outline and a warm bronze shadow side.
    shell = [(262, 458), (281, 374), (332, 306), (403, 263), (512, 236), (621, 263), (692, 306), (743, 374), (762, 458), (740, 620), (700, 690), (632, 744), (512, 775), (392, 744), (324, 690), (284, 620)]
    d.polygon(scaled(shell), fill="#cf9b3a", outline="#f5d47c", width=11*SCALE)
    d.polygon(scaled([(512, 244), (621, 270), (692, 315), (742, 379), (757, 458), (735, 615), (696, 680), (632, 734), (512, 760)]), fill="#9a641f")

    # Crest socket and brow band.
    d.rounded_rectangle((433*SCALE, 315*SCALE, 591*SCALE, 444*SCALE), radius=32*SCALE, fill="#98601e", outline="#f0c557", width=9*SCALE)
    d.polygon(scaled([(470, 350), (512, 322), (554, 350), (543, 405), (512, 425), (481, 405)]), fill="#e2b851")
    d.rounded_rectangle((292*SCALE, 410*SCALE, 732*SCALE, 478*SCALE), radius=24*SCALE, fill="#e6bb57", outline="#6f4519", width=9*SCALE)
    d.line(scaled([(316, 430), (706, 430)]), fill="#ffe69b", width=5*SCALE)

    # Face opening and cheek guards.
    d.polygon(scaled([(354, 467), (670, 467), (654, 608), (612, 672), (512, 706), (412, 672), (370, 608)]), fill="#17110e", outline="#efc55d", width=10*SCALE)
    d.polygon(scaled([(305, 476), (365, 493), (411, 646), (371, 685), (326, 636)]), fill="#b77b2b", outline="#f0c45c", width=7*SCALE)
    d.polygon(scaled([(719, 476), (659, 493), (613, 646), (653, 685), (698, 636)]), fill="#86531c", outline="#d69e3c", width=7*SCALE)

    # Nose ridge, grille and jaw line.
    d.polygon(scaled([(512, 474), (482, 575), (512, 641), (542, 575)]), fill="#d7a344", outline="#ffe08a", width=5*SCALE)
    for x in (428, 464, 560, 596):
        d.rounded_rectangle((x*SCALE, 507*SCALE, (x+12)*SCALE, 632*SCALE), radius=6*SCALE, fill="#d9ad50")
    d.line(scaled([(403, 555), (476, 555)]), fill="#6f4a22", width=5*SCALE)
    d.line(scaled([(548, 555), (621, 555)]), fill="#6f4a22", width=5*SCALE)
    d.arc((397*SCALE, 562*SCALE, 627*SCALE, 728*SCALE), 8, 172, fill="#f2cc69", width=10*SCALE)
    d.line(scaled([(399, 665), (625, 665)]), fill="#f1c660", width=8*SCALE)

    # Small temple rivets add detail without clutter at icon scale.
    for x in (326, 698):
        d.ellipse(((x-10)*SCALE, 470*SCALE, (x+10)*SCALE, 490*SCALE), fill="#fff0a7", outline="#6e461b", width=4*SCALE)

    icon = base.convert("RGBA").resize((512, 512), Image.Resampling.LANCZOS)
    icon.save(OUT / "arena-victrix.png", optimize=True)
    icon.save(OUT / "arena-victrix.ico", format="ICO", sizes=[(16,16), (24,24), (32,32), (48,48), (64,64), (128,128), (256,256)])
    icon.save(OUT / "arena-victrix.icns", format="ICNS")


if __name__ == "__main__":
    main()
