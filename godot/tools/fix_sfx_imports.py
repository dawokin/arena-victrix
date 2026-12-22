#!/usr/bin/env python3
"""Force `loop=false` on every dry SFX import setting.

The 13 arena effects are one-shots: a looping swing or cheer would smear over
the next trigger. Godot's OGG importer defaults to `loop=false`, but the flag is
per-file and easy to flip from the editor, so the CI pipeline re-asserts it on
every run. Usage (from the repo root, after the project has been imported once
so the `.import` files exist):

    python3 godot/tools/fix_sfx_imports.py [project_dir]

Every patched `.import` gets `valid=false`, so the next `--import` pass re-imports
the sample with the corrected parameters instead of reusing the cached stream.
Exits non-zero when a sample is missing its `.import` or a stray audio file sits
in the folder: the SFX set must be exactly the shipped 13.
"""
from __future__ import annotations

import sys
from pathlib import Path

EXPECTED = (
    "berserk_dash",
    "brazier_burn",
    "crowd_cheer",
    "hit_backstab",
    "hit_blunt",
    "hit_pierce",
    "hit_slash",
    "net_grapple",
    "parry_perfect",
    "shield_block",
    "swing_heavy",
    "swing_light",
    "ui_economy",
)


def patch(import_file: Path) -> bool:
    lines = import_file.read_text().splitlines()
    out: list[str] = []
    changed = False
    seen_loop = False
    for line in lines:
        if line.startswith("loop="):
            seen_loop = True
            if line.split("=", 1)[1].strip() != "false":
                out.append("loop=false")
                changed = True
                continue
        if line.startswith("valid=") and changed:
            out.append("valid=false")
            continue
        out.append(line)
    if not seen_loop:
        out.append("loop=false")
        changed = True
    if changed:
        import_file.write_text("\n".join(out) + "\n")
    return changed


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    sfx = root / "assets" / "audio" / "sfx"
    if not sfx.is_dir():
        print(f"no SFX folder at {sfx}")
        return 1

    files = sorted(p.name for p in sfx.glob("*.ogg"))
    print(f"sfx folder: {len(files)} ogg -> {', '.join(files)}")
    stray = [f for f in files if f[:-4] not in EXPECTED]
    if stray:
        print(f"UNEXPECTED samples: {', '.join(stray)}")
    missing_samples = [n for n in EXPECTED if n + ".ogg" not in files]
    if missing_samples:
        print(f"MISSING samples: {', '.join(missing_samples)}")
    subs = sorted(p.name for p in sfx.iterdir() if p.is_dir())
    if subs:
        print(f"STRAY folders (slices?): {', '.join(subs)}")

    fixed = ok = no_import = 0
    for name in files:
        imp = sfx / (name + ".import")
        if not imp.exists():
            print(f"  {name}: no .import yet (run the project import first)")
            no_import += 1
            continue
        if patch(imp):
            fixed += 1
            print(f"  {name}: loop=false")
        else:
            ok += 1

    print(
        f"sfx imports: {len(files)} samples, patched={fixed}, already_ok={ok}, "
        f"no_import={no_import}, stray={len(stray)}, missing={len(missing_samples)}, folders={len(subs)}"
    )
    return 1 if (stray or missing_samples or subs or no_import) else 0


if __name__ == "__main__":
    raise SystemExit(main())
