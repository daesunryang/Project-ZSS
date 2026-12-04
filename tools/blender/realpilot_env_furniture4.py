"""Step 2 furniture pass, part 3: workshop, industry, vehicles, farm and forecourt
(branch art-real-furniture).

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture4.py
  (optional: -- --only repair_car,drums)

See realpilot_env_furniture_kit.py for the method and realpilot_env_common.py for the rules of
a pilot piece. The two vehicles may use up to 4,000 triangles (PROVISIONAL).
"""

import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_furniture_kit as kit  # noqa: E402
from realpilot_env_furniture_kit import (BLACK, SHADOW, Piece, bar_handle, carton, fronts, goods, grey, hsh, mix, mul, rot, shift,  # noqa: E402
                                         vnoise, worn)
from realpilot_env_furniture2 import AGED, CHROME, METAL, PAINT, STEEL, WOOD, WOOD_DARK, WOOD_PALE, soft_age  # noqa: E402

TAU = math.tau
TYRE = (0.085, 0.085, 0.09)
GLASS = (0.06, 0.085, 0.11)
SAFETY_YELLOW = (0.92, 0.72, 0.16)


def rusty(seed=6, low=0.3, amount=1.5, keys=("rust_metal", PAINT, AGED)):
    def fn(point, normal, key, color):
        if key not in keys:
            return color
        patch = vnoise(point.x * 5.0 + point.y * 7.0, point.z * 5.0 + point.y * 2.0, seed)
        return mix(color, mul(color, (0.86, 0.58, 0.40)), max(0.0, patch - 0.56) * amount + max(0.0, 1.0 - point.z / low) * 0.35)
    return fn


def wheel(g, center, radius, width, axis, hub=(0.62, 0.63, 0.66), sides=14, flat=0.0):
    """A tyre with a dished rim; axis points out of the vehicle."""
    r = radius
    profile = [(r * 0.60, 0.0), (r * 0.92, 0.0), (r, width * 0.14), (r, width * 0.86), (r * 0.92, width), (r * 0.62, width),
               (r * 0.58, width * 0.80), (r * 0.22, width * 0.72), (r * 0.18, width * 0.84), (0.0, width * 0.86)]
    tyre = (0.80, 0.80, 0.80)  # the rubber layer is black by itself
    rubber = [tyre, tyre, (1.0, 1.0, 1.0), tyre, tyre]
    rim = [mul(hub, grey(0.6)), hub, mul(hub, grey(0.8)), mul(hub, grey(0.5))]
    a = [float(v) for v in axis]
    base = [center[i] - a[i] * width / 2 for i in range(3)]
    start = g.mark()
    g.lathe(base, profile[:6], "rubber", tyre, sides=sides, axis=axis, caps="", colors=rubber)
    g.lathe(base, profile[5:], PAINT, hub, sides=sides, axis=axis, caps="", colors=rim)
    if flat > 0.0:
        for index in range(start, len(g.vertices)):
            x, y, z = g.vertices[index]
            if z < center[2] - radius + flat:
                g.vertices[index] = (x, y, center[2] - radius + flat)


def workbench(asset):
    """Workbench: steel angle legs, a thick plank top, a lower board with a tool box and an oil
    can, an engineer's vice, a hammer, a hand saw and a jar of bolts."""
    p = Piece("workbench")
    steel = (0.36, 0.42, 0.46)
    for x in (-0.76, 0.76):
        for y in (-0.27, 0.27):
            p.soft.span(x - 0.03, x + 0.03, y - 0.03, y + 0.03, 0.0, 0.86, "rust_metal", steel, skip="bt")
    for y in (-0.285, 0.285):
        p.hard.span(-0.76, 0.76, y - 0.006, y + 0.006, 0.76, 0.86, "rust_metal", steel, skip="lr")
        p.hard.span(-0.76, 0.76, y - 0.006, y + 0.006, 0.22, 0.28, "rust_metal", steel, skip="lr")
    p.soft.span(-0.75, 0.75, -0.27, 0.27, 0.28, 0.31, "planks", grey(0.8))
    planks = p.group(bevel=0.006)
    for index in range(3):
        y0 = -0.345 + index * 0.225
        planks.span(-0.825, 0.825, y0 + 0.002, y0 + 0.223, 0.86, 0.92, "planks", grey(0.92 + 0.08 * hsh(index, 4, 2)), div=0.5)
    # Vice at the front left.
    iron = (0.26, 0.34, 0.50)
    p.soft.span(-0.62, -0.42, -0.30, -0.10, 0.92, 0.955, PAINT, iron)
    p.soft.span(-0.58, -0.46, -0.31, -0.13, 0.955, 1.05, PAINT, iron)
    p.soft.span(-0.60, -0.44, -0.20, -0.165, 1.03, 1.104, PAINT, mul(iron, grey(1.1)))
    p.soft.span(-0.60, -0.44, -0.345, -0.31, 0.99, 1.104, PAINT, mul(iron, grey(1.1)))
    p.round.cyl((-0.52, -0.345, 1.01), (-0.52, -0.16, 1.01), 0.016, METAL, CHROME, sides=6)
    p.round.cyl((-0.60, -0.36, 1.01), (-0.44, -0.36, 1.01), 0.007, METAL, CHROME, sides=4)
    # Hammer, saw, jar, rag.
    start = (p.soft.mark(), p.round.mark())
    p.round.cyl((0.0, 0.0, 0.94), (0.30, 0.0, 0.94), 0.014, "wood_furniture", WOOD, sides=6)
    p.soft.span(0.28, 0.33, -0.05, 0.05, 0.921, 0.962, PAINT, (0.30, 0.30, 0.32))
    turn = shift(-0.05, -0.12, 0) @ rot("Z", 28)
    p.soft.move(start[0], turn)
    p.round.move(start[1], turn)
    start = p.hard.mark()
    p.hard.quad([(0.20, 0.06, 0.923), (0.66, 0.02, 0.923), (0.66, 0.11, 0.923), (0.20, 0.16, 0.923)], PAINT, (0.66, 0.68, 0.74), (0, 0, 1))
    p.fine.span(0.08, 0.21, 0.05, 0.17, 0.921, 0.946, "wood_furniture", WOOD_PALE)
    p.round.lathe((0.52, -0.20, 0.92), [(0.04, 0), (0.04, 0.09), (0.032, 0.10), (0.032, 0.115), (0.0, 0.115)], PAINT, (0.60, 0.66, 0.70), sides=8, caps="",
                  colors=[(0.50, 0.52, 0.50), (0.60, 0.66, 0.70), (0.3, 0.3, 0.32), (0.3, 0.3, 0.32)])
    p.round.pillow((-0.20, 0.18, 0.935), (0.22, 0.16, 0.035), "fabric", (0.62, 0.30, 0.24), r=0.014, seg=1, div=(1, 1, 0), skip="b",
                   fn=lambda n, q: (q.x, q.y, q.z + 0.012 * math.sin(n.x * 4.0 + n.y * 3.0)))
    # Lower board: tool box, oil can, a coil of cable.
    p.soft.span(-0.60, -0.16, -0.14, 0.10, 0.31, 0.47, PAINT, (0.74, 0.16, 0.12))
    p.soft.span(-0.61, -0.15, -0.15, 0.11, 0.47, 0.50, PAINT, (0.66, 0.14, 0.11))
    bar_handle(p.round, -0.38, -0.15, 0.40, 0.14, color=CHROME)
    p.round.lathe((0.20, 0.0, 0.31), [(0.07, 0), (0.07, 0.12), (0.02, 0.17), (0.012, 0.26)], PAINT, (0.30, 0.44, 0.30), sides=8, caps="t")
    p.round.lathe((0.52, 0.02, 0.31), [(0.14, 0.0), (0.16, 0.03), (0.14, 0.06), (0.08, 0.06), (0.08, 0.0)], "plastic", (0.9, 0.5, 0.1), sides=10, caps="")
    return p.build(asset, worn(0.25, 0.4, grain=0.08, edge=1.14, extra=rusty(4)), soft_age(0.0001, 0.0))


def tool_rack(asset):
    """Tool wall: steel uprights, a pegboard hung with a saw, hammers, spanners and a square,
    a top shelf with a carton and two lower boards with parts bins and paint tins."""
    p = Piece("tool_rack")
    steel = (0.36, 0.42, 0.46)
    for x in (-0.47, 0.47):
        p.soft.span(x - 0.04, x + 0.04, -0.10, 0.185, 0.0, 1.88, "rust_metal", steel, skip="b", div=0.6)
    p.hard.span(-0.47, 0.47, 0.11, 0.14, 0.52, 1.78, "wood_furniture", (0.90, 0.80, 0.62), skip="k", div=0.3)
    for i in range(9):
        for j in range(11):
            if (i + j) % 2:
                continue
            x, z = -0.40 + 0.10 * i, 0.60 + 0.11 * j
            p.hard.quad([(x - 0.007, 0.1095, z - 0.007), (x + 0.007, 0.1095, z - 0.007), (x + 0.007, 0.1095, z + 0.007), (x - 0.007, 0.1095, z + 0.007)],
                        "plastic", SHADOW, (0, -1, 0))
    for z in (0.30, 0.50, 1.80):
        p.soft.span(-0.51, 0.51, -0.222, 0.17, z, z + 0.03, "planks", grey(0.9), skip="")
    # Hanging tools, a few millimetres off the board.
    y = 0.09
    saw = [(-0.36, 1.50), (-0.30, 1.62), (0.10, 1.60), (0.10, 1.52)]
    p.hard.quad([(x, y, z) for x, z in saw], PAINT, (0.70, 0.72, 0.78), (0, -1, 0))
    p.fine.span(-0.42, -0.30, y - 0.012, y + 0.012, 1.48, 1.64, "wood_furniture", WOOD)
    for x, top, length in ((0.24, 1.66, 0.30), (0.36, 1.62, 0.24)):
        p.round.cyl((x, y, top - length), (x, y, top), 0.012, "wood_furniture", WOOD, sides=5)
        p.fine.span(x - 0.05, x + 0.04, y - 0.018, y + 0.018, top - 0.02, top + 0.03, PAINT, (0.28, 0.28, 0.30))
    for index, x in enumerate((-0.34, -0.25, -0.16, -0.07)):
        length = 0.26 - 0.03 * index
        p.fine.span(x - 0.012, x + 0.012, y - 0.004, y + 0.004, 1.30 - length, 1.30, METAL, CHROME)
        p.fine.span(x - 0.022, x + 0.022, y - 0.005, y + 0.005, 1.29, 1.33, METAL, CHROME)
    p.hard.quad([(0.10, y, 0.98), (0.40, y, 0.98), (0.40, y, 1.02), (0.14, y, 1.02), (0.14, y, 1.28), (0.10, y, 1.28)], PAINT, (0.74, 0.74, 0.70), (0, -1, 0))
    p.round.pipe([(-0.36, y, 0.92), (-0.30, y, 0.80), (-0.20, y, 0.76), (-0.10, y, 0.80), (-0.04, y, 0.92), (-0.10, y, 1.0), (-0.20, y, 1.03), (-0.30, y, 1.0)],
                 0.012, "plastic", (0.85, 0.45, 0.1), sides=4, closed=True)
    # Shelves.
    for index, x in enumerate((-0.36, -0.12, 0.12, 0.36)):
        tone = ((0.75, 0.2, 0.15), (0.2, 0.35, 0.6), (0.85, 0.7, 0.2), (0.2, 0.35, 0.6))[index]
        p.fine.span(x - 0.105, x + 0.105, -0.20, 0.08, 0.53, 0.63, PAINT, tone, skip="t")
        p.hard.span(x - 0.095, x + 0.095, -0.19, 0.07, 0.59, 0.60, "plastic", SHADOW, skip="b")
    goods(p.hard, p.round, -0.44, 0.44, -0.20, 0.33, 0.2, "tin", 9, fill=0.7, height=0.15)
    carton(p.soft, -0.10, -0.02, 1.83, (0.40, 0.30, 0.05), 5, 0.95, hard=p.hard)
    return p.build(asset, worn(0.25, 0.4, grain=0.06, edge=1.12, extra=rusty(8)), soft_age(0.0001, 0.0))


def machine(asset):
    """Factory machine: cast base, green cabinet with a door and a rating plate, a column head
    with a spindle guard, a motor with a belt cover, a hand wheel, a control box with buttons
    and a lamp, hazard stripes and oil stains."""
    p = Piece("machine")
    green = (0.34, 0.50, 0.42)
    big = p.group(bevel=0.02)
    big.span(-0.86, 0.86, -0.645, 0.645, 0.0, 0.16, AGED, mul(green, grey(0.6)), div=0.5)
    big.span(-0.78, 0.78, -0.55, 0.56, 0.16, 0.90, AGED, green, skip="b", div=0.45)
    big.span(-0.74, -0.14, -0.25, 0.54, 0.90, 1.555, AGED, mul(green, grey(1.08)), skip="b", div=0.4)
    big.span(0.12, 0.62, 0.12, 0.54, 0.90, 1.36, AGED, mul(green, grey(0.5)), skip="b")
    # Work table and spindle.
    p.soft.span(-0.10, 0.74, -0.52, 0.06, 0.90, 0.96, AGED, (0.50, 0.52, 0.56), skip="b", div=0.3)
    for y in (-0.38, -0.23, -0.08):
        p.hard.span(-0.08, 0.72, y - 0.012, y + 0.012, 0.9605, 0.961, "plastic", SHADOW, skip="b")
    p.round.lathe((-0.14, -0.20, 1.20), [(0.10, 0), (0.10, 0.30), (0.07, 0.34), (0.035, 0.36), (0.035, 0.50), (0.0, 0.52)], AGED, (0.56, 0.58, 0.62),
                  sides=10, axis=(1, 0, 0), caps="b")
    p.round.lathe((-0.50, -0.25, 1.22), [(0.02, 0), (0.02, 0.05), (0.14, 0.05), (0.14, 0.075), (0.0, 0.08)], AGED, (0.20, 0.20, 0.22), sides=10, axis=(0, -1, 0), caps="")
    p.round.cyl((-0.40, -0.345, 1.22), (-0.40, -0.39, 1.22), 0.012, METAL, CHROME, sides=5)
    # Motor and belt guard.
    p.round.lathe((0.37, 0.33, 1.36), [(0.0, 0), (0.15, 0.01), (0.17, 0.05), (0.17, 0.30), (0.12, 0.32), (0.0, 0.32)], AGED, (0.24, 0.30, 0.44), sides=10,
                  axis=(1, 0, 0), caps="")
    for k in range(6):
        p.hard.span(0.42 + 0.04 * k, 0.44 + 0.04 * k, 0.15, 0.51, 1.19, 1.535, AGED, (0.20, 0.26, 0.38), skip="b")
    p.soft.span(0.12, 0.22, -0.02, 0.50, 0.96, 1.555, AGED, SAFETY_YELLOW, skip="b")
    # Control box.
    p.soft.span(-0.68, -0.34, -0.31, -0.25, 0.98, 1.16, AGED, (0.70, 0.72, 0.78), skip="k")
    for index, tone in enumerate(((0.80, 0.12, 0.10), (0.16, 0.56, 0.24), (0.9, 0.9, 0.9))):
        p.round.lathe((-0.62 + 0.11 * index, -0.31, 1.10), [(0.028, 0), (0.028, 0.012), (0.02, 0.022), (0.0, 0.024)], AGED, tone, sides=7, axis=(0, -1, 0), caps="")
    p.hard.span(-0.64, -0.40, -0.3105, -0.31, 1.00, 1.04, "plastic", (0.08, 0.10, 0.08), skip="k")
    p.round.lathe((-0.44, 0.10, 1.555), [(0.03, 0), (0.03, 0.02), (0.045, 0.03), (0.045, 0.09), (0.0, 0.10)], AGED, (0.92, 0.50, 0.12), sides=8, caps="")
    # Door, plate, hazard stripes.
    fronts(p.fine, [(-0.70, 0.0, 0.22, 0.84), (0.0, 0.70, 0.22, 0.84)], -0.55, AGED, mul(green, grey(1.05)), thickness=0.012, gap=0.008)
    for x in (-0.06, 0.06):
        bar_handle(p.round, x, -0.562, 0.55, 0.14, True, color=(0.2, 0.2, 0.22))
    p.hard.span(0.30, 0.52, -0.5635, -0.562, 0.66, 0.76, AGED, (0.80, 0.80, 0.74), skip="k")
    for k in range(12):
        x0 = -0.84 + 0.14 * k
        p.hard.quad([(x0, -0.6465, 0.03), (x0 + 0.07, -0.6465, 0.03), (x0 + 0.13, -0.6465, 0.13), (x0 + 0.06, -0.6465, 0.13)], AGED,
                    SAFETY_YELLOW if k % 2 else (0.10, 0.10, 0.10), (0, -1, 0))
    p.round.pipe([(0.70, 0.40, 0.90), (0.84, 0.40, 0.90), (0.84, 0.40, 0.30), (0.78, 0.40, 0.24)], 0.02, AGED, (0.5, 0.5, 0.52), sides=6)

    def oil(point, normal, key, color):
        if key != AGED:
            return color
        run = vnoise(point.x * 6.0 + point.y * 6.0, 0.3, 14)
        drip = max(0.0, run - 0.5) * max(0.0, 1.0 - abs(point.z - 0.6) / 0.5) * (abs(normal.z) < 0.5)
        return mix(color, mul(color, (0.38, 0.34, 0.28)), drip * 2.2)
    return p.build(asset, worn(0.3, 0.45, grain=0.05, edge=1.16, extra=oil), soft_age(0.0001, 0.0))


def conveyor(asset):
    """Roller conveyor: yellow channel rails, steel rollers, braced legs on adjustable feet, a
    drive box with an emergency stop and a carton left on the rollers."""
    p = Piece("conveyor")
    frame = (0.40, 0.44, 0.50)
    for x in (-1.0, 0.0, 1.0):
        for y in (-0.37, 0.37):
            p.soft.span(x - 0.03, x + 0.03, y - 0.03, y + 0.03, 0.03, 0.62, PAINT, frame, skip="t")
            p.round.lathe((x, y, 0.0), [(0.045, 0), (0.045, 0.012), (0.012, 0.02), (0.012, 0.04)], "plastic", BLACK, sides=6, caps="")
        p.hard.span(x - 0.015, x + 0.015, -0.34, 0.34, 0.18, 0.23, PAINT, frame, skip="fk")
    for y in (-0.42, 0.42):
        p.soft.span(-1.22, 1.22, y - 0.034, y + 0.034, 0.62, 0.80, PAINT, SAFETY_YELLOW, div=0.6)
        p.hard.span(-1.0, 1.0, y - 0.012, y + 0.012, 0.26, 0.30, PAINT, frame, skip="lr")
    roller = (0.66, 0.68, 0.74)
    for i in range(16):
        x = (i - 7.5) * 0.15
        tone = mul(roller, grey(0.85 + 0.15 * hsh(i, 2, 3)))
        p.round.lathe((x, -0.386, 0.752), [(0.012, 0), (0.012, 0.01), (0.05, 0.01), (0.05, 0.762), (0.012, 0.762), (0.012, 0.772)], PAINT, tone, sides=8,
                      axis=(0, 1, 0), caps="")
    p.soft.span(0.55, 0.95, -0.30, 0.10, 0.34, 0.60, PAINT, (0.24, 0.30, 0.44))
    p.soft.span(0.30, 0.44, -0.47, -0.454, 0.52, 0.74, PAINT, SAFETY_YELLOW, skip="k")
    p.round.lathe((0.37, -0.47, 0.66), [(0.035, 0), (0.035, 0.015), (0.045, 0.02), (0.04, 0.045), (0.0, 0.05)], PAINT, (0.80, 0.10, 0.08), sides=8, axis=(0, -1, 0), caps="")
    carton(p.soft, -0.50, 0.02, 0.802, (0.44, 0.36, 0.06), 12, 0.95, hard=p.hard)
    return p.build(asset, worn(0.25, 0.4, grain=0.05, edge=1.16, extra=rusty(11, 0.2, 1.0)), soft_age(0.0001, 0.0), ao=0.6)


def drum(g, x, y, color, lean=0.0, seed=1, lid=True):
    start = g.mark()
    profile = [(0.238, 0.0), (0.252, 0.012), (0.246, 0.03)]
    for rib in (0.27, 0.53):
        profile += [(0.246, rib - 0.03), (0.258, rib - 0.012), (0.258, rib + 0.012), (0.246, rib + 0.03)]
    profile += [(0.246, 0.765), (0.254, 0.785), (0.246, 0.80), (0.236, 0.80), (0.236, 0.775), (0.0, 0.775) if lid else (0.228, 0.05)]
    top = mul(color, grey(0.8)) if lid else SHADOW
    tones = [color] * (len(profile) - 4) + [mul(color, grey(1.15)), mul(color, grey(0.7)), top]
    g.lathe((x, y, 0.0), profile, AGED, color, sides=14, caps="", colors=tones)
    if lid:
        g.lathe((x + 0.13, y + 0.02, 0.775), [(0.03, 0), (0.03, 0.014), (0.0, 0.016)], AGED, mul(color, grey(0.6)), sides=6, caps="")
        g.lathe((x - 0.12, y - 0.08, 0.775), [(0.014, 0), (0.014, 0.01), (0.0, 0.012)], AGED, mul(color, grey(0.6)), sides=5, caps="")
    else:
        g.lathe((x, y, 0.20), [(0.0, 0), (0.228, 0.0)], "plastic", (0.05, 0.045, 0.04), sides=14, caps="")
    if lean:
        g.move(start, rot("X", lean, (x, y + 0.25, 0)))


def drums(asset):
    """Three 200 litre oil drums: ribbed shells with rolled rims and bungs, faded paint, rust
    blooming from the bottom chimes, one standing open."""
    p = Piece("drums")
    drum(p.round, -0.31, -0.24, (0.20, 0.34, 0.60), seed=1)
    drum(p.round, 0.27, 0.22, (0.70, 0.16, 0.12), seed=2)
    drum(p.round, -0.31, 0.34, (0.24, 0.40, 0.30), seed=3, lid=False)
    p.hard.quad([(-0.42, -0.494, 0.36), (-0.20, -0.494, 0.36), (-0.20, -0.494, 0.50), (-0.42, -0.494, 0.50)], AGED, (0.92, 0.84, 0.30), (0, -1, 0))

    def rust(point, normal, key, color):
        if key != AGED:
            return color
        patch = vnoise(point.x * 6.0 + point.y * 9.0, point.z * 6.0, 6)
        low = max(0.0, 1.0 - point.z / 0.22) * 0.7
        streak = max(0.0, vnoise(point.x * 14.0 + point.y * 14.0, 0.2, 9) - 0.6) * 1.5
        return mix(color, (0.36, 0.20, 0.12), min(0.85, max(0.0, patch - 0.60) * 2.0 + low + streak * (point.z < 0.75)))
    return p.build(asset, soft_age(0.2, 0.3, rust), soft_age(0.2, 0.3, rust), ao=0.7)


def lumber(asset):
    """Sawn timber stacked on bearers: four layers of boards of uneven length with stickers
    between them, pale end grain, one board left askew on top."""
    p = Piece("lumber")
    for x in (-0.80, 0.80):
        p.soft.span(x - 0.07, x + 0.07, -0.395, 0.395, 0.0, 0.09, "planks_v", grey(0.62))
    boards = p.group(bevel=0.005)
    z = 0.09
    for row in range(4):
        count = 5 if row < 3 else 3
        width = 0.155
        for i in range(count):
            length = 2.30 + 0.30 * hsh(row, i, 4)
            offset = 0.10 * (hsh(row, i, 5) - 0.5)
            y = -0.39 + (i + 0.5) * width + (0.08 if row == 3 else 0.0)
            tone = 0.86 + 0.14 * hsh(row, i, 6)
            boards.span(offset - length / 2, offset + length / 2, y - width / 2 + 0.004, y + width / 2 - 0.004, z, z + 0.105, "planks", grey(tone),
                        tones={"l": 1.25, "r": 1.25})
        z += 0.105
        if row < 3:
            for x in (-0.75, 0.0, 0.75):
                p.hard.span(x - 0.02, x + 0.02, -0.39, 0.39, z, z + 0.022, "planks_v", grey(0.7), skip="tb")
            z += 0.022
    start = boards.mark()
    boards.span(-1.0, 1.0, -0.07, 0.07, z, z + 0.045, "planks", grey(1.0), tones={"l": 1.25, "r": 1.25})
    boards.move(start, rot("Z", 9, (0, 0.1, 0)) @ shift(0.05, 0.12, 0))
    return p.build(asset, worn(0.12, 0.4, grain=0.10, edge=1.1), soft_age(0.0001, 0.0), ao=0.8)


def hay_bales(asset):
    """Three small square bales: two on the floor and one across the top, bulging between two
    strings of orange twine, loose straw underneath."""
    p = Piece("hay_bales")
    straw = (1.0, 0.96, 0.84)

    def bale(x, z, turn, seed):
        def bulge(n, q):
            ripple = 0.012 * math.sin(q.x * 31.0 + seed) * math.sin(q.z * 23.0 + q.y * 17.0)
            pinch = 0.03 * (math.exp(-((n.x - 0.5) / 0.09) ** 2) + math.exp(-((n.x + 0.5) / 0.09) ** 2))
            scale = 1.0 - pinch
            return (q.x, q.y * scale + ripple * n.y, q.z * scale + ripple * n.z)
        start = p.round.mark()
        p.round.pillow((x, 0.0, z), (0.90, 0.70, 0.47), "straw", mul(straw, grey(0.9 + 0.1 * hsh(seed, 2, 3))), r=0.05, seg=1, div=(7, 2, 1), fn=bulge)
        for tx in (-0.225, 0.225):
            ring = [(x + tx, sy * 0.336, z + sz * 0.222) for sy, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            p.round.pipe(ring, 0.006, "plastic", (0.92, 0.46, 0.10), sides=4, closed=True)
        p.round.move(start, rot("Z", turn, (x, 0, 0)))
    bale(-0.475, 0.238, 1.5, 1)
    bale(0.475, 0.238, -2.0, 2)
    bale(0.02, 0.715, 3.0, 3)
    for index in range(7):
        x = -0.85 + 0.27 * index + 0.05 * hsh(index, 1, 8)
        y = -0.33 + 0.02 * hsh(index, 2, 8)
        p.hard.quad([(x, y, 0.0), (x + 0.16, y - 0.03, 0.0), (x + 0.12, y + 0.07, 0.012), (x - 0.03, y + 0.06, 0.008)], "straw", mul(straw, grey(0.85)), (0, 0, 1))

    def dry(point, normal, key, color):
        if key != "straw":
            return color
        return mul(color, grey(0.82 + 0.18 * vnoise(point.x * 9.0 + point.y * 5.0, point.z * 9.0, 5)))
    return p.build(asset, soft_age(0.1, 0.25, dry), soft_age(0.1, 0.25, dry), ao=0.8)


def pen(asset):
    """Stock pen panel: two round posts on sleepers, three weathered rails, a diagonal brace and
    a galvanised feed trough with hay behind it."""
    p = Piece("pen")
    for x in (-0.77, 0.77):
        p.round.lathe((x, 0.0, 0.0), [(0.062, 0), (0.058, 0.90), (0.03, 0.94)], "logs", (0.92, 0.88, 0.82), sides=8, caps="t")
        p.soft.span(x - 0.06, x + 0.06, -0.08, 0.58, 0.0, 0.11, "planks_v", grey(0.7))
        start = p.soft.mark()
        p.soft.span(x - 0.025, x + 0.025, 0.04, 0.09, 0.08, 0.62, "planks_v", grey(0.8))
        p.soft.move(start, rot("X", 38, (x, 0.07, 0.62)))
    rails = p.group(bevel=0.006)
    for index, z in enumerate((0.26, 0.52, 0.78)):
        start = rails.mark()
        rails.span(-0.835, 0.835, -0.08, -0.05, z - 0.055, z + 0.055, "planks", grey(0.84 + 0.16 * hsh(index, 3, 1)), div=0.6)
        rails.move(start, rot("Y", (0.6, -0.8, 0.4)[index], (0, 0, z)))
    steel = (0.66, 0.70, 0.78)
    trough = [(-0.55, 0.16), (0.55, 0.16), (0.55, 0.50), (-0.55, 0.50)]
    low = [(-0.50, 0.21), (0.50, 0.21), (0.50, 0.45), (-0.50, 0.45)]
    p.hard.loft([[(x, y, 0.12) for x, y in low], [(x, y, 0.36) for x, y in trough]], METAL, steel, caps="s", flip=True)
    p.hard.loft([[(x * 0.97, 0.33 + (y - 0.33) * 0.9, 0.36) for x, y in trough], [(x * 0.98, 0.33 + (y - 0.33) * 0.9, 0.15) for x, y in low]], PAINT,
                mul(steel, grey(0.7)), caps="", flip=True)
    for x in (-0.45, 0.45):
        p.hard.span(x - 0.02, x + 0.02, 0.20, 0.46, 0.0, 0.12, METAL, steel, skip="tb")

    def heap(n, q):
        return (q.x, q.y, q.z + 0.03 * math.sin(q.x * 9.0) * (n.z > 0))
    p.round.pillow((0.0, 0.33, 0.33), (0.92, 0.24, 0.12), "straw", (0.95, 0.90, 0.78), r=0.04, seg=1, div=(4, 1, 0), skip="b", fn=heap)
    return p.build(asset, worn(0.15, 0.4, grain=0.10, edge=1.08, extra=rusty(3, 0.2, 0.8, keys=(PAINT,))), soft_age(0.12, 0.3), ao=0.7)


def pump(asset):
    """Forecourt fuel pump: concrete island, white cabinet with red side panels, a head with
    two display windows, a keypad, a nozzle in its holster and a looping rubber hose."""
    p = Piece("pump")
    white = (0.94, 0.94, 0.96)
    red = (0.78, 0.14, 0.11)
    slab = p.group(bevel=0.02)
    slab.span(-0.33, 0.33, -0.251, 0.235, 0.0, 0.11, "concrete", (0.84, 0.82, 0.78))
    big = p.group(bevel=0.015)
    big.span(-0.27, 0.27, -0.17, 0.17, 0.11, 1.02, PAINT, white, skip="b", div=0.35)
    big.span(-0.30, 0.30, -0.20, 0.20, 1.02, 1.39, PAINT, white, div=0.3)
    p.hard.span(-0.271, 0.271, -0.171, 0.171, 0.20, 0.78, PAINT, red, skip="tbfk")
    p.hard.span(-0.24, 0.24, -0.1715, -0.17, 0.30, 0.92, PAINT, mul(white, grey(0.86)), skip="k")
    p.hard.span(-0.24, 0.24, -0.1725, -0.1715, 0.80, 0.90, PAINT, red, skip="k")
    for index, z in enumerate((1.25, 1.12)):
        p.fine.span(-0.22, 0.10, -0.208, -0.20, z - 0.045, z + 0.045, "plastic", (0.10, 0.13, 0.11), skip="k")
        for k in range(5):
            p.hard.span(-0.19 + 0.055 * k, -0.155 + 0.055 * k, -0.2085, -0.208, z - 0.028, z + 0.028, "plastic", (0.40, 0.50, 0.34), skip="k")
    for i in range(3):
        for j in range(4):
            p.hard.span(0.14 + 0.045 * i, 0.175 + 0.045 * i, -0.204, -0.20, 1.10 + 0.045 * j, 1.135 + 0.045 * j, PAINT, (0.30, 0.30, 0.32), skip="k")
    # Holster, nozzle and hose on the right side.
    p.soft.span(0.27, 0.34, -0.09, 0.05, 0.62, 0.92, PAINT, (0.20, 0.20, 0.22))
    p.round.pipe([(0.33, -0.02, 0.86), (0.40, -0.03, 0.80), (0.44, -0.04, 0.70)], 0.022, PAINT, (0.20, 0.20, 0.22), sides=6)
    p.round.pipe([(0.38, -0.02, 0.82), (0.36, -0.02, 0.62)], 0.012, METAL, CHROME, sides=5)
    p.round.pipe([(0.44, -0.04, 0.70), (0.455, -0.05, 0.45), (0.44, -0.04, 0.24), (0.38, 0.0, 0.17), (0.31, 0.06, 0.24), (0.29, 0.10, 0.60), (0.29, 0.12, 1.05)], 0.016,
                 "plastic", (0.07, 0.07, 0.07), sides=6)
    p.round.lathe((0.29, 0.12, 1.02), [(0.03, 0), (0.03, 0.05), (0.0, 0.05)], METAL, CHROME, sides=6, caps="")

    def grime(point, normal, key, color):
        if key != PAINT:
            return color
        streak = vnoise(point.x * 12.0 + point.y * 12.0, 0.7, 5)
        drip = max(0.0, streak - 0.5) * (abs(normal.z) < 0.5) * max(0.0, 1.0 - abs(point.z - 0.75) / 0.6)
        return mix(color, mul(color, (0.62, 0.56, 0.46)), drip * 1.6)
    return p.build(asset, worn(0.3, 0.45, grain=0.05, edge=1.1, extra=grime), soft_age(0.25, 0.3), ao=0.7)


def canopy(asset):
    """Forecourt canopy: two steel columns on concrete bases with striped crash guards, a deck
    with a red and white fascia, a panelled soffit with light fittings and a gutter."""
    p = Piece("canopy")
    white = (0.94, 0.94, 0.96)
    for x in (-1.62, 1.62):
        base = p.group(bevel=0.02)
        base.span(x - 0.16, x + 0.16, -0.72, -0.40, 0.0, 0.30, "concrete", (0.84, 0.82, 0.78))
        p.soft.span(x - 0.07, x + 0.07, -0.63, -0.49, 0.30, 2.36, AGED, white, skip="bt", div=0.7)
        for k in range(4):
            p.hard.span(x - 0.162, x + 0.162, -0.722, -0.398, 0.02 + 0.07 * k, 0.055 + 0.07 * k, AGED, SAFETY_YELLOW if k % 2 == 0 else (0.1, 0.1, 0.1), skip="tb")
        p.soft.span(x - 0.11, x + 0.11, -0.67, -0.45, 2.30, 2.36, AGED, white)
    deck = p.group(bevel=0.012)
    deck.span(-1.81, 1.81, -0.885, 0.885, 2.36, 2.605, AGED, white, div=0.9)
    p.hard.span(-1.812, 1.812, -0.887, 0.887, 2.42, 2.53, AGED, (0.78, 0.14, 0.11), skip="tb")
    p.hard.span(-1.74, 1.74, -0.82, 0.82, 2.358, 2.36, AGED, mul(white, grey(0.86)), skip="t", div=0.6)
    for x in (-0.87, 0.0, 0.87):
        p.hard.span(x - 0.006, x + 0.006, -0.82, 0.82, 2.356, 2.358, "plastic", (0.3, 0.3, 0.3), skip="t")
    for x in (-1.2, -0.4, 0.4, 1.2):
        p.soft.span(x - 0.26, x + 0.26, -0.07, 0.07, 2.33, 2.36, AGED, (0.70, 0.72, 0.76), skip="t")
        p.hard.span(x - 0.24, x + 0.24, -0.05, 0.05, 2.328, 2.33, AGED, (1.0, 1.0, 0.96), skip="t")
    p.round.pipe([(1.70, 0.80, 2.36), (1.70, 0.80, 2.20), (1.66, 0.70, 2.10)], 0.03, AGED, (0.6, 0.6, 0.62), sides=6)

    def streaks(point, normal, key, color):
        if key != AGED or abs(normal.z) > 0.5:
            return color
        run = vnoise(point.x * 5.0 + point.y * 5.0, 0.9, 7)
        return mix(color, mul(color, (0.66, 0.62, 0.52)), max(0.0, run - 0.45) * 1.2 * (point.z > 2.3))
    return p.build(asset, worn(0.4, 0.4, grain=0.05, edge=1.08, extra=streaks), soft_age(0.0001, 0.0), ao=0.6)


def repair_car(asset):
    """Compact five-door hatchback in for repairs (nose towards +X): lofted body and cabin,
    dark glass, bumpers, lamps, mirrors, door shut lines and handles, dished wheels, one tyre
    flat, road dirt along the sills."""
    p = Piece("repair_car")
    paint = (0.74, 0.74, 0.71)
    trim = (0.13, 0.13, 0.14)

    def body(x, w, zb, belt):
        mid = zb + (belt - zb) * 0.55
        return [(x, -w * 0.88, zb), (x, -w, zb + 0.07), (x, -w, mid), (x, -w * 0.955, belt), (x, w * 0.955, belt), (x, w, mid), (x, w, zb + 0.07), (x, w * 0.88, zb)]
    stations = [(-1.80, 0.58, 0.42, 0.74), (-1.72, 0.79, 0.30, 0.83), (-1.20, 0.848, 0.21, 0.87), (0.30, 0.855, 0.21, 0.87), (0.95, 0.85, 0.21, 0.85),
                (1.50, 0.81, 0.24, 0.76), (1.74, 0.74, 0.30, 0.68), (1.812, 0.60, 0.38, 0.60)]
    sill = mul(paint, grey(0.8))
    p.round.loft([body(*s) for s in stations], PAINT, paint, flip=True, colors=[sill, paint, paint, paint, paint, paint, sill, mul(paint, grey(0.4))])

    def cabin(x, wb, zb, wr, zt):
        return [(x, -wb, zb), (x, wb, zb), (x, wr, zt), (x, -wr, zt)]
    sections = [cabin(-1.70, 0.74, 0.82, 0.70, 0.86), cabin(-1.34, 0.80, 0.86, 0.60, 1.27), cabin(-0.25, 0.815, 0.865, 0.63, 1.313),
                cabin(0.38, 0.815, 0.86, 0.62, 1.285), cabin(1.02, 0.80, 0.84, 0.74, 0.86)]

    def cabin_color(s, i):
        if i in (1, 3):
            return GLASS
        return GLASS if s in (0, 3) else paint
    p.round.loft(sections, PAINT, paint, caps="", colors=cabin_color)
    # Pillars and window frames over the glass band.
    for side in (-1, 1):
        for x0, x1 in ((-1.38, -1.28), (-0.30, -0.22), (0.34, 0.42)):
            lower = 0.81 if x0 > -1.3 else 0.795
            upper = 0.625 if x0 > -1.3 else 0.60
            p.hard.quad([(x0, side * (lower + 0.004), 0.865), (x1, side * (lower + 0.004), 0.865), (x1, side * (upper + 0.006), 1.29), (x0, side * (upper + 0.006), 1.275)],
                        PAINT, paint, (0, side, 0.4))
        # Door shut lines, handles, mirror, side moulding.
        for x in (-0.95, -0.26, 0.86):
            p.hard.span(x - 0.004, x + 0.004, side * 0.853, side * 0.859, 0.30, 0.86, "plastic", trim, skip="tb")
        for x in (-0.42, 0.26):
            p.fine.span(x - 0.06, x + 0.06, side * 0.852, side * 0.868, 0.74, 0.775, "plastic", trim)
        p.hard.span(-1.15, 0.92, side * 0.853, side * 0.862, 0.47, 0.50, "plastic", trim, skip="lr")
        p.round.pillow((0.86, side * 0.875, 0.93), (0.07, 0.07, 0.10), "plastic", trim, r=0.03, seg=1)
        for x in (-1.08, 1.08):
            arch = [(x + 0.36 * math.cos(math.pi * k / 8), side * 0.861, 0.29 + 0.36 * math.sin(math.pi * k / 8)) for k in range(9)]
            p.hard.quad(arch, "plastic", (0.05, 0.05, 0.05), (0, side, 0))
            wheel(p.round, (x, side * 0.775, 0.29), 0.29, 0.19, (0, side, 0), flat=0.06 if (x > 0 and side < 0) else 0.0)
    # Bumpers, lamps, grille, plates, wipers.
    p.round.pillow((1.74, 0, 0.40), (0.17, 1.52, 0.20), "plastic", trim, r=0.06, seg=1, div=(0, 2, 0))
    p.round.pillow((-1.735, 0, 0.42), (0.16, 1.56, 0.20), "plastic", trim, r=0.06, seg=1, div=(0, 2, 0))
    for side in (-1, 1):
        p.round.pillow((1.72, side * 0.56, 0.60), (0.14, 0.30, 0.13), PAINT, (1.0, 1.0, 0.94), r=0.04, seg=1)
        p.round.pillow((-1.745, side * 0.60, 0.70), (0.10, 0.20, 0.24), PAINT, (0.72, 0.10, 0.08), r=0.03, seg=1)
    p.hard.span(1.80, 1.818, -0.34, 0.34, 0.50, 0.60, "plastic", (0.05, 0.05, 0.05), skip="l")
    p.hard.span(1.825, 1.83, -0.26, 0.26, 0.345, 0.455, PAINT, (0.95, 0.95, 0.92), skip="l")
    p.hard.span(-1.825, -1.818, -0.26, 0.26, 0.50, 0.61, PAINT, (0.95, 0.95, 0.92), skip="r")
    for y in (-0.30, 0.25):
        p.round.pipe([(1.0, y, 0.862), (0.80, y + 0.42, 0.93)], 0.008, "plastic", BLACK, sides=4)
    p.hard.span(1.05, 1.06, -0.74, 0.74, 0.845, 0.85, "plastic", trim, skip="b")

    def road(point, normal, key, color):
        if key == "plastic" and abs(point.x) < 1.6 and point.z > 0.8 and abs(normal.z) < 0.95:
            return mix(color, (0.36, 0.42, 0.46), max(0.0, (point.z - 0.86) / 0.45) * 0.5)
        if key != PAINT:
            return color
        if color[0] < 0.3 and point.z > 0.82:
            return mix(color, (0.26, 0.33, 0.39), max(0.0, (point.z - 0.86) / 0.45) * 0.32 + 0.10 * max(0.0, normal.z))
        dirt = max(0.0, 1.0 - (point.z - 0.2) / 0.5) * 0.7 + 0.3 * vnoise(point.x * 2.5, point.y * 2.5 + point.z * 3.0, 3) + 0.3 * max(0.0, normal.z) * vnoise(point.x * 3.0, point.y * 3.0, 5)
        rust = max(0.0, vnoise(point.x * 5.0, point.z * 7.0 + point.y, 12) - 0.68) * 3.0 * (point.z < 0.6)
        color = mix(color, mix(mul(color, (0.62, 0.56, 0.46)), (0.27, 0.24, 0.20), 0.45), min(0.8, dirt))
        return mix(color, (0.40, 0.22, 0.12), min(0.8, rust))
    age = soft_age(0.0001, 0.0, road)
    return p.build(asset, age, age, ao=0.7)


def fire_engine(asset):
    """Compact city pumper (nose towards -Y): cab-over cab with a light bar, a red body with
    ribbed roller shutters, a pump panel, a roof ladder and hose reel, chequer rear step,
    reflective side stripe."""
    p = Piece("fire_engine")
    red = (0.60, 0.07, 0.06)
    white = (0.94, 0.94, 0.96)
    trim = (0.13, 0.13, 0.14)
    silver = (0.80, 0.82, 0.88)
    # Chassis.
    p.hard.span(-0.80, 0.80, -1.60, 1.70, 0.42, 0.66, "plastic", (0.07, 0.07, 0.075), skip="t")
    for y in (-1.15, 1.08):
        for side in (-1, 1):
            wheel(p.round, (side * 0.80, y, 0.40), 0.42, 0.25, (side, 0, 0), hub=(0.74, 0.14, 0.12), sides=12)
            arch = [(side * 0.928, y + 0.50 * math.cos(math.pi * k / 8), 0.42 + 0.50 * math.sin(math.pi * k / 8)) for k in range(9)]
            p.hard.quad(arch, "plastic", (0.05, 0.05, 0.05), (side, 0, 0))
    # Cab.
    def cab(n, q):
        if n.y < -0.5 and n.z > 0.0:
            q.y += 0.10 * n.z
        return q
    p.round.pillow((0, -1.28, 1.21), (1.84, 1.09, 1.33), PAINT, red, r=0.09, seg=(2, 2, 2), div=(1, 1, 2), skip="b", fn=cab)
    glass_y = -1.835
    kit.glass_pane(p.hard, [(-0.78, -1.836, 1.24), (0.78, -1.836, 1.24), (0.74, -1.766, 1.74), (-0.74, -1.766, 1.74)], (0, -1, 0.1), seed=1)
    p.hard.quad([(-0.80, -1.838, 1.20), (0.80, -1.838, 1.20), (0.78, -1.838, 1.24), (-0.78, -1.838, 1.24)], "plastic", trim, (0, -1, 0))
    for side in (-1, 1):
        x = side * 0.9225
        kit.glass_pane(p.hard, [(x, -1.70, 1.26), (x, -1.20, 1.26), (x, -1.20, 1.72), (x, -1.62, 1.72)], (side, 0, 0), seed=2)
        kit.glass_pane(p.hard, [(x, -1.14, 1.26), (x, -0.84, 1.26), (x, -0.84, 1.72), (x, -1.14, 1.72)], (side, 0, 0), seed=3)
        p.hard.span(x - 0.002, x + 0.002, -1.175, -1.165, 0.72, 1.74, "plastic", trim, skip="tb")
        p.fine.span(x - 0.004, x + 0.012, -1.30, -1.20, 1.12, 1.15, "plastic", trim)
        p.hard.span(x - 0.004, x + 0.004, -1.74, -0.80, 0.86, 0.96, PAINT, (0.95, 0.85, 0.25), skip="tb")
        p.round.pipe([(side * 0.90, -1.74, 1.50), (side * 1.0, -1.80, 1.50), (side * 1.0, -1.80, 1.30)], 0.012, "plastic", trim, sides=4)
        p.round.pillow((side * 1.0, -1.80, 1.44), (0.03, 0.12, 0.26), "plastic", trim, r=0.012, seg=1)
        p.round.pillow((side * 0.66, -1.825, 0.86), (0.30, 0.06, 0.16), PAINT, (1.0, 1.0, 0.94), r=0.025, seg=1)
        p.round.pipe([(side * 0.70, -1.25, 0.66), (side * 0.70, -1.25, 0.50), (side * 0.935, -1.25, 0.50)], 0.014, METAL, CHROME, sides=4)
    p.hard.span(-0.50, 0.50, -1.836, -1.83, 0.78, 0.98, "plastic", (0.05, 0.05, 0.05), skip="k")
    for k in range(4):
        p.hard.span(-0.48, 0.48, -1.840, -1.836, 0.80 + 0.045 * k, 0.82 + 0.045 * k, METAL, CHROME, skip="k")
    p.round.pillow((0, -1.80, 0.62), (1.86, 0.20, 0.20), PAINT, white, r=0.05, seg=1, div=(2, 0, 0))
    p.hard.span(-0.24, 0.24, -1.905, -1.90, 0.57, 0.67, PAINT, (0.95, 0.95, 0.92), skip="k")
    # Light bar.
    p.soft.span(-0.62, 0.62, -1.40, -1.22, 1.875, 1.90, "plastic", trim)
    for x0, x1, tone in ((-0.60, -0.22, (0.80, 0.10, 0.08)), (-0.22, 0.22, (0.90, 0.90, 0.92)), (0.22, 0.60, (0.14, 0.22, 0.70))):
        p.round.pillow(((x0 + x1) / 2, -1.31, 1.945), (x1 - x0 - 0.01, 0.16, 0.09), PAINT, tone, r=0.03, seg=1, skip="b")
    # Body.
    big = p.group(bevel=0.02)
    big.span(-0.92, 0.92, -0.70, 1.72, 0.66, 1.72, PAINT, red, div=0.6)
    big.span(-0.92, 0.92, -0.74, -0.70, 0.66, 1.80, PAINT, mul(red, grey(0.8)))
    for side in (-1, 1):
        x = side * 0.922
        for index, (y0, y1) in enumerate(((-0.62, 0.02), (0.08, 0.72), (0.78, 1.42))):
            if index == 1:
                # Pump panel: gauges and outlets.
                p.hard.span(x - 0.003, x + 0.003, y0, y1, 0.80, 1.60, METAL, silver, skip="tb")
                for k in range(3):
                    p.round.lathe((x + side * 0.003, y0 + 0.14 + 0.19 * k, 1.42), [(0.06, 0), (0.06, 0.012), (0.05, 0.016), (0.0, 0.016)], PAINT, (0.95, 0.95, 0.92),
                                  sides=8, axis=(side, 0, 0), caps="", colors=[trim, trim, (0.95, 0.95, 0.92)])
                for k in range(2):
                    p.round.lathe((x, y0 + 0.20 + 0.26 * k, 1.02), [(0.065, 0), (0.065, 0.05), (0.05, 0.07), (0.0, 0.07)], PAINT, (0.76, 0.62, 0.28), sides=8,
                                  axis=(side, 0, 0), caps="")
            else:
                p.hard.span(x - 0.003, x + 0.003, y0, y1, 0.76, 1.62, "shutter", (0.80, 0.82, 0.86), skip="tb")
                p.hard.span(x - 0.008, x + 0.008, y0 + 0.2, y1 - 0.2, 0.80, 0.83, "plastic", trim, skip="")
            p.hard.span(x - 0.005, x + 0.005, y0 - 0.02, y1 + 0.02, 1.62, 1.65, PAINT, mul(red, grey(0.7)), skip="tb")
        p.hard.span(x - 0.004, x + 0.004, -0.70, 1.72, 0.68, 0.75, PAINT, (0.95, 0.85, 0.25), skip="tb")
        p.round.pipe([(side * 0.86, -0.60, 1.74), (side * 0.86, -0.60, 1.84), (side * 0.86, 1.60, 1.84), (side * 0.86, 1.60, 1.74)], 0.014, METAL, CHROME, sides=4)
    # Roof: ladder and hose reel.
    for x in (-0.36, -0.02):
        p.round.pipe([(x, -0.50, 1.80), (x, 1.66, 1.80)], 0.016, METAL, silver, sides=5)
    for k in range(9):
        p.round.cyl((-0.36, -0.40 + 0.24 * k, 1.80), (-0.02, -0.40 + 0.24 * k, 1.80), 0.011, METAL, silver, sides=4, caps="")
    canvas = (0.82, 0.76, 0.60)
    p.round.lathe((0.22, 0.60, 1.74), [(0.05, 0), (0.25, 0.0), (0.25, 0.02), (0.20, 0.03), (0.20, 0.33), (0.25, 0.34), (0.25, 0.36), (0.05, 0.36)], "fabric", canvas, sides=12,
                  axis=(1, 0, 0), caps="", colors=[red, red, red, canvas, red, red, red])
    p.soft.span(0.20, 0.60, -0.50, 0.10, 1.72, 1.86, METAL, silver)
    # Rear: step, lamps, shutter.
    p.soft.span(-0.90, 0.90, 1.72, 1.90, 0.50, 0.56, METAL, silver)
    p.hard.span(-0.70, 0.70, 1.72, 1.724, 0.78, 1.60, "shutter", (0.80, 0.82, 0.86), skip="f")
    for side in (-1, 1):
        p.round.pillow((side * 0.80, 1.73, 0.95), (0.14, 0.05, 0.30), PAINT, (0.72, 0.10, 0.08), r=0.02, seg=1)
        p.hard.span(side * 0.86 - 0.05, side * 0.86 + 0.05, 1.70, 1.705, 0.28, 0.66, "plastic", (0.05, 0.05, 0.05), skip="tb")

    def road(point, normal, key, color):
        if key not in (PAINT, METAL, "shutter") or (color[2] > color[0] * 1.15 and color[0] < 0.5):
            return color  # glass keeps its own bands
        # Road film low down, rain streaks from the roof edge, dust on top faces.
        dirt = max(0.0, 1.0 - (point.z - 0.45) / 0.6) * 0.6 + 0.25 * vnoise(point.x * 2.5 + point.y * 2.0, point.z * 3.0, 3)
        streak = max(0.0, vnoise(point.x * 9.0 + point.y * 9.0, point.z * 0.7, 8) - 0.55) * 1.2 * max(0.0, min(1.0, (point.z - 0.9) / 0.6))
        dust = 0.35 * max(0.0, normal.z)
        color = mix(color, mix(mul(color, (0.55, 0.50, 0.44)), (0.27, 0.24, 0.20), 0.5), min(0.85, dirt + streak))
        return mix(color, (0.42, 0.40, 0.36), min(0.5, dust * (0.6 + 0.4 * vnoise(point.x * 3.0, point.y * 3.0, 5))))
    return p.build(asset, worn(0.0001, 0.0, grain=0.04, dust=0.03, edge=1.1, extra=road), soft_age(0.0001, 0.0, road), ao=0.7)


MODELS = {
    "workbench": (("buildings/workbench",), workbench, 1800),
    "tool_rack": (("buildings/tool_rack",), tool_rack, 1800),
    "machine": (("buildings/machine",), machine, 2200),
    "conveyor": (("buildings/conveyor",), conveyor, 2200),
    "drums": (("buildings/drums",), drums, 1800),
    "lumber": (("buildings/lumber",), lumber, 1800),
    "hay_bales": (("buildings/hay_bales",), hay_bales, 1800),
    "pen": (("buildings/pen",), pen, 1500),
    "pump": (("buildings/pump",), pump, 1500),
    "canopy": (("buildings/canopy",), canopy, 1500),
    "repair_car": (("buildings/repair_car",), repair_car, 4000),  # round 3: realpilot_env_furniture_fab.py replaces it
    "fire_engine": (("buildings/fire_engine",), fire_engine, 4000),
}


if __name__ == "__main__":
    kit.run(MODELS, "furniture4")
