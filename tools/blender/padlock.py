"""The padlock of a locked storage box (F-4, branch f4-box-lock), with Blender 5.3.

Run from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/padlock.py

An old brass padlock, larger than life so that it is seen from the game's camera. It is made in the
place it has on the box (0.8 x 0.55 x 0.65 m, its front at -Y here and +Z in the game), hanging on a
staple of the hasp, for both environment sets:
  assets/models/style_a/padlock.glb          vertex colours
  assets/models/realpilot/env/padlock.glb    the shared photo-texture layers
"""

import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a as style  # noqa: E402
import assets_style_a_buildings as buildings  # noqa: E402
import realpilot_env_common as common  # noqa: E402
from realpilot_env_furniture_kit import Piece, grey, mix, mul, vnoise, worn  # noqa: E402

TRIANGLES = 700
HASP = -0.275  # the front of the hasp
Y = HASP - 0.016
WIDE, DEEP, LOW, HIGH = 0.104, 0.036, 0.318, 0.404
LEG, WIRE, BEND = 0.031, 0.0078, 0.452  # the shackle: half its width, its thickness, where it bends
buildings.SWATCHES.update({"lock_brass": "c99a3c", "lock_dark": "3b352c", "lock_steel": "aab0ae"})


def shackle(steps):
    bend = [(LEG * math.cos(math.pi * i / steps), Y, BEND + LEG * math.sin(math.pi * i / steps)) for i in range(steps + 1)]
    return [(LEG, Y, HIGH - 0.01), *bend, (-LEG, Y, HIGH - 0.01)]


def staple():
    return [(0, HASP + 0.004, 0.496), (0, Y - 0.014, 0.496), (0, Y - 0.014, 0.468), (0, HASP + 0.004, 0.468)]


def in_style():
    p = buildings.Parts()
    middle, front = (LOW + HIGH) / 2, Y - DEEP / 2
    p.box((0, Y, middle), (WIDE, DEEP, HIGH - LOW), "lock_brass")
    p.box((0, front - 0.002, middle), (0.050, 0.004, 0.050), "lock_dark")
    for points, radius in ((shackle(6), WIRE), (staple(), 0.005)):
        for start, end in zip(points, points[1:]):
            p.cylinder(start, end, radius, "lock_steel", sides=6)
    return p


def in_real():
    p = Piece("padlock")
    brass, steel, dark = (0.66, 0.45, 0.15), (0.74, 0.75, 0.76), (0.05, 0.045, 0.04)
    middle, front = (LOW + HIGH) / 2, Y - DEEP / 2
    p.soft.box((0, Y, middle), (WIDE, DEEP, HIGH - LOW), "enamel", brass)
    for z in (LOW + 0.017, HIGH - 0.017):  # the bands of the case
        p.fine.box((0, Y, z), (WIDE + 0.004, DEEP + 0.004, 0.007), "enamel", mul(brass, grey(0.72)))
    p.round.cyl((0, front + 0.002, middle), (0, front - 0.005, middle), 0.020, "enamel", mul(brass, grey(1.15)), sides=12, caps="t")
    p.round.cyl((0, front - 0.004, middle + 0.004), (0, front - 0.0062, middle + 0.004), 0.0055, "plastic", dark, sides=8, caps="t")
    p.hard.box((0, front - 0.0053, middle - 0.005), (0.0055, 0.0018, 0.014), "plastic", dark)
    for x in (-LEG, LEG):
        p.round.cyl((x, Y, HIGH - 0.002), (x, Y, HIGH + 0.005), WIRE + 0.004, "enamel", mul(brass, grey(0.8)), sides=8, caps="t")
    p.round.pipe(shackle(8), WIRE, "steel", steel, sides=8)
    p.round.pipe(staple(), 0.005, "rust_metal", (0.62, 0.64, 0.68), sides=6)

    def used(point, _normal, key, color):
        """Brown where nobody rubs the brass bright, rust on the steel."""
        spot = vnoise(point.x * 60 + 3, point.z * 60 + 7, 4)
        if key == "enamel":
            return mix(color, (0.20, 0.13, 0.06), 1.3 * max(0.0, spot - 0.45))
        return mix(color, (0.33, 0.20, 0.13), 1.2 * max(0.0, spot - 0.5)) if key == "steel" else color
    return p, worn(0.1, 0.0, grain=0.10, edge=1.25, extra=used)


if __name__ == "__main__":
    common.reset_scene()
    obj = buildings.mesh_object("padlock", in_style(), buildings.palette_material())
    style.polish_mesh(obj)
    style.export_asset("padlock", [obj], common.STYLE_A)
    common.reset_scene()
    piece, age = in_real()
    print("[padlock]", common.export(piece.build("padlock", age), "padlock", TRIANGLES))
