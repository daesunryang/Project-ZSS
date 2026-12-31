"""The workbench players build (branch f12-workbench): the workbench of the workshops
(realpilot_env_furniture4.py, assets_style_a_housing.py) on one tile of the building grid.
The side one works at is -Y here, +Z in the game.

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/workbench.py

Writes the piece of both environment sets, the same size in each:
  assets/models/style_a/workbench.glb             vertex colours
  assets/models/realpilot/env/workbench.glb       the shared photo-texture layers
"""

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a as style  # noqa: E402
import assets_style_a_buildings as buildings  # noqa: E402
import realpilot_env_common as common  # noqa: E402
from realpilot_env_furniture2 import CHROME, METAL, PAINT, WOOD, WOOD_PALE, soft_age  # noqa: E402
from realpilot_env_furniture4 import rusty  # noqa: E402
from realpilot_env_furniture_kit import Piece, bar_handle, grey, hsh, mul, rot, shift, worn  # noqa: E402

ASSET = "workbench"
MAX_TRIANGLES = 1500
HALF = 0.49  # two benches side by side do not touch
LEG = 0.42


def style_a():
    p = buildings.Parts()
    for x in (-LEG + .02, LEG - .02):
        for y in (-.239, .239):
            p.box((x, y, .437), (.10, .10, .874), "iron")
    p.box((0, 0, .275), (.88, .53, .065), "plank_dark")
    p.box((0, 0, .884), (2 * HALF, .67, .072), "plank_light")
    p.box((-.32, -.20, .97), (.20, .20, .10), "blue")
    p.box((-.32, -.263, 1.064), (.17, .165, .08), "flashing")
    p.box((.12, .10, .945), (.52, .11, .05), "stone")
    p.box((-.18, 0, .39), (.44, .24, .16), "red")
    obj = buildings.mesh_object(ASSET, p, buildings.palette_material())
    style.polish_mesh(obj)
    style.export_asset(ASSET, [obj], common.STYLE_A)


def realistic():
    p = Piece(ASSET)
    steel = (0.36, 0.42, 0.46)
    for x in (-LEG, LEG):
        for y in (-0.27, 0.27):
            p.soft.span(x - 0.03, x + 0.03, y - 0.03, y + 0.03, 0.0, 0.86, "rust_metal", steel, skip="bt")
    for y in (-0.285, 0.285):
        for low, high in ((0.76, 0.86), (0.22, 0.28)):
            p.hard.span(-LEG, LEG, y - 0.006, y + 0.006, low, high, "rust_metal", steel, skip="lr")
    p.soft.span(-LEG + 0.01, LEG - 0.01, -0.27, 0.27, 0.28, 0.31, "planks", grey(0.8))
    planks = p.group(bevel=0.006)
    for index in range(3):
        y0 = -0.335 + index * 0.223
        planks.span(-HALF, HALF, y0 + 0.002, y0 + 0.221, 0.86, 0.92, "planks", grey(0.92 + 0.08 * hsh(index, 4, 2)), div=0.5)
    # Vice at the front left.
    iron = (0.26, 0.34, 0.50)
    p.soft.span(-0.42, -0.22, -0.29, -0.10, 0.92, 0.955, PAINT, iron)
    p.soft.span(-0.38, -0.26, -0.30, -0.13, 0.955, 1.05, PAINT, iron)
    p.soft.span(-0.40, -0.24, -0.20, -0.165, 1.03, 1.104, PAINT, mul(iron, grey(1.1)))
    p.soft.span(-0.40, -0.24, -0.335, -0.30, 0.99, 1.104, PAINT, mul(iron, grey(1.1)))
    p.round.cyl((-0.32, -0.335, 1.01), (-0.32, -0.16, 1.01), 0.016, METAL, CHROME, sides=6)
    # At the back, out of the way of the hands: a hand saw, a hammer, a jar of bolts.
    p.hard.quad([(-0.02, 0.18, 0.923), (0.44, 0.14, 0.923), (0.44, 0.23, 0.923), (-0.02, 0.28, 0.923)], PAINT, (0.66, 0.68, 0.74), (0, 0, 1))
    p.fine.span(-0.14, -0.01, 0.17, 0.29, 0.921, 0.946, "wood_furniture", WOOD_PALE)
    start = (p.soft.mark(), p.round.mark())
    p.round.cyl((0.0, 0.0, 0.94), (0.28, 0.0, 0.94), 0.014, "wood_furniture", WOOD, sides=6)
    p.soft.span(0.26, 0.31, -0.05, 0.05, 0.921, 0.962, PAINT, (0.30, 0.30, 0.32))
    turn = shift(-0.02, 0.05, 0) @ rot("Z", 6)
    p.soft.move(start[0], turn)
    p.round.move(start[1], turn)
    p.round.lathe((-0.36, 0.20, 0.92), [(0.04, 0), (0.04, 0.09), (0.032, 0.10), (0.032, 0.115), (0.0, 0.115)], PAINT, (0.60, 0.66, 0.70), sides=8, caps="",
                  colors=[(0.50, 0.52, 0.50), (0.60, 0.66, 0.70), (0.3, 0.3, 0.32), (0.3, 0.3, 0.32)])
    # Lower board: tool box, oil can.
    p.soft.span(-0.37, 0.07, -0.14, 0.10, 0.31, 0.47, PAINT, (0.74, 0.16, 0.12))
    p.soft.span(-0.38, 0.08, -0.15, 0.11, 0.47, 0.50, PAINT, (0.66, 0.14, 0.11))
    bar_handle(p.round, -0.15, -0.15, 0.40, 0.14, color=CHROME)
    p.round.lathe((0.26, 0.0, 0.31), [(0.07, 0), (0.07, 0.12), (0.02, 0.17), (0.012, 0.26)], PAINT, (0.30, 0.44, 0.30), sides=8, caps="t")
    obj = p.build(ASSET, worn(0.25, 0.4, grain=0.08, edge=1.14, extra=rusty(4)), soft_age(0.0001, 0.0))
    print("[workbench]", common.export(obj, ASSET, MAX_TRIANGLES))


if __name__ == "__main__":
    buildings.remove_objects()
    style_a()
    common.reset_scene()
    realistic()
