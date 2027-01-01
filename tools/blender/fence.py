"""The fence players build (branch f12-window-fence-bed): one metre of the picket fence of the
yards (realpilot_env_yards.py, assets_style_a_yards.py), its gate and the leaf of the gate.
Half a post stands at each end, so two pieces side by side share a whole one.

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/fence.py

Writes <name>.glb of both environment sets, the same size in each:
  assets/models/style_a/          vertex colours
  assets/models/realpilot/env/    the shared photo-texture layers
"""

import math
import random
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a as style  # noqa: E402
import assets_style_a_buildings as buildings  # noqa: E402
import realpilot_env_common as common  # noqa: E402
from realpilot_env_yards import P, aged, build, grey  # noqa: E402

MAX_TRIANGLES = 400
TIP = 0.045
PICKET_Y = (-0.034, -0.006)


def fence(post, rail, picket, _iron):
    for x in (-0.47, 0.47):
        post((x, 0, 0.405), (0.06, 0.13, 0.81))
    for z in (0.27, 0.58):
        rail((0, 0.014, z), (0.88, 0.04, 0.07))
    for i in range(6):
        picket(-0.365 + i * 0.146, 0.094, 0.05, 0.70)


def fence_gate(post, _rail, _picket, _iron):
    for x in (-0.45, 0.45):
        post((x, 0, 0.43), (0.10, 0.14, 0.86))


def fence_gate_leaf(_post, rail, picket, iron):
    """Hangs on x = 0 and reaches to the other post."""
    low, high = 0.22, 0.60
    for z in (low, high):
        rail((0.40, 0.014, z), (0.77, 0.04, 0.07))
    rise, run = high - low - 0.06, 0.66
    rail((0.40, 0.012, (low + high) / 2), (math.hypot(rise, run), 0.03, 0.06), (0, -math.atan2(rise, run), 0))
    for i in range(5):
        picket(0.072 + i * 0.164, 0.10, 0.07, 0.72)
    for z in (low, high):
        iron((0.10, -0.040, z), (0.18, 0.010, 0.030))
    iron((0.755, -0.042, 0.50), (0.05, 0.014, 0.07))


def outline(x, width, z0, z1):
    half = width / 2
    return [(x - half, z0), (x + half, z0), (x + half, z1), (x, z1 + TIP), (x - half, z1)]


def style_a(name, layout):
    p = buildings.Parts()
    tones = ("plank_light", "plank", "plank_dark")
    made = []

    def picket(x, width, z0, z1):
        points = outline(x, width, z0, z1)
        p.add([(px, y, pz) for y in PICKET_Y for px, pz in points],
              [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5), *((i, i + 5, (i + 1) % 5 + 5, (i + 1) % 5) for i in range(5))],
              tones[len(made) % 3])
        made.append(x)

    def board(key):
        def place(center, size, rot=None):
            if rot is None:
                p.box(center, size, key)
                return
            c, s = math.cos(rot[1]), math.sin(rot[1])
            x, y, z = (v / 2 for v in size)
            p.add([(center[0] + c * a + s * b, center[1] + d, center[2] - s * a + c * b)
                   for b in (-z, z) for a, d in ((-x, -y), (x, -y), (x, y), (-x, y))],
                  [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], key)
        return place

    layout(board("timber"), board("plank_dark"), picket, board("iron"))
    obj = buildings.mesh_object(name, p, buildings.palette_material())
    style.polish_mesh(obj)
    style.export_asset(name, [obj], common.STYLE_A)


def realistic(name, layout):
    rng = random.Random(23)
    p = P()

    def picket(x, width, z0, z1):
        tone, warm = rng.uniform(0.86, 1.0), rng.uniform(-0.04, 0.04)
        p.prism(outline(x, width, z0, z1), *PICKET_Y, "planks_v", (tone + warm, tone, tone - warm), skip_sides=(0,))

    def board(shade):
        def place(center, size, rot=None):
            p.wood(center, size, grey(shade), rot)
        return place

    def iron(center, size, rot=None):
        p.fbox(center, size, "rust_metal", (0.34, 0.33, 0.33), rot)

    layout(board(0.93), board(0.84), picket, iron)
    print("[fence]", common.export(build(name, p, aged(0.4, 0.7)), name, MAX_TRIANGLES))


if __name__ == "__main__":
    for make in (fence, fence_gate, fence_gate_leaf):
        common.reset_scene()
        style_a(make.__name__, make)
        common.reset_scene()
        realistic(make.__name__, make)
