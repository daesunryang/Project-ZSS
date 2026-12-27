"""The campfire's base (branch campfire): a ring of stones around charred logs and ash.
The flames, smoke and light are drawn by the client (scripts/presentation/campfire_view.gd).

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/campfire.py

Writes the piece of both environment sets, the same shape in each:
  assets/models/style_a/campfire.glb             vertex colours
  assets/models/realpilot/env/campfire.glb       the shared photo-texture layers
"""

import math
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a as style  # noqa: E402
import realpilot_env_common as common  # noqa: E402
from realpilot_env_furniture_kit import Piece, grey, hsh, mix, mul, vnoise  # noqa: E402
from realpilot_env_nature import boulder  # noqa: E402

ASSET = "campfire"
STONES = 10
RING_M = 0.365
LOGS = 5
ASH_M = 0.31
MAX_TRIANGLES = 1500
SOOT = (0.10, 0.09, 0.085)
STONE = (1.0, 0.90, 0.98)  # takes the moss green out of the rock layer


def stones():
    """[(points, faces)] of the ring, long side along the ring."""
    rows = []
    for i in range(STONES):
        angle = math.tau * (i + 0.24 * (hsh(i, 1, 5) - 0.5)) / STONES
        size = 0.86 + 0.28 * hsh(i, 2, 5)
        points, faces = boulder(11 + i, 1, (0.0, 0.0, 0.0), (0.078 + 0.014 * hsh(i, 7, 5), 0.112 * size, 0.088 * size), 3)
        turn = Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((RING_M, 0.0, 0.0))
        rows.append(([tuple(turn @ Vector(p)) for p in points], faces))
    return rows


def logs():
    """[(outer end, inner end, radius)]: they lean together over the ash."""
    rows = []
    for i in range(LOGS):
        angle = math.tau * i / LOGS + 0.4 + 0.5 * (hsh(i, 3, 5) - 0.5)
        radius = 0.034 + 0.012 * hsh(i, 4, 5)
        far = 0.24 + 0.03 * hsh(i, 5, 5)
        rows.append(((far * math.cos(angle), far * math.sin(angle), radius * 1.15),
                     (-0.06 * math.cos(angle + 0.6), -0.06 * math.sin(angle + 0.6), 0.17 + 0.07 * hsh(i, 6, 5)), radius))
    return rows


def ash():
    """A low heap of ash, open below."""
    sides = 12
    ring = [(ASH_M * math.cos(math.tau * k / sides), ASH_M * math.sin(math.tau * k / sides), 0.0) for k in range(sides)]
    return ring + [(0.0, 0.0, 0.045)], [(k, (k + 1) % sides, sides) for k in range(sides)]


def style_a():
    mesh = style.MeshParts()
    for points, faces in stones():
        mesh.add(points, faces, "stone")
    for start, end, radius in logs():
        mesh.limb(start, end, radius, radius * 0.9, "bark_dark", sides=7)
    mesh.add(*ash(), "iron")
    palette = style.material("Style A face palette", (1, 1, 1, 1), vertex_colors=True)
    materials = {key: style.material(key, style.color(key)) for key in style.SWATCHES}
    obj = style.mesh_object(ASSET, mesh, materials, palette)
    style.polish_mesh(obj, weighted=False, budget_fraction=0.0)
    style.export_asset(ASSET, [obj], common.STYLE_A)


def realistic():
    p = Piece(ASSET)
    rough = p.group(smooth=80)
    for points, faces in stones():
        rough.add(points, faces, "rock", STONE)
    for start, end, radius in logs():
        p.round.cylinder(start, end, radius, "bark", grey(0.8), sides=8, end_radius=radius * 0.9)
    p.round.add(*ash(), "rock", (0.62, 0.60, 0.58))

    def burnt(point, _normal, key, color):
        out = math.hypot(point.x, point.y)
        if key == "bark":
            return mix(color, SOOT, min(1.0, max(0.0, 1.0 - (out - 0.10) / 0.20)))
        if out < ASH_M:  # the ash and the side of the stones towards the fire
            return mix(color, SOOT, 0.35 + 0.5 * vnoise(point.x * 16.0, point.y * 16.0, 4) if point.z < 0.05 else 0.6)
        return mul(color, grey(0.80 + 0.25 * vnoise(point.x * 9.0, point.y * 9.0 + point.z * 7.0, 2)))
    obj = p.build(ASSET, burnt, ao=0.7)
    print("[campfire]", common.export(obj, ASSET, MAX_TRIANGLES))


if __name__ == "__main__":
    common.reset_scene()
    style_a()
    common.reset_scene()
    realistic()
