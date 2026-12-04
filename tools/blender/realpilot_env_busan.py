"""LAST HAVEN step 2 environment: the kit of the real Busan map (branch art-real-busan).

Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_busan.py

Writes assets/models/realpilot/env/busan/<piece>.glb. These pieces have no Style A piece of
the same name: the game (scripts/presentation/busan_kit.gd) copies them, moved and scaled,
into ONE mesh per map cell, so however many windows a street has they are one draw call.

Axes while building (Blender): X along the wall, -Y out of the wall, Z up. In the game
(Godot): x along the wall, y up, +z out of the wall.
  * a wall piece has its origin on the wall plane; a window at the middle of the bottom edge
    of its opening (the wall behind it is cut open by the shader of the building's box, so
    the reveal, the frame and the glass really lie RECESS_M behind the wall)
  * a roof piece stands on its origin
  * "unit" pieces fill -0.5..0.5 and are scaled by the game
Colours are linear multipliers of the texture; the "plastic" layer has no texture, so there
the vertex colour is the colour.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

from mathutils import Vector  # noqa: E402

import realpilot_env_common as common  # noqa: E402
from realpilot_env_common import Parts  # noqa: E402

FOLDER = "busan/"
RECESS_M = 0.11
FRAME_M = 0.06
ALUMINIUM = (0.62, 0.63, 0.62)
WHITE_FRAME = (0.80, 0.80, 0.77)
BRONZE = (0.16, 0.14, 0.12)
REVEAL = (0.78, 0.78, 0.76)
REVEAL_TOP = (0.5, 0.5, 0.5)
STEEL = (0.42, 0.43, 0.44)
YELLOW = (0.80, 0.60, 0.10)
PVC = (0.50, 0.51, 0.50)
AC_WHITE = (0.72, 0.72, 0.68)
DARK = (0.08, 0.08, 0.09)


def rect(parts, origin, u, v, key, color=common.WHITE):
    """A quad with corners origin, +u, +u+v, +v. It faces u x v."""
    o, a, b = Vector(origin), Vector(u), Vector(v)
    parts.add([tuple(o), tuple(o + a), tuple(o + a + b), tuple(o + b)], [(0, 1, 2, 3)], key, color)


def front(parts, x0, x1, z0, z1, y, key, color=common.WHITE):
    """A quad in the wall plane at depth y that faces out of the wall (-Y)."""
    rect(parts, (x0, y, z0), (x1 - x0, 0, 0), (0, 0, z1 - z0), key, color)


def window(name, width, height, frame, mullions, sill=True, bars=0, rail=False, budget=80):
    """An opening of width x height cut RECESS_M into the wall: reveal, frame, glass, sill."""
    parts = Parts()
    half = width / 2
    # The reveal: the four sides of the hole in the wall.
    rect(parts, (-half, 0, 0), (0, RECESS_M, 0), (0, 0, height), "plaster", REVEAL)
    rect(parts, (half, 0, 0), (0, 0, height), (0, RECESS_M, 0), "plaster", REVEAL)
    rect(parts, (-half, 0, 0), (width, 0, 0), (0, RECESS_M, 0), "plaster", REVEAL)
    rect(parts, (-half, 0, height), (0, RECESS_M, 0), (width, 0, 0), "plaster", REVEAL_TOP)
    # The frame: a ring and its bars, all in one plane at the back of the reveal.
    y = RECESS_M
    front(parts, -half, half, 0, FRAME_M, y, "plastic", frame)
    front(parts, -half, half, height - FRAME_M, height, y, "plastic", frame)
    front(parts, -half, -half + FRAME_M, FRAME_M, height - FRAME_M, y, "plastic", frame)
    front(parts, half - FRAME_M, half, FRAME_M, height - FRAME_M, y, "plastic", frame)
    for index in range(mullions):
        x = -half + width * (index + 1) / (mullions + 1)
        front(parts, x - FRAME_M * 0.45, x + FRAME_M * 0.45, FRAME_M, height - FRAME_M, y - 0.012, "plastic", frame)
    front(parts, -half + FRAME_M, half - FRAME_M, FRAME_M, height - FRAME_M, y + 0.015, "glass")
    if sill:
        parts.box((0, -0.02, -0.03), (width + 0.12, 0.16, 0.06), "concrete", (0.92, 0.92, 0.9))
    # Security bars in front of the glass (flat strips), as on a ground or second floor.
    for index in range(bars):
        x = -half + width * (index + 0.5) / bars
        front(parts, x - 0.012, x + 0.012, 0.02, height - 0.02, 0.02, "plastic", STEEL)
    if bars:
        for z in (height * 0.25, height * 0.75):
            front(parts, -half, half, z - 0.012, z + 0.012, 0.015, "plastic", STEEL)
    # The rail of an enclosed balcony: two bars standing a hand off the wall.
    if rail:
        for z in (0.42, 0.62):
            parts.box((0, -0.05, z), (width + 0.06, 0.03, 0.035), "plastic", STEEL)
    obj = common.make_object(name, parts)
    return common.export(obj, FOLDER + name, budget, check=False)


def ac_unit():
    """The outdoor unit of an air conditioner on two brackets under a window."""
    parts = Parts()
    parts.box((0, -0.21, 0.275), (0.80, 0.30, 0.55), "plastic", AC_WHITE)
    # The fan grille: a dark disc on the front.
    sides = 10
    ring = [(-0.12 + 0.2 * math.cos(math.tau * i / sides), -0.365, 0.275 + 0.2 * math.sin(math.tau * i / sides)) for i in range(sides)]
    parts.add(ring, [tuple(range(sides))], "plastic", DARK)
    front(parts, 0.2, 0.34, 0.08, 0.47, -0.363, "plastic", (0.5, 0.5, 0.48))
    for x in (-0.3, 0.3):
        parts.box((x, -0.19, -0.02), (0.04, 0.38, 0.04), "plastic", STEEL)
    obj = common.make_object("ac_unit", parts)
    return common.export(obj, FOLDER + "ac_unit", 80, check=False)


def pipe(name, radius, color, clamps):
    """One metre of pipe standing a little off the wall (the game scales it to the wall)."""
    parts = Parts()
    y = -(radius + 0.03)
    parts.cylinder((0, y, 0), (0, y, 1), radius, "plastic", color, sides=6, caps=False)
    for z in clamps:
        parts.box((0, y * 0.5, z), (radius * 3.2, -y + radius * 0.5, 0.012), "plastic", STEEL)
    obj = common.make_object(name, parts, smooth_angle=math.radians(70))
    return common.export(obj, FOLDER + name, 60, check=False)


def gas_meter():
    parts = Parts()
    parts.box((0, -0.1, 0.2), (0.24, 0.14, 0.28), "plastic", (0.55, 0.56, 0.55))
    front(parts, -0.07, 0.07, 0.24, 0.31, -0.172, "plastic", DARK)
    for x in (-0.07, 0.07):
        parts.cylinder((x, -0.1, 0.34), (x, -0.1, 0.6), 0.018, "plastic", YELLOW, sides=5, caps=False)
    parts.cylinder((-0.07, -0.1, 0.6), (-0.5, -0.1, 0.6), 0.018, "plastic", YELLOW, sides=5, caps=False)
    obj = common.make_object("gas_meter", parts)
    return common.export(obj, FOLDER + "gas_meter", 60, check=False)


def canopy():
    """A small plastic canopy over a window (seen from above and from below)."""
    parts = Parts()
    width, out, drop, top = 1.8, 0.62, 0.22, 0.34
    a, b = (-width / 2, 0, top), (width / 2, 0, top)
    c, d = (width / 2, -out, top - drop), (-width / 2, -out, top - drop)
    parts.add([a, b, c, d], [(0, 3, 2, 1), (0, 1, 2, 3)], "plastic", common.WHITE)
    for x in (-width / 2, width / 2):
        parts.box((x, -out / 2, top - drop / 2 - 0.02), (0.025, out, 0.025), "plastic", (0.45, 0.45, 0.45))
    obj = common.make_object("canopy", parts)
    return common.export(obj, FOLDER + "canopy", 40, check=False)


def unit_box(name, side_shade):
    """-0.5..0.5 box, plain colour: its front (-Y) at full colour, the other faces darker."""
    parts = Parts()
    h = 0.5
    front(parts, -h, h, -h, h, -h, "plastic", common.WHITE)
    shade = (side_shade,) * 3
    rect(parts, (h, h, -h), (-1, 0, 0), (0, 0, 1), "plastic", shade)
    rect(parts, (-h, h, -h), (0, -1, 0), (0, 0, 1), "plastic", shade)
    rect(parts, (h, -h, -h), (0, 1, 0), (0, 0, 1), "plastic", shade)
    rect(parts, (-h, -h, h), (1, 0, 0), (0, 1, 0), "plastic", shade)
    rect(parts, (-h, h, -h), (1, 0, 0), (0, -1, 0), "plastic", shade)
    obj = common.make_object(name, parts, merge=0.0)
    return common.export(obj, FOLDER + name, 12, check=False)


def sign_vertical():
    """A sign that stands out from the wall, read from both ways along the street."""
    parts = Parts()
    out, tall, thick = 0.62, 2.3, 0.14
    y = -(0.12 + out / 2)
    parts.box((0, y, tall / 2), (thick, out, tall), "plastic", (0.55, 0.55, 0.55))
    for side in (-1, 1):
        x = side * (thick / 2 + 0.004)
        u = (0, -out + 0.08, 0) if side < 0 else (0, out - 0.08, 0)
        o = (x, -0.16, 0.05) if side < 0 else (x, -0.12 - out + 0.04, 0.05)
        rect(parts, o, u, (0, 0, tall - 0.1), "plastic", common.WHITE)
        # Pale blocks where the letters are.
        for index in range(4):
            z = 0.25 + index * 0.5
            o2 = (x + side * 0.003, -0.24, z) if side < 0 else (x + side * 0.003, -0.12 - out + 0.12, z)
            u2 = (0, -out + 0.24, 0) if side < 0 else (0, out - 0.24, 0)
            rect(parts, o2, u2, (0, 0, 0.36), "plastic", (2.2, 2.2, 2.0))
    for z in (0.3, tall - 0.3):
        parts.box((0, -0.06, z), (0.04, 0.12, 0.04), "plastic", STEEL)
    obj = common.make_object("sign_vertical", parts)
    return common.export(obj, FOLDER + "sign_vertical", 80, check=False)


def shop_glass():
    """One pane of a shop front, -0.5..0.5 wide and high, on the front of its box."""
    parts = Parts()
    h, f, y = 0.5, 0.035, -0.5
    front(parts, -h, h, -h, -h + f * 2, y, "plastic", ALUMINIUM)
    front(parts, -h, h, h - f, h, y, "plastic", ALUMINIUM)
    front(parts, -h, -h + f, -h + f * 2, h - f, y, "plastic", ALUMINIUM)
    front(parts, h - f, h, -h + f * 2, h - f, y, "plastic", ALUMINIUM)
    front(parts, -h + f, h - f, -h + f * 2, h - f, y + 0.3, "glass")
    obj = common.make_object("shop_glass", parts)
    return common.export(obj, FOLDER + "shop_glass", 12, check=False)


def shutter(name, closed):
    """A roller shutter over a pane of a shop front: all the way down, or part of the way."""
    parts = Parts()
    h, y = 0.5, -0.5
    low = -h if closed >= 1.0 else h - closed
    front(parts, -h, h, low + 0.03, h, y - 0.2, "shutter", (0.95, 0.95, 0.95))
    front(parts, -h, h, low, low + 0.03, y - 0.3, "plastic", STEEL)
    if closed < 1.0:
        f = 0.035
        front(parts, -h, -h + f, -h, low, y, "plastic", ALUMINIUM)
        front(parts, h - f, h, -h, low, y, "plastic", ALUMINIUM)
        front(parts, -h, h, -h, -h + f * 2, y, "plastic", ALUMINIUM)
        front(parts, -h + f, h - f, -h + f * 2, low, y + 0.3, "glass")
    obj = common.make_object(name, parts)
    return common.export(obj, FOLDER + name, 12, check=False)


def water_tank():
    """The yellow plastic water tank of a house roof on its steel stand."""
    parts = Parts()
    radius, low, high = 0.68, 0.5, 1.72
    parts.cylinder((0, 0, low), (0, 0, high), radius, "plastic", YELLOW, sides=12, caps=False)
    parts.cylinder((0, 0, high), (0, 0, high + 0.2), radius, "plastic", (0.72, 0.54, 0.09), sides=12, end_radius=0.24, caps=False)
    parts.cylinder((0, 0, high + 0.2), (0, 0, high + 0.27), 0.24, "plastic", (0.2, 0.2, 0.2), sides=12)
    for z in (low + 0.4, low + 0.8):
        parts.cylinder((0, 0, z), (0, 0, z + 0.05), radius + 0.02, "plastic", (0.66, 0.5, 0.08), sides=12, caps=False)
    parts.box((0, 0, low - 0.03), (1.3, 1.3, 0.06), "rust_metal")
    for x in (-0.6, 0.6):
        for y in (-0.6, 0.6):
            parts.box((x, y, (low - 0.06) / 2), (0.06, 0.06, low - 0.06), "rust_metal")
    obj = common.make_object("water_tank", parts, smooth_angle=math.radians(50))
    return common.export(obj, FOLDER + "water_tank", 220, check=False)


def water_tank_panel():
    """The panel water tank of an apartment or shop building roof."""
    parts = Parts()
    parts.box((0, 0, 1.05), (2.4, 1.8, 1.5), "plastic", (0.70, 0.72, 0.70))
    parts.box((0, 0, 1.83), (2.5, 1.9, 0.06), "plastic", (0.6, 0.62, 0.6))
    for x in (-1.2, -0.6, 0.0, 0.6, 1.2):
        parts.box((x, 0, 1.05), (0.05, 1.84, 1.5), "plastic", (0.55, 0.57, 0.55))
    for y in (-0.7, 0.7):
        parts.box((0, y, 0.15), (2.6, 0.25, 0.3), "concrete")
    obj = common.make_object("water_tank_panel", parts)
    return common.export(obj, FOLDER + "water_tank_panel", 120, check=False)


def stair_room():
    """The stair head on a flat roof: a small room with a steel door and a slab on top."""
    parts = Parts()
    w, d, tall = 2.8, 3.2, 2.35
    parts.box((0, 0, tall / 2), (w, d, tall), "dryvit", (0.9, 0.9, 0.88))
    parts.box((0, 0, tall + 0.07), (w + 0.3, d + 0.3, 0.14), "concrete")
    front(parts, -0.45, 0.45, 0.02, 2.0, -d / 2 - 0.01, "rust_metal", (0.7, 0.8, 0.75))
    rect(parts, (w / 2 + 0.01, 0.3, 1.2), (0, -0.6, 0), (0, 0, 0.5), "glass")
    obj = common.make_object("stair_room", parts)
    return common.export(obj, FOLDER + "stair_room", 40, check=False)


def utility_pole():
    """A concrete utility pole with a cross arm, a transformer and a street light."""
    parts = Parts()
    tall = 9.0
    parts.cylinder((0, 0, 0), (0, 0, tall), 0.16, "concrete", (0.9, 0.9, 0.88), sides=6, end_radius=0.1)
    for z, half in ((tall - 0.4, 1.0), (tall - 1.2, 0.8)):
        parts.box((0, 0, z), (half * 2, 0.07, 0.07), "plastic", STEEL)
        for x in (-half + 0.1, 0.0 if half < 1.0 else -0.35, half - 0.1):
            parts.box((x, 0, z + 0.1), (0.05, 0.05, 0.14), "plastic", (0.75, 0.75, 0.72))
    parts.cylinder((0.3, 0, tall - 2.5), (0.3, 0, tall - 1.7), 0.2, "plastic", (0.45, 0.47, 0.48), sides=8)
    parts.box((0, -0.5, 6.2), (0.05, 1.0, 0.05), "plastic", STEEL)
    parts.box((0, -1.0, 6.15), (0.2, 0.4, 0.08), "plastic", (0.6, 0.6, 0.58))
    obj = common.make_object("utility_pole", parts, smooth_angle=math.radians(50))
    return common.export(obj, FOLDER + "utility_pole", 200, check=False)


def main():
    common.reset_scene()
    lines = [
        window("win_home", 1.5, 1.2, WHITE_FRAME, 1),
        window("win_home_bars", 1.5, 1.2, WHITE_FRAME, 1, bars=7),
        window("win_apartment", 2.1, 1.5, ALUMINIUM, 2, rail=True),
        window("win_shop", 2.0, 1.6, BRONZE, 1, sill=False),
        ac_unit(),
        pipe("drain_pipe", 0.05, PVC, (0.5,)),
        pipe("gas_pipe", 0.02, YELLOW, (0.5,)),
        gas_meter(),
        canopy(),
        unit_box("unit_box", 0.62),
        sign_vertical(),
        shop_glass(),
        shutter("shutter_closed", 1.0),
        shutter("shutter_half", 0.45),
        water_tank(),
        water_tank_panel(),
        stair_room(),
        utility_pole(),
    ]
    for line in lines:
        print("RESULT " + line)


main()
