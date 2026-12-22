#!/usr/bin/env python3
"""Force the correct loop flag on the soundtrack import settings.

Background beds must loop seamlessly; the victory/defeat jingles and the boss
intro stinger are one-shots and must not loop. Usage (from the repo root, after
the project has been imported once so the .import files exist):

    python3 godot/tools/fix_music_imports.py [project_dir]

Every patched .import gets `valid=false`, so the next `--import` pass re-imports
the file with the new parameters instead of keeping the old cached stream.
"""
from __future__ import annotations

import sys
from pathlib import Path

ONE_SHOT_WORDS = ("victory", "defeat", "fanfare", "stinger", "lament")


def wants_loop(name: str) -> bool:
    low = name.lower()
    return not any(word in low for word in ONE_SHOT_WORDS)


def patch(import_file: Path, loop: bool) -> bool:
    lines = import_file.read_text().splitlines()
    out: list[str] = []
    changed = False
    seen_loop = False
    for line in lines:
        if line.startswith("loop="):
            seen_loop = True
            want = "true" if loop else "false"
            if line.split("=", 1)[1].strip() != want:
                out.append(f"loop={want}")
                changed = True
                continue
        if line.startswith("valid=") and changed:
            out.append("valid=false")
            continue
        out.append(line)
    if not seen_loop:
        out.append(f"loop={'true' if loop else 'false'}")
        changed = True
    if changed:
        import_file.write_text("\n".join(out) + "\n")
    return changed


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    music = root / "assets" / "audio" / "music"
    if not music.is_dir():
        print(f"no soundtrack folder at {music}")
        return 0
    files = sorted(music.glob("*.ogg"))
    if not files:
        print(f"no .ogg files in {music}")
        return 0
    fixed = ok = missing = 0
    for ogg in files:
        imp = ogg.with_suffix(ogg.suffix + ".import")
        loop = wants_loop(ogg.name)
        if not imp.exists():
            print(f"  {ogg.name}: no .import yet (run the project import first)")
            missing += 1
            continue
        if patch(imp, loop):
            fixed += 1
            print(f"  {ogg.name}: loop={str(loop).lower()}")
        else:
            ok += 1
    print(f"soundtrack: {len(files)} tracks, patched={fixed}, already_ok={ok}, no_import={missing}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
