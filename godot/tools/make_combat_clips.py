#!/usr/bin/env python3
"""Пекарь боевых анимаций Arena Victrix.

Пишет готовые `.glb` (glTF 2.0) в `godot/assets/animations/combat/`:

    common/humanoid_combat.glb      — стойка, шаг, попадание, парирование, смерть, победа
    sword_shield/gladius_combat.glb — три удара мечом (срез, обратный срез, тяжёлый замах)
    spear/hasta_combat.glb          — два укола копьём и широкий смах
    heavy/labrys_combat.glb         — замах сверху, удар-молот, круговой разруб

Каждый файл содержит один и тот же человеческий скелет (`SkeletonProfileHumanoid`
имена — `Root`, `Hips`, `Spine`, `Chest`, `Neck`, `Head`, `LeftUpperArm`…), крошечный
скиннинг-меш (нужен только чтобы Godot собрал `Skeleton3D`) и набор клипов.

Скелет — **эталон позы**: локальные повороты костей записаны в тех же градусах,
в каких живёт процедурный риг (`CharacterRigBuilder.STANCE_*`), и в том же
порядке осей (Godot YXZ). Поэтому клип можно класть на живого бойца без
пересчёта: `RightUpperArm` → `rig.arm_r`, `RightLowerArm` → `rig.fore_r`,
`Chest` → `rig.torso`, `Head` → `rig.head`.

Запуск (из корня репозитория):

    python3 godot/tools/make_combat_clips.py

Скрипт намеренно без зависимостей: только стандартная библиотека, чтобы его
можно было перезапустить на любой машине и в CI.
"""

from __future__ import annotations

import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]          # …/godot
OUT = ROOT / "assets" / "animations" / "combat"

# --------------------------------------------------------------------------
# Скелет: (имя, родитель, смещение от родителя в метрах, +Y вверх)
# --------------------------------------------------------------------------
SKELETON = [
    ("Root", None, (0.0, 0.0, 0.0)),
    ("Hips", "Root", (0.0, 0.95, 0.0)),
    ("Spine", "Hips", (0.0, 0.10, 0.0)),
    ("Chest", "Spine", (0.0, 0.14, 0.0)),
    ("Neck", "Chest", (0.0, 0.20, 0.0)),
    ("Head", "Neck", (0.0, 0.10, 0.0)),
    ("LeftShoulder", "Chest", (0.10, 0.16, 0.0)),
    ("LeftUpperArm", "LeftShoulder", (0.14, 0.0, 0.0)),
    ("LeftLowerArm", "LeftUpperArm", (0.0, -0.28, 0.0)),
    ("LeftHand", "LeftLowerArm", (0.0, -0.26, 0.0)),
    ("RightShoulder", "Chest", (-0.10, 0.16, 0.0)),
    ("RightUpperArm", "RightShoulder", (-0.14, 0.0, 0.0)),
    ("RightLowerArm", "RightUpperArm", (0.0, -0.28, 0.0)),
    ("RightHand", "RightLowerArm", (0.0, -0.26, 0.0)),
    ("LeftUpperLeg", "Hips", (0.11, -0.02, 0.0)),
    ("LeftLowerLeg", "LeftUpperLeg", (0.0, -0.44, 0.0)),
    ("LeftFoot", "LeftLowerLeg", (0.0, -0.42, 0.0)),
    ("LeftToes", "LeftFoot", (0.0, -0.06, 0.14)),
    ("RightUpperLeg", "Hips", (-0.11, -0.02, 0.0)),
    ("RightLowerLeg", "RightUpperLeg", (0.0, -0.44, 0.0)),
    ("RightFoot", "RightLowerLeg", (0.0, -0.42, 0.0)),
    ("RightToes", "RightFoot", (0.0, -0.06, 0.14)),
]

# Стойка рига (CharacterRigBuilder, градусы YXZ). Клип начинается и кончается ею,
# поэтому переход «аниматор → клип → аниматор» не дёргается.
STANCE = {
    "RightUpperArm": (30.0, -6.0, 15.0),
    "RightLowerArm": (-45.0, 0.0, -20.0),
    "LeftUpperArm": (15.0, -6.0, -30.0),
    "LeftLowerArm": (-105.0, 0.0, -10.0),
    "Chest": (0.0, 8.0, 0.0),
    "Spine": (0.0, 4.0, 0.0),
    "Head": (0.0, -4.0, 0.0),
    "Hips": (0.0, 6.0, 0.0),
    "LeftUpperLeg": (0.0, 0.0, -6.0),
    "RightUpperLeg": (0.0, 0.0, 6.0),
    "LeftLowerLeg": (4.0, 0.0, 0.0),
    "RightLowerLeg": (4.0, 0.0, 0.0),
}


def pose(**overrides):
    """Кадр клипа: стойка + перечисленные кости (градусы)."""
    out = dict(STANCE)
    for name, value in overrides.items():
        out[name.replace("__", "")] = value
    return out


def key(t: float, **overrides):
    return (t, pose(**overrides))


# --------------------------------------------------------------------------
# Клипы. Время в секундах, позы — градусы YXZ.
# --------------------------------------------------------------------------
def clip_common():
    return {
        "idle_combat": (1.20, [
            key(0.0),
            key(0.60, Chest=(1.5, 8.0, 0.0), Head=(-1.0, -4.0, 0.0),
                RightUpperArm=(31.0, -6.0, 15.0), LeftUpperArm=(16.0, -6.0, -30.0)),
            key(1.20),
        ]),
        "walk_combat": (1.00, [
            key(0.0),
            key(0.25, RightUpperLeg=(-14.0, 0.0, 6.0), RightLowerLeg=(10.0, 0.0, 0.0),
                LeftUpperLeg=(12.0, 0.0, -6.0), LeftLowerLeg=(2.0, 0.0, 0.0),
                RightUpperArm=(26.0, -6.0, 15.0), LeftUpperArm=(19.0, -6.0, -30.0),
                Hips=(0.0, 6.0, 0.0)),
            key(0.50, Hips=(0.0, 2.0, 0.0), Chest=(0.0, 10.0, 0.0)),
            key(0.75, RightUpperLeg=(12.0, 0.0, 6.0), RightLowerLeg=(2.0, 0.0, 0.0),
                LeftUpperLeg=(-14.0, 0.0, -6.0), LeftLowerLeg=(10.0, 0.0, 0.0),
                RightUpperArm=(34.0, -6.0, 15.0), LeftUpperArm=(12.0, -6.0, -30.0),
                Hips=(0.0, 10.0, 0.0)),
            key(1.00),
        ]),
        "hit_react": (0.30, [
            key(0.0),
            key(0.08, Chest=(-12.0, 10.0, 4.0), Head=(-16.0, -6.0, 6.0),
                RightUpperArm=(20.0, -12.0, 22.0), LeftUpperArm=(8.0, -10.0, -24.0),
                RightUpperLeg=(4.0, 0.0, 6.0), LeftUpperLeg=(-4.0, 0.0, -6.0)),
            key(0.30),
        ]),
        "parry": (0.26, [
            key(0.0),
            key(0.06, RightUpperArm=(18.0, -18.0, 26.0), RightLowerArm=(-30.0, 0.0, -44.0),
                Chest=(2.0, 2.0, -3.0), Head=(0.0, 2.0, 0.0)),
            key(0.14, RightUpperArm=(34.0, 2.0, 8.0), RightLowerArm=(-58.0, 0.0, -10.0),
                Chest=(0.0, 12.0, 2.0)),
            key(0.26),
        ]),
        "death": (0.85, [
            key(0.0),
            key(0.12, Chest=(-14.0, 12.0, 8.0), Head=(-20.0, -8.0, 10.0),
                RightUpperArm=(-20.0, -20.0, 34.0), LeftUpperArm=(-16.0, -14.0, -38.0),
                RightLowerArm=(-30.0, 0.0, -8.0), LeftLowerArm=(-60.0, 0.0, -6.0)),
            key(0.34, Hips=(-8.0, 4.0, 0.0), Chest=(-26.0, 16.0, 12.0),
                Head=(-28.0, -10.0, 14.0),
                RightUpperArm=(-46.0, -26.0, 40.0), LeftUpperArm=(-40.0, -18.0, -44.0),
                RightLowerArm=(-16.0, 0.0, 0.0), LeftLowerArm=(-30.0, 0.0, 0.0),
                LeftUpperLeg=(-16.0, 0.0, -10.0), RightUpperLeg=(12.0, 0.0, 10.0),
                LeftLowerLeg=(26.0, 0.0, 0.0), RightLowerLeg=(34.0, 0.0, 0.0)),
            key(0.62, Hips=(-16.0, 2.0, 0.0), Chest=(-34.0, 18.0, 16.0),
                Head=(-30.0, -12.0, 16.0),
                RightUpperArm=(-58.0, -30.0, 44.0), LeftUpperArm=(-52.0, -22.0, -48.0),
                RightLowerArm=(-8.0, 0.0, 0.0), LeftLowerArm=(-18.0, 0.0, 0.0),
                LeftUpperLeg=(-22.0, 0.0, -12.0), RightUpperLeg=(18.0, 0.0, 12.0),
                LeftLowerLeg=(38.0, 0.0, 0.0), RightLowerLeg=(46.0, 0.0, 0.0)),
            key(0.85, Hips=(-18.0, 2.0, 0.0), Chest=(-36.0, 18.0, 16.0),
                Head=(-32.0, -12.0, 16.0),
                RightUpperArm=(-60.0, -30.0, 46.0), LeftUpperArm=(-54.0, -22.0, -50.0),
                RightLowerArm=(-6.0, 0.0, 0.0), LeftLowerArm=(-16.0, 0.0, 0.0),
                LeftUpperLeg=(-24.0, 0.0, -12.0), RightUpperLeg=(20.0, 0.0, 12.0),
                LeftLowerLeg=(40.0, 0.0, 0.0), RightLowerLeg=(48.0, 0.0, 0.0)),
        ]),
        "victory": (1.10, [
            key(0.0),
            key(0.35, RightUpperArm=(120.0, -10.0, 6.0), RightLowerArm=(-20.0, 0.0, 0.0),
                LeftUpperArm=(90.0, -8.0, -14.0), LeftLowerArm=(-40.0, 0.0, -6.0),
                Chest=(-6.0, 6.0, 0.0), Head=(-8.0, -2.0, 0.0)),
            key(0.75, RightUpperArm=(126.0, -10.0, 4.0), LeftUpperArm=(96.0, -8.0, -12.0),
                Chest=(-4.0, 6.0, 0.0), Head=(-6.0, -2.0, 0.0)),
            key(1.10),
        ]),
    }


def clip_sword():
    return {
        # срез справа налево: замах назад, дуга через грудь
        "swing_1": (0.42, [
            key(0.0),
            key(0.08, RightUpperArm=(-30.0, -26.0, 36.0), RightLowerArm=(-78.0, 0.0, -4.0),
                Chest=(0.0, -6.0, 0.0), LeftUpperArm=(10.0, -6.0, -40.0)),
            key(0.15, RightUpperArm=(-4.0, -10.0, 24.0), RightLowerArm=(-62.0, 0.0, -16.0),
                Chest=(0.0, 4.0, 0.0)),
            key(0.21, RightUpperArm=(58.0, 10.0, -16.0), RightLowerArm=(-30.0, 0.0, -6.0),
                Chest=(2.0, 18.0, 0.0), Head=(0.0, -8.0, 0.0)),
            key(0.27, RightUpperArm=(82.0, 20.0, -42.0), RightLowerArm=(-18.0, 0.0, 0.0),
                Chest=(2.0, 24.0, 0.0), Head=(0.0, -12.0, 0.0)),
            key(0.42),
        ]),
        # обратный диагональный срез слева направо
        "swing_2": (0.40, [
            key(0.0),
            key(0.07, RightUpperArm=(26.0, 30.0, -28.0), RightLowerArm=(-26.0, 0.0, -4.0),
                Chest=(0.0, 18.0, 0.0)),
            key(0.14, RightUpperArm=(10.0, 6.0, 18.0), RightLowerArm=(-48.0, 0.0, -12.0),
                Chest=(0.0, 8.0, 0.0)),
            key(0.22, RightUpperArm=(-28.0, -30.0, 46.0), RightLowerArm=(-72.0, 0.0, -10.0),
                Chest=(0.0, -8.0, 0.0), Head=(0.0, 6.0, 0.0)),
            key(0.40),
        ]),
        # тяжёлый вертикальный удар: клинок уходит за голову и падает вниз
        "swing_3": (0.55, [
            key(0.0),
            key(0.16, RightUpperArm=(-72.0, -12.0, 18.0), RightLowerArm=(-112.0, 0.0, -8.0),
                Chest=(-8.0, 4.0, 0.0), Head=(-6.0, -2.0, 0.0),
                LeftUpperArm=(24.0, -6.0, -34.0)),
            key(0.24, RightUpperArm=(-40.0, -8.0, 14.0), RightLowerArm=(-92.0, 0.0, -6.0),
                Chest=(-4.0, 6.0, 0.0)),
            key(0.32, RightUpperArm=(84.0, 4.0, 8.0), RightLowerArm=(-12.0, 0.0, 0.0),
                Chest=(6.0, 10.0, 0.0), Head=(4.0, -4.0, 0.0)),
            key(0.55),
        ]),
    }


def clip_spear():
    return {
        "thrust_1": (0.40, [
            key(0.0),
            key(0.10, RightUpperArm=(12.0, 22.0, 8.0), RightLowerArm=(-92.0, 0.0, -12.0),
                Chest=(0.0, 16.0, 0.0), LeftUpperArm=(6.0, -6.0, -36.0)),
            key(0.18, RightUpperArm=(-58.0, -4.0, 6.0), RightLowerArm=(-16.0, 0.0, 0.0),
                Chest=(0.0, -6.0, 0.0), Head=(0.0, 4.0, 0.0)),
            key(0.26, RightUpperArm=(-64.0, -2.0, 4.0), RightLowerArm=(-10.0, 0.0, 0.0),
                Chest=(0.0, -10.0, 0.0)),
            key(0.40),
        ]),
        "thrust_2": (0.46, [
            key(0.0),
            key(0.12, RightUpperArm=(20.0, 26.0, 12.0), RightLowerArm=(-104.0, 0.0, -10.0),
                Chest=(0.0, 20.0, 0.0)),
            key(0.22, RightUpperArm=(-70.0, -6.0, 4.0), RightLowerArm=(-8.0, 0.0, 0.0),
                Chest=(0.0, -12.0, 0.0), Head=(0.0, 6.0, 0.0),
                RightUpperLeg=(-10.0, 0.0, 6.0), RightLowerLeg=(14.0, 0.0, 0.0)),
            key(0.46),
        ]),
        "sweep": (0.52, [
            key(0.0),
            key(0.12, RightUpperArm=(-18.0, -30.0, 40.0), RightLowerArm=(-70.0, 0.0, -6.0),
                Chest=(0.0, -8.0, 0.0)),
            key(0.24, RightUpperArm=(40.0, 16.0, -24.0), RightLowerArm=(-34.0, 0.0, -4.0),
                Chest=(0.0, 20.0, 0.0), Head=(0.0, -10.0, 0.0)),
            key(0.36, RightUpperArm=(66.0, 30.0, -46.0), RightLowerArm=(-20.0, 0.0, 0.0),
                Chest=(0.0, 28.0, 0.0), Head=(0.0, -14.0, 0.0)),
            key(0.52),
        ]),
    }


def clip_heavy():
    return {
        "overhead": (0.62, [
            key(0.0),
            key(0.18, RightUpperArm=(-86.0, -10.0, 12.0), RightLowerArm=(-96.0, 0.0, -6.0),
                Chest=(-10.0, 2.0, 0.0), Head=(-10.0, -2.0, 0.0),
                LeftUpperArm=(34.0, -6.0, -40.0), LeftLowerArm=(-96.0, 0.0, -8.0)),
            key(0.28, RightUpperArm=(-56.0, -6.0, 10.0), RightLowerArm=(-104.0, 0.0, -6.0),
                Chest=(-6.0, 4.0, 0.0)),
            key(0.36, RightUpperArm=(88.0, 2.0, 6.0), RightLowerArm=(-8.0, 0.0, 0.0),
                Chest=(8.0, 8.0, 0.0), Head=(6.0, -4.0, 0.0)),
            key(0.62),
        ]),
        "slam": (0.66, [
            key(0.0),
            key(0.20, RightUpperArm=(-70.0, -16.0, 26.0), RightLowerArm=(-118.0, 0.0, -10.0),
                Chest=(-14.0, 0.0, 0.0), Head=(-12.0, 0.0, 0.0)),
            key(0.32, RightUpperArm=(-20.0, -8.0, 16.0), RightLowerArm=(-70.0, 0.0, -6.0),
                Chest=(-4.0, 4.0, 0.0)),
            key(0.40, RightUpperArm=(76.0, 6.0, 2.0), RightLowerArm=(-6.0, 0.0, 0.0),
                Chest=(10.0, 6.0, 0.0), RightUpperLeg=(-8.0, 0.0, 6.0),
                RightLowerLeg=(10.0, 0.0, 0.0)),
            key(0.66),
        ]),
        "cleave": (0.58, [
            key(0.0),
            key(0.14, RightUpperArm=(-24.0, -34.0, 44.0), RightLowerArm=(-64.0, 0.0, -8.0),
                Chest=(0.0, -12.0, 0.0), Hips=(0.0, -4.0, 0.0)),
            key(0.26, RightUpperArm=(30.0, 10.0, -14.0), RightLowerArm=(-46.0, 0.0, -6.0),
                Chest=(4.0, 14.0, 0.0)),
            key(0.36, RightUpperArm=(64.0, 34.0, -52.0), RightLowerArm=(-24.0, 0.0, 0.0),
                Chest=(4.0, 30.0, 0.0), Hips=(0.0, 16.0, 0.0), Head=(0.0, -14.0, 0.0)),
            key(0.58),
        ]),
    }


FILES = [
    ("common/humanoid_combat.glb", clip_common),
    ("sword_shield/gladius_combat.glb", clip_sword),
    ("spear/hasta_combat.glb", clip_spear),
    ("heavy/labrys_combat.glb", clip_heavy),
]


# --------------------------------------------------------------------------
# Математика
# --------------------------------------------------------------------------
def quat_yxz(deg):
    """Кватернион из градусов в порядке Godot (Y, X, Z) → (x, y, z, w)."""
    rx, ry, rz = (math.radians(v) for v in deg)
    cx, sx = math.cos(rx * 0.5), math.sin(rx * 0.5)
    cy, sy = math.cos(ry * 0.5), math.sin(ry * 0.5)
    cz, sz = math.cos(rz * 0.5), math.sin(rz * 0.5)
    # qy * qx * qz
    qx = (sx, 0.0, 0.0, cx)
    qy = (0.0, sy, 0.0, cy)
    qz = (0.0, 0.0, sz, cz)

    def mul(a, b):
        ax, ay, az, aw = a
        bx, by, bz, bw = b
        return (
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
            aw * bw - ax * bx - ay * by - az * bz,
        )

    x, y, z, w = mul(mul(qy, qx), qz)
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    return (x / n, y / n, z / n, w / n)


def mat4_inverse_translation(t):
    """Обратная матрица для узла без поворота: только сдвиг."""
    m = [1.0, 0.0, 0.0, 0.0,
         0.0, 1.0, 0.0, 0.0,
         0.0, 0.0, 1.0, 0.0,
         -t[0], -t[1], -t[2], 1.0]
    return m


# --------------------------------------------------------------------------
# Сборка glTF
# --------------------------------------------------------------------------
class Binary:
    def __init__(self):
        self.data = bytearray()
        self.views = []
        self.accessors = []

    def _align(self):
        while len(self.data) % 4:
            self.data.append(0)

    def add(self, values, comp_type, type_name, target=None, with_minmax=True):
        sizes = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
        counts = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
        fmt = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}[comp_type]
        width = counts[type_name]
        flat = []
        for v in values:
            if isinstance(v, (list, tuple)):
                flat.extend(v)
            else:
                flat.append(v)
        assert len(flat) % width == 0, (len(flat), width)
        self._align()
        offset = len(self.data)
        self.data.extend(struct.pack("<" + fmt * len(flat), *flat))
        view = {"buffer": 0, "byteOffset": offset,
                "byteLength": len(self.data) - offset}
        if target is not None:
            view["target"] = target
        self.views.append(view)
        acc = {"bufferView": len(self.views) - 1, "componentType": comp_type,
               "count": len(flat) // width, "type": type_name}
        if with_minmax and comp_type == 5126:
            cols = [flat[i::width] for i in range(width)]
            acc["min"] = [min(c) for c in cols]
            acc["max"] = [max(c) for c in cols]
        elif with_minmax and type_name in ("VEC3", "SCALAR"):
            cols = [flat[i::width] for i in range(width)]
            acc["min"] = [min(c) for c in cols]
            acc["max"] = [max(c) for c in cols]
        self.accessors.append(acc)
        return len(self.accessors) - 1


def build(root_nodes, nodes, binary, animations, skin, mesh):
    gltf = {
        "asset": {"version": "2.0", "generator": "Arena Victrix combat clip baker"},
        "scene": 0,
        "scenes": [{"nodes": root_nodes}],
        "nodes": nodes,
        "meshes": [mesh],
        "materials": [{
            "name": "ClipMarker",
            "pbrMetallicRoughness": {"baseColorFactor": [0.9, 0.2, 0.2, 1.0],
                                     "metallicFactor": 0.0, "roughnessFactor": 1.0},
            "alphaMode": "OPAQUE",
            "doubleSided": False,
        }],
        "skins": [skin],
        "animations": animations,
        "accessors": binary.accessors,
        "bufferViews": binary.views,
        "buffers": [{"byteLength": len(binary.data)}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    bin_data = bytes(binary.data)
    while len(bin_data) % 4:
        bin_data += b"\x00"
    total = 12 + 8 + len(js) + 8 + len(bin_data)
    out = bytearray()
    out += b"glTF" + struct.pack("<II", 2, total)
    out += struct.pack("<I", len(js)) + b"JSON" + js
    out += struct.pack("<I", len(bin_data)) + b"BIN\x00" + bin_data
    return bytes(out)


def make_file(clips: dict) -> bytes:
    binary = Binary()

    # ---- узлы: Armature → кости
    name_to_index = {}
    nodes = []
    armature_index = 0
    nodes.append({"name": "Armature", "children": []})

    # порядок SKELETON гарантирует, что родитель уже существует
    for name, parent, offset in SKELETON:
        idx = len(nodes)
        name_to_index[name] = idx
        node = {"name": name, "translation": list(offset)}
        nodes.append(node)
        if parent is None:
            nodes[armature_index]["children"].append(idx)
        else:
            parent_idx = name_to_index[parent]
            nodes[parent_idx].setdefault("children", []).append(idx)

    # ---- скиннинг-меш: крошечный октаэдр на бёдрах, весь вес — на Hips
    hips_index = name_to_index["Hips"]
    hips_world = (0.0, 0.95, 0.0)
    s = 0.05
    verts = [
        (0.0, s, 0.0), (s, 0.0, 0.0), (0.0, 0.0, s),
        (-s, 0.0, 0.0), (0.0, 0.0, -s), (0.0, -s, 0.0),
    ]
    verts = [(hips_world[0] + v[0], hips_world[1] + v[1], hips_world[2] + v[2]) for v in verts]
    tris = [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 1, 5, 2, 1, 5, 3, 2, 5, 4, 3, 5, 1, 4]

    joints = [name_to_index[name] for name, _, _ in SKELETON]
    hips_joint_slot = joints.index(hips_index)
    joints_attr = []
    weights_attr = []
    for _ in verts:
        joints_attr.append([hips_joint_slot, 0, 0, 0])
        weights_attr.append([1.0, 0.0, 0.0, 0.0])

    pos_acc = binary.add(verts, 5126, "VEC3", target=34962)
    joints_acc = binary.add(joints_attr, 5123, "VEC4", target=34962)
    weights_acc = binary.add(weights_attr, 5126, "VEC4", target=34962)
    index_acc = binary.add(tris, 5123, "SCALAR", target=34963)

    mesh = {
        "name": "ClipMarker",
        "primitives": [{
            "attributes": {"POSITION": pos_acc, "JOINTS_0": joints_acc, "WEIGHTS_0": weights_acc},
            "indices": index_acc,
            "material": 0,
            "mode": 4,
        }],
    }

    # ---- inverse bind matrices
    ibm = []
    world = {}

    def world_of(name):
        if name in world:
            return world[name]
        entry = next(b for b in SKELETON if b[0] == name)
        parent = entry[1]
        local = entry[2]
        if parent is None:
            world[name] = list(local)
        else:
            p = world_of(parent)
            world[name] = [p[0] + local[0], p[1] + local[1], p[2] + local[2]]
        return world[name]

    for name, _, _ in SKELETON:
        ibm.extend(mat4_inverse_translation(world_of(name)))
    ibm_acc = binary.add(ibm, 5126, "MAT4", with_minmax=False)

    mesh_index_offset = len(nodes)
    nodes.append({"name": "ClipMarker", "mesh": 0, "skin": 0})

    skin = {"joints": joints, "inverseBindMatrices": ibm_acc,
            "skeleton": name_to_index["Root"]}

    # ---- анимации
    animations = []
    for clip_name, (duration, keys) in clips.items():
        # времена и кватернионы по каждой кости, что вообще двигается
        moving = sorted({bone for _, p in keys for bone in p})
        moving = [b for b in moving if b in name_to_index]
        times = [k[0] for k in keys]
        if times[-1] < duration:
            times.append(duration)
            keys = keys + [(duration, dict(keys[-1][1]))]
        time_acc = binary.add(times, 5126, "SCALAR")

        channels = []
        samplers = []
        for bone in moving:
            quats = []
            for _, p in keys:
                quats.append(quat_yxz(p.get(bone, STANCE.get(bone, (0.0, 0.0, 0.0)))))
            out_acc = binary.add(quats, 5126, "VEC4")
            samplers.append({"input": time_acc, "output": out_acc,
                             "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1,
                             "target": {"node": name_to_index[bone], "path": "rotation"}})
        animations.append({"name": clip_name, "channels": channels, "samplers": samplers})

    return build([armature_index, mesh_index_offset], nodes, binary, animations, skin, mesh)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for rel, builder in FILES:
        path = OUT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        data = make_file(builder())
        path.write_bytes(data)
        print("wrote %-46s %7.1f KiB" % (rel, len(data) / 1024.0))


if __name__ == "__main__":
    main()
