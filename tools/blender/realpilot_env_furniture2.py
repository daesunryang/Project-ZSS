"""Step 2 furniture pass, part 1: the home (branch art-real-furniture).

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture2.py
  (optional: -- --only bed,sofa   builds just those pieces)

Rebuilds the eleven pieces of realpilot_env_furniture.py at a higher quality (real bevels,
cushions with sag, a quilted duvet, handles, panel gaps, baked contact shadows) and adds the
trailer and cabin pieces. See realpilot_env_furniture_kit.py for the method and
realpilot_env_common.py for the rules of a pilot piece. Budget: one opaque draw call a piece,
about 1,500 triangles on average (PROVISIONAL, notes/art-real-furniture.md).
"""

import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_furniture_kit as kit  # noqa: E402
from realpilot_env_furniture_kit import (BLACK, SHADOW, Piece, bar_handle, carton, fronts, goods, grey, hsh, knob, mix, mul,  # noqa: E402
                                         rot, shift, vnoise, worn)

WOOD = (0.80, 0.72, 0.62)
WOOD_DARK = (0.56, 0.48, 0.42)
WOOD_PALE = (0.98, 0.92, 0.80)
STEEL = (0.86, 0.87, 0.89)
IVORY = (0.88, 0.87, 0.83)
CHROME = (0.80, 0.81, 0.83)
PAINT = "enamel"  # painted metal, appliances, laminate (round 2: was plaster)
METAL = "steel"  # bare stainless and chrome
AGED = "plaster"  # old brushed-on paint that should keep its blotches (lockers, machines, drums)
CHIPPED = "enamel_aged"  # round 3: old paint, cracked and chipped (photo layer from a CC BY 4.0 model, see LICENSES.md)
UPRIGHT = "wood_furniture_r"  # the same veneer with the grain running up (legs, doors, posts)


def fabric_fade(seed=13, amount=1.5):
    def fn(point, normal, key, color):
        if key not in ("fabric", "leather"):
            return color
        blot = vnoise(point.x * 3.0 + 1, point.y * 5.0 + point.z * 4.0, seed)
        return mix(color, mul(color, (0.74, 0.68, 0.58)), max(0.0, blot - 0.52) * amount)
    return fn


def soft_age(floor=0.2, strength=0.4, extra=None, seed=3):
    return worn(floor, strength, grain=0.08, dust=0.04, edge=1.0, extra=extra, seed=seed)


# ------------------------------------------------------------ rebuilt pieces

def sofa(asset):
    """Three-seat fabric sofa: rolled arms, three sat-in seat cushions, three slumped back
    cushions, a plaid throw over one arm and a loose cushion in the corner."""
    p = Piece("sofa")
    body = (0.36, 0.25, 0.18)
    seat = (0.42, 0.30, 0.21)
    for x in (-0.80, 0.80):
        for y in (-0.31, 0.33):
            p.round.lathe((x, y, 0), [(0.02, 0), (0.03, 0.08)], "wood_furniture", WOOD_DARK, sides=6, caps="")
    p.soft.span(-0.73, 0.73, -0.375, 0.30, 0.075, 0.31, "leather", mul(body, grey(0.88)), skip="bk")
    for side in (-1, 1):
        def arm(n, q, side=side):
            # The arm rolls outwards a little at the top.
            q.x += side * 0.012 * max(0.0, n.z) ** 2
            return q
        p.round.pillow((side * 0.82, -0.005, 0.345), (0.20, 0.80, 0.54), "leather", body, r=0.085, seg=(2, 1, 2), skip="b", fn=arm)
    p.round.pillow((0, 0.31, 0.47), (1.84, 0.20, 0.78), "leather", body, r=0.08, seg=(1, 2, 2), skip="b")
    for index, x in enumerate((-0.48, 0.0, 0.48)):
        sag = (0.030, 0.018, 0.036)[index]

        def sat(n, q, sag=sag):
            if n.z > 0.3:
                q.z -= sag * (1 - n.x * n.x) * (1 - n.y * n.y)
            if n.y < -0.3:
                q.y -= 0.014 * (1 - n.x * n.x) * (1 - n.z * n.z)
            return q
        start = p.round.mark()
        p.round.pillow((x, -0.055, 0.39), (0.475, 0.66, 0.17), "leather", seat, r=0.05, seg=1, div=(1, 1, 0), skip="bk", fn=sat)
        p.round.move(start, shift(0, (0.0, -0.004, 0.006)[index], 0) @ rot("Z", (0.0, 1.2, -2.5)[index], (x, -0.055, 0.39)))
    for index, x in enumerate((-0.48, 0.0, 0.48)):
        def puff(n, q):
            if n.y < 0.0:
                q.y -= 0.035 * (1 - n.x * n.x) * (1 - n.z * n.z)
            q.z -= 0.012 * (1 - abs(n.x)) * max(0.0, n.z)
            return q
        start = p.round.mark()
        p.round.pillow((x, 0.155, 0.665), (0.47, 0.15, 0.40), "leather", seat, r=0.055, seg=1, div=(1, 0, 1), skip="k", fn=puff)
        lean = (-10, -14, -9)[index]
        p.round.move(start, shift(0, 0, (0.0, -0.012, 0.0)[index]) @ rot("Y", (0, 2.5, -1.5)[index], (x, 0.155, 0.5))
                     @ rot("X", lean, (x, 0.155, 0.48)))
    # Plaid throw over the left arm.
    path = [(-0.712, 0.40), (-0.712, 0.565), (-0.752, 0.624), (-0.895, 0.624), (-0.934, 0.565), (-0.934, 0.22)]
    lengths = [0.0]
    for a, b in zip(path, path[1:]):
        lengths.append(lengths[-1] + math.dist(a, b))

    def throw(u, v):
        s = u * lengths[-1]
        for i in range(len(path) - 1):
            if s <= lengths[i + 1] or i == len(path) - 2:
                t = (s - lengths[i]) / (lengths[i + 1] - lengths[i])
                x = path[i][0] + (path[i + 1][0] - path[i][0]) * t
                z = path[i][1] + (path[i + 1][1] - path[i][1]) * t
                break
        hem = 0.012 * math.sin(v * 9.0) * (1.0 if u > 0.75 else 0.0)
        return (x - hem, -0.30 + 0.32 * v + 0.015 * math.sin(u * 7.0), z - 0.02 * math.sin(v * 5.0) * (u > 0.9))

    def plaid(u, v):
        stripe = (int(u * 10) % 3 == 0) + (int(v * 5) % 2 == 0)
        return ((0.56, 0.20, 0.17), (0.42, 0.16, 0.15), (0.20, 0.16, 0.16))[stripe]
    p.round.sheet(throw, 10, 4, "fabric", plaid, flip=True)
    # A loose cushion slumped in the right corner.
    def loose(n, q):
        q.y *= 0.45 + 0.55 * (1 - n.x * n.x) * (1 - n.z * n.z)
        return q
    start = p.round.mark()
    p.round.pillow((0.55, -0.02, 0.66), (0.36, 0.15, 0.36), "fabric", (0.72, 0.56, 0.24), r=0.05, seg=1, div=(1, 0, 1), fn=loose)
    p.round.move(start, rot("Z", -24, (0.55, 0.0, 0.66)) @ rot("X", -22, (0.55, 0.0, 0.50)) @ rot("Y", 9, (0.55, 0.0, 0.66)))
    age = soft_age(0.2, 0.35, fabric_fade())
    return p.build(asset, age, age)


def bed(asset):
    """Single bed against the wall (+Y): slab head board, low foot board, a mattress, a quilted
    duvet thrown back at one corner and a pillow."""
    p = Piece("bed")
    key = "wood_furniture"
    p.soft.span(-0.48, 0.48, 0.925, 0.98, 0.0, 0.91, key, WOOD, div=0.3)
    p.soft.span(-0.44, 0.44, 0.915, 0.93, 0.50, 0.86, key, mul(WOOD, grey(0.86)), skip="k")
    p.soft.span(-0.48, 0.48, -0.975, -0.94, 0.0, 0.44, key, WOOD, div=0.3)
    for side in (-1, 1):
        p.soft.span(side * 0.445, side * 0.48, -0.94, 0.925, 0.16, 0.34, key, mul(WOOD, grey(0.94)), skip="fk")
    p.hard.quad([(-0.445, -0.94, 0.22), (0.445, -0.94, 0.22), (0.445, 0.925, 0.22), (-0.445, 0.925, 0.22)], "plastic", SHADOW, (0, 0, -1))
    sheet_color = (0.80, 0.78, 0.70)
    p.round.pillow((0, -0.008, 0.42), (0.885, 1.84, 0.21), "fabric", sheet_color, r=0.05, seg=(2, 2, 2), div=(1, 2, 0), skip="b")
    # Duvet: across the bed (u) it hangs over both sides; along it (v) from the foot to a
    # diagonal head edge. Quilted squares on top, broad wrinkles, a thick rolled edge.
    path = [(-0.474, 0.27), (-0.474, 0.50), (-0.43, 0.548), (0.43, 0.548), (0.474, 0.50), (0.474, 0.30)]
    lengths = [0.0]
    for a, b in zip(path, path[1:]):
        lengths.append(lengths[-1] + math.dist(a, b))

    def duvet(u, v):
        s = u * lengths[-1]
        for i in range(len(path) - 1):
            if s <= lengths[i + 1] or i == len(path) - 2:
                t = (s - lengths[i]) / (lengths[i + 1] - lengths[i])
                x = path[i][0] + (path[i + 1][0] - path[i][0]) * t
                z = path[i][1] + (path[i + 1][1] - path[i][1]) * t
                break
        head = 0.42 - 0.34 * u ** 1.5
        y = -0.935 + (head + 0.935) * v
        top = 1.0 if 2 <= i <= 2 else 0.0
        side = 0.0 if top else 1.0
        z += top * (0.016 * abs(math.sin(u * math.pi * 6.0)) * abs(math.sin(v * math.pi * 7.0))
                    + 0.012 * math.sin(v * 8.0 + u * 5.0))
        x += side * 0.012 * math.sin(v * 13.0 + u * 3.0) * (1 if x > 0 else -1)
        z += side * 0.03 * math.sin(v * 6.0 + (2.0 if x > 0 else 0.0)) * (1.0 - (z - 0.27) / 0.25)
        if v > 0.93:
            z += 0.035 * top
        if v < 0.04:
            z = min(z, 0.50) - 0.10 * top
            y = -0.972
        return (x, y, z)

    def quilt(u, v):
        if v > 0.93:
            return (0.84, 0.80, 0.70)
        square = (int(u * 6.0 + 0.5) + int(v * 7.0)) % 2
        return (0.60, 0.36, 0.36) if square else (0.66, 0.42, 0.40)
    p.round.sheet(duvet, 20, 15, "fabric", quilt)
    def head(n, q):
        if n.z > 0.0:
            q.z -= 0.03 * (1 - n.x * n.x) * (1 - n.y * n.y)
        q.z *= 0.55 + 0.45 * (1 - n.x ** 4) * (1 - n.y ** 4) if n.z > 0 else 1.0
        return q
    start = p.round.mark()
    p.round.pillow((-0.03, 0.67, 0.60), (0.56, 0.36, 0.15), "fabric", (0.86, 0.84, 0.76), r=0.06, seg=(2, 2, 1), div=(1, 1, 0), fn=head)
    p.round.move(start, rot("Z", 7, (-0.03, 0.67, 0.6)))

    def stains(point, normal, key, color):
        if key != "fabric":
            return color
        blot = vnoise(point.x * 5.0 + 3, point.y * 4.0, 11)
        return mix(color, mul(color, (0.78, 0.70, 0.56)), max(0.0, blot - 0.55) * 1.4)
    return p.build(asset, worn(0.25, 0.45, edge=1.14), soft_age(0.0001, 0.0, stains))


def table(asset):
    """Dining table: chamfered top with ring marks, apron, tapered legs; a newspaper, a bowl
    and a tipped mug left on it."""
    p = Piece("table")
    key = "wood_furniture"
    for x in (-0.585, 0.585):
        for y in (-0.365, 0.365):
            start = p.soft.mark()
            p.soft.box((x, y, 0.37), (0.065, 0.065, 0.74), UPRIGHT, WOOD_DARK, skip="t")
            for index in range(start, len(p.soft.vertices)):
                vx, vy, vz = p.soft.vertices[index]
                squeeze = 0.62 + 0.38 * vz / 0.74
                p.soft.vertices[index] = (x + (vx - x) * squeeze, y + (vy - y) * squeeze, vz)
    p.soft.span(-0.60, 0.60, -0.38, 0.38, 0.655, 0.755, key, mul(WOOD, grey(0.84)), skip="tb")
    p.soft.span(-0.66, 0.66, -0.44, 0.44, 0.755, 0.795, key, WOOD, div=0.22)
    start = p.hard.mark()
    paper = (0.90, 0.88, 0.80)
    p.hard.span(-0.17, 0.17, -0.12, 0.12, 0.795, 0.801, PAINT, paper, skip="b", div=0.12)
    p.hard.move(start, shift(0.24, -0.13, 0) @ rot("Z", 17))
    bowl = (0.88, 0.90, 0.95)
    p.round.lathe((-0.30, 0.10, 0.795), [(0.045, 0), (0.085, 0.045), (0.078, 0.045), (0.04, 0.012), (0.0, 0.012)], PAINT, bowl,
                  sides=10, caps="")
    p.round.lathe((0.02, 0.22, 0.836), [(0.038, 0), (0.038, 0.09), (0.032, 0.09), (0.032, 0.012), (0.0, 0.012)], PAINT,
                  (0.62, 0.30, 0.24), sides=8, axis=(1, 0.5, 0), caps="")

    def top_wear(point, normal, key, color):
        if key != "wood_furniture" or normal.z < 0.9 or point.z < 0.78:
            return color
        patch = vnoise(point.x * 3.1 + 5, point.y * 3.7 + 1, 7)
        ring = max(0.0, 1.0 - abs(math.hypot(point.x + 0.30, point.y - 0.10) - 0.13) / 0.06)
        return mul(color, grey(0.84 + 0.22 * patch - 0.16 * ring))
    return p.build(asset, worn(0.3, 0.45, edge=1.16, extra=top_wear), soft_age(0.0001, 0.0))


def chair(asset):
    """Wooden dining chair: raked back legs, two back rails with slats, stretchers, a vinyl seat pad."""
    p = Piece("chair")
    key = "wood_furniture"
    for x in (-0.20, 0.20):
        # Back leg and post in one raked piece.
        p.soft.loft([[(x - 0.022, 0.185, 0.0), (x + 0.022, 0.185, 0.0), (x + 0.022, 0.225, 0.0), (x - 0.022, 0.225, 0.0)],
                     [(x - 0.024, 0.165, 0.43), (x + 0.024, 0.165, 0.43), (x + 0.024, 0.213, 0.43), (x - 0.024, 0.213, 0.43)],
                     [(x - 0.02, 0.198, 0.86), (x + 0.02, 0.198, 0.86), (x + 0.02, 0.235, 0.86), (x - 0.02, 0.235, 0.86)]],
                    UPRIGHT, WOOD_DARK)
        p.soft.loft([[(x - 0.018, -0.228, 0.0), (x + 0.018, -0.228, 0.0), (x + 0.018, -0.192, 0.0), (x - 0.018, -0.192, 0.0)],
                     [(x - 0.024, -0.228, 0.42), (x + 0.024, -0.228, 0.42), (x + 0.024, -0.18, 0.42), (x - 0.024, -0.18, 0.42)]],
                    UPRIGHT, WOOD_DARK)
        p.hard.span(x - 0.011, x + 0.011, -0.19, 0.19, 0.165, 0.20, key, mul(WOOD_DARK, grey(0.9)), skip="fk")
    p.hard.span(-0.19, 0.19, -0.218, -0.196, 0.24, 0.275, key, mul(WOOD_DARK, grey(0.9)), skip="lr")
    p.soft.span(-0.21, 0.21, -0.225, 0.20, 0.36, 0.425, key, mul(WOOD_DARK, grey(0.92)), skip="tb")
    p.soft.span(-0.23, 0.23, -0.235, 0.215, 0.425, 0.447, key, WOOD)

    def pad(n, q):
        if n.z > 0:
            q.z -= 0.008 * (1 - n.x * n.x) * (1 - n.y * n.y)
        return q
    p.round.pillow((0, -0.015, 0.462), (0.41, 0.40, 0.04), "leather", (0.36, 0.17, 0.13), r=0.018, seg=1, div=(1, 1, 0), skip="b", fn=pad)
    for z0, z1 in ((0.76, 0.85), (0.56, 0.60)):
        p.soft.span(-0.18, 0.18, 0.20, 0.222, z0, z1, key, WOOD, skip="lr")
    for x in (-0.10, 0.0, 0.10):
        p.hard.span(x - 0.016, x + 0.016, 0.204, 0.218, 0.60, 0.76, key, mul(WOOD, grey(0.92)), skip="tb")
    return p.build(asset, worn(0.2, 0.5, edge=1.2), soft_age(0.0001, 0.0, fabric_fade(5, 2.0)))


def kitchen(asset):
    """Korean sink unit: ivory laminate doors and drawers with bar handles on a dark plinth, a
    stainless top with a sunk basin and upstand, a swan-neck tap, a dish rack with bowls and a
    two-ring table gas range with a pot."""
    p = Piece("kitchen")
    p.hard.span(-0.93, 0.93, -0.25, 0.30, 0.0, 0.10, "plastic", SHADOW, skip="bt")
    p.hard.span(-0.95, 0.95, -0.30, 0.31, 0.10, 0.84, CHIPPED, mul(IVORY, grey(0.62)), skip="bt")
    bays = (-0.95, -0.32, 0.32, 0.95)
    rects, handles = [], []
    for bay in range(3):
        x0, x1 = bays[bay], bays[bay + 1]
        middle = (x0 + x1) / 2
        if bay == 2:
            for z0, z1 in ((0.11, 0.35), (0.35, 0.59), (0.59, 0.83)):
                rects.append((x0, x1, z0, z1))
                handles.append((middle, (z0 + z1) / 2 + 0.05, False))
        else:
            top = 0.83 if bay == 0 else 0.66
            if bay == 1:
                rects.append((x0, x1, 0.66, 0.83))
                handles.append((middle, 0.75, False))
            rects += [(x0, middle, 0.11, top), (middle, x1, 0.11, top)]
            handles += [(middle - 0.05, top - 0.13, True), (middle + 0.05, top - 0.13, True)]
    start = p.fine.mark()
    fronts(p.fine, rects[:1], -0.30, CHIPPED, IVORY)
    p.fine.move(start, rot("Z", -3.0, (-0.95, -0.30, 0)))
    fronts(p.fine, rects[1:], -0.30, CHIPPED, IVORY, seed=4)
    for index, (x, z, vertical) in enumerate(handles):
        if index:
            bar_handle(p.round, x, -0.318, z, 0.13, vertical, color=(0.56, 0.57, 0.58))
    # Stainless top around the basin.
    steel = mul(STEEL, grey(0.92))
    xs, ys = [-0.98, -0.80, -0.30, 0.98], [-0.345, -0.21, 0.19, 0.33]
    for i in range(3):
        for j in range(3):
            if (i, j) != (1, 1):
                p.hard.span(xs[i], xs[i + 1], ys[j], ys[j + 1], 0.84, 0.88, METAL, steel, div=0.5,
                            skip="b" + ("" if i == 0 else "l") + ("" if i == 2 else "r") + ("" if j == 0 else "f") + ("" if j == 2 else "k"))
    basin = mul(steel, grey(0.72))
    ring0 = [(-0.80, -0.21, 0.88), (-0.30, -0.21, 0.88), (-0.30, 0.19, 0.88), (-0.80, 0.19, 0.88)]
    ring1 = [(-0.775, -0.185, 0.73), (-0.325, -0.185, 0.73), (-0.325, 0.165, 0.73), (-0.775, 0.165, 0.73)]
    p.hard.loft([ring1, ring0], METAL, basin, caps="", flip=False)
    p.hard.quad(ring1, METAL, mul(basin, grey(0.8)), (0, 0, 1))
    p.round.lathe((-0.55, -0.01, 0.731), [(0.026, 0), (0.02, 0.004), (0.0, 0.004)], "plastic", BLACK, sides=6, caps="")
    p.hard.span(-0.98, 0.98, 0.31, 0.33, 0.88, 0.96, METAL, steel, skip="b", div=0.3)
    # Tap.
    p.round.lathe((-0.55, 0.255, 0.88), [(0.032, 0), (0.028, 0.03), (0.018, 0.04)], METAL, CHROME, sides=8, caps="")
    p.round.pipe([(-0.55, 0.255, 0.91), (-0.55, 0.255, 1.07), (-0.55, 0.225, 1.115), (-0.55, 0.14, 1.131), (-0.55, 0.075, 1.105),
                  (-0.55, 0.06, 1.07)], 0.013, METAL, CHROME, sides=6)
    p.round.pipe([(-0.50, 0.255, 0.925), (-0.44, 0.255, 0.95)], 0.008, METAL, CHROME, sides=4)
    # Dish rack with two bowls, left of the range.
    wire = (0.60, 0.61, 0.62)
    p.round.pipe([(-0.22, -0.14, 0.89), (0.10, -0.14, 0.89), (0.10, 0.20, 0.89), (-0.22, 0.20, 0.89)], 0.006, "plastic", wire, sides=4, closed=True)
    p.round.pipe([(-0.22, -0.14, 0.96), (0.10, -0.14, 0.96), (0.10, 0.20, 0.96), (-0.22, 0.20, 0.96)], 0.006, "plastic", wire, sides=4, closed=True)
    for x, y in ((-0.22, -0.14), (0.10, -0.14), (0.10, 0.20), (-0.22, 0.20)):
        p.hard.span(x - 0.005, x + 0.005, y - 0.005, y + 0.005, 0.88, 0.96, "plastic", wire, skip="tb")
    for index, x in enumerate((-0.15, -0.09, -0.03)):
        p.round.lathe((x, 0.03, 0.965), [(0.0, 0), (0.075, 0.012), (0.085, 0.03), (0.0, 0.016)], PAINT,
                      ((0.86, 0.88, 0.92), (0.62, 0.74, 0.86), (0.86, 0.88, 0.92))[index], sides=10, axis=(1, 0, 0.25), caps="")
    # Table gas range.
    p.soft.span(0.28, 0.86, -0.25, 0.21, 0.88, 0.955, PAINT, (0.80, 0.82, 0.88), skip="b")
    p.hard.span(0.30, 0.84, -0.20, 0.19, 0.955, 0.962, "plastic", (0.10, 0.10, 0.10), skip="b")
    for x in (0.43, 0.71):
        p.round.lathe((x, -0.005, 0.962), [(0.075, 0), (0.07, 0.012), (0.03, 0.012), (0.03, 0.02), (0.0, 0.02)], "plastic", (0.05, 0.05, 0.05),
                      sides=8, caps="")
        for k in range(4):
            a = math.tau * (k + 0.5) / 4
            p.hard.span(x + 0.085 * math.cos(a) - 0.008, x + 0.085 * math.cos(a) + 0.008, -0.005 + 0.085 * math.sin(a) - 0.008,
                        -0.005 + 0.085 * math.sin(a) + 0.008, 0.962, 0.99, "plastic", BLACK, skip="b")
        p.round.lathe((x, -0.252, 0.915), [(0.022, 0), (0.018, 0.02), (0.0, 0.02)], "plastic", BLACK, sides=6, axis=(0, -1, 0), caps="")
    pot = (0.70, 0.72, 0.80)
    p.round.lathe((0.43, -0.005, 0.99), [(0.10, 0), (0.115, 0.012), (0.115, 0.13), (0.105, 0.13), (0.105, 0.10), (0.0, 0.10)], PAINT, pot,
                  sides=10, caps="", colors=[pot, pot, pot, mul(pot, grey(0.6)), (0.24, 0.17, 0.10)])
    for side in (-1, 1):
        p.hard.span(0.43 + side * 0.115, 0.43 + side * 0.16, -0.03, 0.02, 1.095, 1.108, "plastic", BLACK)

    def grime(point, normal, key, color):
        if key == PAINT and normal.y < -0.5 and point.z < 0.84:
            run = vnoise(point.x * 9.0, 0.4, 5)
            drip = max(0.0, run - 0.45) * max(0.0, point.z - 0.1)
            color = mix(color, mul(color, (0.70, 0.62, 0.50)), drip * 2.0)
        if key == PAINT and normal.z > 0.9 and 0.87 < point.z < 0.89:
            patch = vnoise(point.x * 4.0, point.y * 6.0, 9)
            color = mix(color, mul(color, (0.80, 0.70, 0.58)), max(0.0, patch - 0.45) * 1.2)
        return color
    return p.build(asset, worn(0.3, 0.45, grain=0.05, dust=0.02, edge=1.08, extra=grime), soft_age(0.0001, 0.0))


def shelf(asset):
    """Bolted steel angle rack with board decks: cartons, paint tins, a tool box, a jerry can
    and a folded tarpaulin left on it."""
    p = Piece("shelf")
    paint = (0.42, 0.50, 0.62)
    for x in (-0.83, 0.83):
        for y in (-0.23, 0.23):
            sx, sy = (1 if x > 0 else -1), (1 if y > 0 else -1)
            p.hard.span(x - 0.02, x + 0.02, y + sy * 0.014, y + sy * 0.02, 0.0, 1.77, "rust_metal", paint, skip="b")
            p.hard.span(x + sx * 0.014, x + sx * 0.02, y - 0.02, y + 0.02, 0.0, 1.77, "rust_metal", paint, skip="b")
    decks = [0.16, 0.67, 1.18, 1.69]
    for index, z in enumerate(decks):
        p.soft.span(-0.81, 0.81, -0.225, 0.225, z - 0.012, z + 0.012, "wood_furniture", mul(WOOD_PALE, grey(0.9 + 0.1 * (index % 2))))
        for y in (-0.243, 0.243):
            p.hard.span(-0.83, 0.83, y - 0.004, y + 0.004, z - 0.05, z + 0.014, "rust_metal", paint, skip="lr")
        for x in (-0.845, 0.845):
            p.hard.span(x - 0.004, x + 0.004, -0.23, 0.23, z - 0.05, z + 0.014, "rust_metal", paint, skip="fk")
    for a, b in (((-0.81, 0.2), (0.81, 1.66)), ((-0.81, 1.66), (0.81, 0.2))):
        for facing, y in (((0, -1, 0), 0.238), ((0, 1, 0), 0.249)):
            p.hard.quad([(a[0], y, a[1] - 0.018), (b[0], y, b[1] - 0.018), (b[0], y, b[1] + 0.018), (a[0], y, a[1] + 0.018)],
                        "rust_metal", mul(paint, grey(0.85)), facing)
    d0, d1, d2 = (z + 0.012 for z in decks[:3])
    carton(p.soft, -0.50, 0.0, d0, (0.46, 0.36, 0.30), 4, hard=p.hard)
    carton(p.soft, 0.47, 0.02, d1, (0.40, 0.34, 0.24), -3, hard=p.hard)
    carton(p.soft, 0.43, 0.01, d1 + 0.24, (0.30, 0.26, 0.17), 11, 0.9, hard=p.hard)
    carton(p.soft, -0.52, 0.03, d2, (0.36, 0.30, 0.22), -6, 0.95, hard=p.hard, open_flaps=True)
    goods(p.soft, p.round, -0.70, 0.10, -0.16, d1, 0.2, "tin", 5, fill=0.75, height=0.2)
    # Tool box.
    p.soft.span(0.08, 0.52, -0.13, 0.09, d2, d2 + 0.14, "rust_metal", (0.85, 0.36, 0.30), skip="b")
    p.soft.span(0.08, 0.52, -0.135, 0.095, d2 + 0.14, d2 + 0.165, "rust_metal", (0.80, 0.32, 0.27), skip="b")
    bar_handle(p.round, 0.30, -0.02, d2 + 0.165, 0.16, color=BLACK)
    p.round.vertices[-16:] = [(v[0], -0.02, v[2] + (-0.02 - v[1])) for v in p.round.vertices[-16:]]
    # Jerry can and a folded tarpaulin on the bottom deck.
    p.round.pillow((0.36, 0.0, d0 + 0.19), (0.30, 0.16, 0.38), "plaster", (0.36, 0.44, 0.30), r=0.035, seg=1, skip="b")
    p.round.lathe((0.44, 0.0, d0 + 0.38), [(0.022, 0), (0.022, 0.035), (0.0, 0.035)], "plastic", BLACK, sides=6, caps="")
    p.round.pillow((-0.04, 0.0, d0 + 0.05), (0.38, 0.30, 0.10), "fabric", (0.34, 0.44, 0.62), r=0.03, seg=1, div=(1, 0, 0), skip="b")

    def rust(point, normal, key, color):
        if key != "rust_metal":
            return color
        patch = vnoise(point.x * 5.0 + point.y * 7.0, point.z * 5.0, 6)
        return mix(color, mul(color, (0.80, 0.56, 0.42)), max(0.0, patch - 0.5) * 1.5 + max(0.0, 1.0 - point.z / 0.25) * 0.5)
    return p.build(asset, worn(0.2, 0.4, dust=0.09, extra=rust), soft_age(0.0001, 0.0, rust))


def counter_body(p, laminate, front, top=(0.95, 0.93, 0.88), panels=3):
    """Shared body of the shop, pharmacy and checkout counters: X -0.87..0.87, Y -0.35..0.35, top at 0.89."""
    p.hard.span(-0.80, 0.80, -0.27, 0.29, 0.0, 0.10, "plastic", SHADOW, skip="bt")
    p.soft.span(-0.825, 0.825, -0.31, 0.315, 0.10, 0.81, laminate[0], laminate[1], skip="bt", div=0.4)
    width = 1.60 / panels
    rects = [(-0.80 + width * i, -0.80 + width * (i + 1), 0.14, 0.77) for i in range(panels)]
    fronts(p.fine, rects, -0.31, front[0], front[1], thickness=0.014, gap=0.012, vary=0.04)
    for x0, x1, z0, z1 in rects:
        p.fine.span(x0 + 0.07, x1 - 0.07, -0.330, -0.324, z0 + 0.07, z1 - 0.07, front[0], mul(front[1], grey(0.9)), skip="k")
    p.soft.span(-0.87, 0.87, -0.35, 0.35, 0.81, 0.85, PAINT, top, div=0.3)
    # Staff side: an open shelf recess.
    p.hard.span(-0.76, 0.76, 0.25, 0.316, 0.16, 0.76, "plastic", SHADOW, skip="fbtlr")
    p.hard.span(-0.76, 0.76, 0.24, 0.317, 0.44, 0.46, laminate[0], laminate[1], skip="f")


def counter(asset):
    """Shop counter: wood-grain carcass with framed front panels, a worn laminate top, a till
    drawer left open, a ledger and a desk bell."""
    p = Piece("counter")
    counter_body(p, ("wood_furniture", WOOD_DARK), ("wood_furniture", WOOD))
    # Old cash drawer unit with the drawer pulled out and empty.
    p.soft.span(0.30, 0.72, -0.20, 0.20, 0.85, 0.89, PAINT, (0.34, 0.35, 0.38), skip="b")
    p.soft.span(0.33, 0.69, -0.33, -0.19, 0.853, 0.873, PAINT, (0.30, 0.31, 0.34))
    p.hard.span(0.345, 0.675, -0.32, -0.20, 0.866, 0.8735, "plastic", SHADOW, skip="b")
    start = p.hard.mark()
    p.soft.span(-0.52, -0.22, -0.16, 0.06, 0.85, 0.868, "fabric", (0.30, 0.22, 0.20), skip="b")
    p.hard.span(-0.51, -0.23, -0.15, 0.05, 0.868, 0.870, PAINT, (0.95, 0.93, 0.86), skip="b")
    p.round.lathe((-0.02, 0.0, 0.85), [(0.045, 0), (0.045, 0.008), (0.035, 0.03), (0.012, 0.042), (0.008, 0.055), (0.0, 0.055)], PAINT,
                  (0.74, 0.66, 0.40), sides=8, caps="")

    def scuffs(point, normal, key, color):
        if normal.y < -0.5 and point.z < 0.45:
            return mul(color, grey(0.80 + 0.20 * vnoise(point.x * 6.0, point.z * 9.0, 4)))
        return color
    return p.build(asset, worn(0.3, 0.5, edge=1.14, extra=scuffs), soft_age(0.0001, 0.0))


def cabinet(asset):
    """Tall two-door wooden cupboard: frame-and-panel doors (one hanging ajar), round knobs, a
    moulded top and a plinth."""
    p = Piece("dev_cabinet")
    key = "wood_furniture"
    p.hard.span(-0.37, 0.37, -0.20, 0.21, 0.0, 0.07, "plastic", SHADOW, skip="bt")
    p.soft.span(-0.39, 0.39, -0.235, 0.225, 0.06, 1.18, UPRIGHT, WOOD, skip="b", div=0.45)
    p.soft.span(-0.405, 0.405, -0.262, 0.23, 1.18, 1.215, key, mul(WOOD, grey(0.9)))
    p.soft.span(-0.395, 0.395, -0.25, 0.23, 1.215, 1.243, key, WOOD)
    p.hard.span(-0.36, 0.36, -0.2355, -0.23, 0.10, 1.15, "plastic", SHADOW, skip="k")
    for side in (-1, 1):
        start_soft, start_round = p.fine.mark(), p.round.mark()
        x0, x1 = (0.004, 0.375) if side > 0 else (-0.375, -0.004)
        tone = mul(WOOD, grey(0.97 if side > 0 else 1.0))
        # Stiles and rails round two sunk panels.
        for z0, z1 in ((0.09, 0.60), (0.60, 1.16)):
            p.fine.span(x0 + 0.05, x1 - 0.05, -0.245, -0.238, z0 + 0.05, z1 - 0.05, UPRIGHT, mul(tone, grey(0.86)), skip="k")
            p.fine.span(x0, x0 + 0.055, -0.258, -0.238, z0, z1, UPRIGHT, tone, skip="k")
            p.fine.span(x1 - 0.055, x1, -0.258, -0.238, z0, z1, UPRIGHT, tone, skip="k")
            p.fine.span(x0 + 0.055, x1 - 0.055, -0.258, -0.238, z0, z0 + 0.055, key, tone, skip="klr")
            p.fine.span(x0 + 0.055, x1 - 0.055, -0.258, -0.238, z1 - 0.055, z1, key, tone, skip="klr")
        knob(p.round, x0 + 0.028 if side > 0 else x1 - 0.028, -0.258, 0.64, color=(0.62, 0.52, 0.30))
        if side > 0:
            turn = rot("Z", 5.0, (0.375, -0.238, 0))
            p.fine.move(start_soft, turn)
            p.round.move(start_round, turn)
    return p.build(asset, worn(0.3, 0.45, edge=1.12), soft_age(0.0001, 0.0))


def crate(asset):
    """Slatted timber crate: gaps between the slats show the dark inside, corner battens, a
    diagonal brace in front, a board lid with one board slipped and rope handles."""
    p = Piece("dev_crate")
    p.hard.span(-0.35, 0.35, -0.26, 0.26, 0.02, 0.47, "plastic", SHADOW, skip="b")
    for row in range(4):
        z = 0.068 + row * 0.118
        tone = 0.86 + 0.14 * hsh(row, 1, 7)
        for y, skip in ((-0.28, "k"), (0.28, "f")):
            p.fine.span(-0.365, 0.365, y - 0.011, y + 0.011, z - 0.052, z + 0.052, "planks", grey(tone), skip=skip)
        for x, skip in ((-0.357, "r"), (0.357, "l")):
            p.fine.span(x - 0.011, x + 0.011, -0.269, 0.269, z - 0.052, z + 0.052, "planks", grey(tone * 0.95), skip=skip + "fk")
    for x in (-0.325, 0.325):
        p.fine.span(x - 0.048, x + 0.048, -0.312, -0.291, 0.0, 0.49, "planks_v", grey(0.82), skip="k")
        p.fine.span(x - 0.048, x + 0.048, 0.291, 0.308, 0.0, 0.49, "planks_v", grey(0.82), skip="f")
    start = p.fine.mark()
    p.fine.box((0, -0.302, 0.245), (0.66, 0.02, 0.085), "planks", grey(0.92), skip="k")
    p.fine.move(start, rot("Y", -32, (0, -0.302, 0.245)))
    for index in range(4):
        y = -0.215 + index * 0.143
        start = p.fine.mark()
        p.fine.box((0, y, 0.50), (0.75, 0.135, 0.02), "planks", grey(0.84 + 0.16 * hsh(index, 3, 2)))
        if index == 2:
            p.fine.move(start, rot("Z", 4.0, (0.3, y, 0.49)))
    for x in (-0.31, 0.31):
        p.fine.span(x - 0.045, x + 0.045, -0.30, 0.30, 0.508, 0.518, "planks_v", grey(0.78), skip="b")
    for side in (-1, 1):
        x = side * 0.369
        p.round.pipe([(x, -0.07, 0.34), (x + side * 0.02, -0.06, 0.30), (x + side * 0.03, 0.0, 0.26), (x + side * 0.02, 0.06, 0.30),
                      (x, 0.07, 0.34)], 0.009, "fabric", (0.78, 0.70, 0.52), sides=4)
    return p.build(asset, worn(0.12, 0.35, grain=0.10, edge=1.08), soft_age(0.0001, 0.0))


def chest(asset):
    """Low timber chest: plank sides, steel corner straps and bands, a thick lid of four boards,
    a hasp and padlock in front and a rope handle on each end."""
    p = Piece("dev_storage_box")
    for x in (-0.28, 0.28):
        p.hard.span(x - 0.045, x + 0.045, -0.25, 0.25, 0.0, 0.04, "planks_v", grey(0.7), skip="bt")
    heights = [0.04, 0.195, 0.35, 0.505]
    for index, (z0, z1) in enumerate(zip(heights, heights[1:])):
        inset = 0.006 if index == 1 else 0.0
        p.fine.span(-0.375 + inset, 0.375 - inset, -0.25 + inset, 0.25 - inset, z0 + 0.002, z1 - 0.002, "planks", grey((0.90, 1.0, 0.94)[index]))
    strap = (0.62, 0.64, 0.68)
    for x in (-0.24, 0.24):
        p.hard.span(x - 0.03, x + 0.03, -0.256, 0.256, 0.04, 0.507, "rust_metal", strap, skip="bt")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.hard.span(sx * 0.335, sx * 0.381, sy * 0.21, sy * 0.256, 0.04, 0.507, "rust_metal", strap, skip="bt")
    lid = p.group(bevel=0.012)
    for index in range(4):
        y = -0.205 + index * 0.137
        lid.span(-0.40, 0.40, y - 0.067, y + 0.067, 0.512, 0.62, "planks", grey(0.88 + 0.12 * hsh(index, 5, 3)), skip="b")
    for x in (-0.24, 0.24):
        p.hard.span(x - 0.03, x + 0.03, -0.278, 0.278, 0.51, 0.626, "rust_metal", strap, skip="b")
    p.soft.span(-0.035, 0.035, -0.29, -0.256, 0.40, 0.56, "rust_metal", strap, skip="k")
    p.round.pipe([(-0.016, -0.292, 0.43), (-0.016, -0.292, 0.395), (0.016, -0.292, 0.395), (0.016, -0.292, 0.43)], 0.005, "plastic",
                 (0.5, 0.5, 0.5), sides=4)
    p.soft.span(-0.026, 0.026, -0.305, -0.28, 0.345, 0.395, PAINT, (0.70, 0.60, 0.30))
    for side in (-1, 1):
        x = side * 0.377
        p.round.pipe([(x, -0.08, 0.40), (x + side * 0.018, -0.07, 0.36), (x + side * 0.023, 0.0, 0.32), (x + side * 0.018, 0.07, 0.36),
                      (x, 0.08, 0.40)], 0.009, "fabric", (0.78, 0.70, 0.52), sides=4)

    def rust(point, normal, key, color):
        if key != "rust_metal":
            return color
        return mix(color, mul(color, (0.80, 0.55, 0.40)), 0.2 + 0.5 * vnoise(point.x * 9.0 + point.y * 9.0, point.z * 9.0, 8))
    return p.build(asset, worn(0.12, 0.35, grain=0.10, edge=1.1, extra=rust), soft_age(0.0001, 0.0))


def stacked_boxes(asset):
    """Three moving cartons with packing tape: two on the floor, one on top with its flaps open."""
    p = Piece("stacked_boxes")
    g = p.group(bevel=0.006)
    carton(g, -0.34, 0.0, 0.0, (0.62, 0.66, 0.56), 2, 1.0, hard=p.hard)
    carton(g, 0.35, -0.03, 0.0, (0.58, 0.62, 0.48), -4, 0.92, hard=p.hard)
    carton(g, -0.21, 0.02, 0.56, (0.60, 0.56, 0.40), 9, 0.97, tape=False, open_flaps=True, hard=p.hard)
    p.hard.quad([(-0.49, -0.24, 0.90), (0.07, -0.24, 0.90), (0.07, 0.28, 0.90), (-0.49, 0.28, 0.90)], "plastic", SHADOW, (0, 0, 1))
    for index, (x, z) in enumerate(((-0.34, 0.30), (0.35, 0.26))):
        p.hard.quad([(x - 0.11, -0.345 + index * 0.02, z - 0.07), (x + 0.11, -0.345 + index * 0.02, z - 0.07),
                     (x + 0.11, -0.345 + index * 0.02, z + 0.07), (x - 0.11, -0.345 + index * 0.02, z + 0.07)],
                    PAINT, (0.95, 0.93, 0.88), (0, -1, 0))
    p.hard.move(len(p.hard.vertices) - 8, shift(0, 0.012, 0))

    def damp(point, normal, key, color):
        if key != "cardboard":
            return color
        blot = vnoise(point.x * 4.0 + point.y * 3.0, point.z * 4.0, 21)
        return mix(color, mul(color, (0.72, 0.64, 0.52)), max(0.0, blot - 0.5) * 1.6)
    return p.build(asset, worn(0.25, 0.5, grain=0.08, edge=1.08, extra=damp), soft_age(0.0001, 0.0))


def trailer_bed(asset):
    """Built-in trailer bunk along the wall: drawer base, a thin mattress, a wool blanket with a
    folded-back edge, a pillow at the head board (+X)."""
    p = Piece("trailer_bed")
    key = "wood_furniture"
    p.hard.span(-0.86, 0.86, -0.33, 0.36, 0.0, 0.06, "plastic", SHADOW, skip="bt")
    p.soft.span(-0.89, 0.885, -0.36, 0.379, 0.06, 0.30, key, WOOD, skip="b", div=0.4)
    fronts(p.fine, [(-0.87, -0.30, 0.08, 0.28), (-0.30, 0.30, 0.08, 0.28), (0.30, 0.87, 0.08, 0.28)], -0.36, key, mul(WOOD, grey(1.05)))
    for x in (-0.585, 0.0, 0.585):
        bar_handle(p.round, x, -0.378, 0.19, 0.12, color=(0.5, 0.5, 0.5))
    p.soft.span(0.88, 0.93, -0.379, 0.379, 0.0, 0.70, key, WOOD_DARK, div=0.3)
    p.round.pillow((-0.005, 0.005, 0.36), (1.76, 0.73, 0.13), "fabric", (0.80, 0.78, 0.70), r=0.04, seg=(1, 1, 2), div=(2, 1, 0), skip="b")

    def blanket(u, v):
        x = -0.885 + 1.25 * u
        y = -0.372 + 0.744 * v
        edge = min(v, 1 - v)
        z = 0.44 + 0.008 * math.sin(u * 14.0 + v * 4.0) + 0.006 * math.sin(v * 17.0)
        if edge < 0.08:
            z = 0.36 + (z - 0.36) * (edge / 0.08) ** 0.5
        if u > 0.93:
            z += 0.03
            x -= 0.10 * (u - 0.93) / 0.07
        return (x, y, z)
    p.round.sheet(blanket, 14, 8, "fabric", lambda u, v: (0.74, 0.72, 0.62) if u > 0.93 else ((0.26, 0.36, 0.34) if int(u * 9) % 3 else (0.50, 0.50, 0.42)))

    def head(n, q):
        if n.z > 0:
            q.z -= 0.022 * (1 - n.x * n.x) * (1 - n.y * n.y)
        return q
    start = p.round.mark()
    p.round.pillow((0.64, 0.03, 0.475), (0.34, 0.50, 0.11), "fabric", (0.86, 0.84, 0.74), r=0.05, seg=(2, 2, 1), div=(1, 1, 0), fn=head)
    p.round.move(start, rot("Z", -6, (0.64, 0.03, 0.47)))
    return p.build(asset, worn(0.25, 0.4, edge=1.12), soft_age(0.0001, 0.0, fabric_fade(8)))


def trailer_kitchen(asset):
    """Trailer kitchenette: white cupboard with two doors and a drawer stack, a wood-grain top, a
    small inset sink with a tap and a two-ring hob with a kettle."""
    p = Piece("trailer_kitchen")
    p.hard.span(-0.74, 0.74, -0.20, 0.26, 0.0, 0.09, "plastic", SHADOW, skip="bt")
    p.hard.span(-0.77, 0.77, -0.245, 0.27, 0.09, 0.86, PAINT, mul(IVORY, grey(0.7)), skip="bt")
    rects = [(-0.77, -0.26, 0.10, 0.85), (-0.26, 0.25, 0.10, 0.85), (0.25, 0.77, 0.10, 0.35), (0.25, 0.77, 0.35, 0.60), (0.25, 0.77, 0.60, 0.85)]
    fronts(p.fine, rects, -0.245, PAINT, IVORY, seed=6)
    for x in (-0.31, -0.21):
        bar_handle(p.round, x, -0.263, 0.66, 0.12, True, color=(0.5, 0.5, 0.52))
    for z in (0.26, 0.51, 0.76):
        bar_handle(p.round, 0.51, -0.263, z, 0.12, color=(0.5, 0.5, 0.52))
    p.soft.span(-0.79, 0.79, -0.285, 0.285, 0.86, 0.90, "wood_furniture", WOOD_DARK)
    p.hard.span(-0.79, 0.79, 0.265, 0.285, 0.90, 0.99, PAINT, IVORY, skip="b")
    steel = mul(STEEL, grey(0.95))
    p.soft.span(-0.68, -0.13, -0.21, 0.20, 0.90, 0.912, METAL, steel, skip="b")
    ring0 = [(-0.62, -0.16, 0.9125), (-0.28, -0.16, 0.9125), (-0.28, 0.15, 0.9125), (-0.62, 0.15, 0.9125)]
    p.hard.quad(ring0, METAL, mul(steel, grey(0.38)), (0, 0, 1))
    p.round.lathe((-0.45, 0.0, 0.913), [(0.02, 0), (0.0, 0.001)], "plastic", BLACK, sides=6, caps="")
    p.round.pipe([(-0.43, 0.19, 0.91), (-0.43, 0.19, 1.07), (-0.43, 0.17, 1.10), (-0.43, 0.09, 1.105), (-0.43, 0.06, 1.07)], 0.012, METAL, CHROME, sides=6)
    p.soft.span(0.06, 0.70, -0.20, 0.20, 0.90, 0.925, "plastic", (0.10, 0.10, 0.10), skip="b")
    for x in (0.22, 0.54):
        p.round.lathe((x, 0.0, 0.925), [(0.085, 0), (0.08, 0.012), (0.03, 0.012), (0.0, 0.016)], "plastic", (0.05, 0.05, 0.05), sides=8, caps="")
        knob(p.round, x, -0.263, 0.80, 0.016, color=BLACK)
    kettle = (0.72, 0.74, 0.84)
    p.round.lathe((0.54, 0.0, 0.94), [(0.085, 0), (0.095, 0.03), (0.08, 0.12), (0.045, 0.15), (0.02, 0.165), (0.0, 0.17)], PAINT, kettle, sides=10, caps="")
    p.round.pipe([(0.61, 0.0, 0.99), (0.67, 0.0, 1.03), (0.70, 0.0, 1.07)], 0.012, PAINT, kettle, sides=5)
    p.round.pipe([(0.48, 0.0, 1.07), (0.50, 0.0, 1.145), (0.58, 0.0, 1.153), (0.60, 0.0, 1.07)], 0.008, "plastic", BLACK, sides=4, caps=False)
    return p.build(asset, worn(0.3, 0.45, grain=0.05, dust=0.02, edge=1.08), soft_age(0.0001, 0.0))


def trailer_table(asset):
    """Folding camp table: laminate top with a metal edge on crossed steel tube legs; a mug and
    a deck of cards left on it."""
    p = Piece("trailer_table")
    tube = (0.52, 0.53, 0.55)
    for y in (-0.21, 0.21):
        for a, b in ((-0.36, 0.36), (0.36, -0.36)):
            p.round.pipe([(a, y + (0.012 if a < 0 else -0.012), 0.012), (b, y + (0.012 if a < 0 else -0.012), 0.71)], 0.012, PAINT, tube, sides=6)
        p.round.cyl((0, y - 0.03, 0.36), (0, y + 0.03, 0.36), 0.008, "plastic", BLACK, sides=5)
    for x in (-0.36, 0.36):
        p.round.pipe([(x, -0.21, 0.012), (x, 0.21, 0.012)], 0.012, PAINT, tube, sides=6)
        p.round.pipe([(x, -0.21, 0.71), (x, 0.21, 0.71)], 0.01, PAINT, tube, sides=5)
    p.soft.span(-0.405, 0.405, -0.265, 0.265, 0.715, 0.74, "wood_furniture", WOOD_PALE)
    p.hard.span(-0.4055, 0.4055, -0.2655, 0.2655, 0.722, 0.735, PAINT, (0.62, 0.64, 0.70), skip="tb")
    p.round.lathe((0.20, 0.08, 0.74), [(0.034, 0), (0.038, 0.085), (0.033, 0.085), (0.03, 0.012), (0.0, 0.012)], PAINT, (0.80, 0.82, 0.88), sides=8, caps="")
    start = p.soft.mark()
    p.soft.span(-0.20, -0.135, -0.08, 0.01, 0.74, 0.758, PAINT, (0.60, 0.20, 0.20), skip="b")
    p.soft.move(start, rot("Z", 20, (-0.17, -0.03, 0)))
    return p.build(asset, worn(0.25, 0.4, edge=1.1), soft_age(0.25, 0.3))


def cabin_stove(asset):
    """Cast-iron wood stove on a stone hearth: cabriole feet, a door with an air wheel and a
    mica window, a cook top with a kettle, a flue pipe with joints and a damper."""
    p = Piece("cabin_stove")
    iron = (0.20, 0.20, 0.21)
    slab = p.group(bevel=0.015)
    slab.span(-0.41, 0.41, -0.385, 0.345, 0.0, 0.066, "concrete", (0.80, 0.78, 0.74), div=0.3)
    for x in (-0.22, 0.22):
        for y in (-0.21, 0.19):
            p.round.lathe((x, y, 0.066), [(0.02, 0), (0.028, 0.05), (0.045, 0.13)], "rust_metal", iron, sides=6, caps="")
    body = p.group(bevel=0.018)
    body.span(-0.30, 0.30, -0.28, 0.27, 0.19, 0.65, "rust_metal", iron, div=0.3)
    body.span(-0.34, 0.34, -0.315, 0.305, 0.65, 0.69, "rust_metal", mul(iron, grey(1.15)))
    body.span(-0.325, 0.325, -0.30, 0.29, 0.17, 0.20, "rust_metal", mul(iron, grey(0.9)))
    p.soft.span(-0.20, 0.20, -0.305, -0.28, 0.27, 0.59, "rust_metal", mul(iron, grey(1.25)), skip="k")
    p.hard.span(-0.125, 0.125, -0.309, -0.305, 0.40, 0.55, "plastic", (0.30, 0.16, 0.06), skip="k")
    for x in (-0.042, 0.042):
        p.hard.span(x - 0.004, x + 0.004, -0.313, -0.309, 0.40, 0.55, "rust_metal", iron, skip="k")
    p.round.lathe((0.0, -0.305, 0.33), [(0.045, 0), (0.045, 0.012), (0.012, 0.014), (0.012, 0.03), (0.0, 0.03)], "rust_metal", mul(iron, grey(1.4)),
                  sides=8, axis=(0, -1, 0), caps="")
    p.round.pipe([(0.215, -0.305, 0.47), (0.215, -0.35, 0.47), (0.215, -0.35, 0.37)], 0.011, PAINT, (0.60, 0.60, 0.62), sides=5)
    for x in (-0.16, 0.16):
        p.round.lathe((x, -0.10, 0.69), [(0.085, 0), (0.085, 0.004), (0.0, 0.004)], "rust_metal", mul(iron, grey(0.8)), sides=8, caps="")
    flue = (0.26, 0.26, 0.27)
    profile = [(0.095, 0.0), (0.083, 0.03)]
    for joint in (0.55, 1.10):
        profile += [(0.083, joint - 0.012), (0.09, joint - 0.01), (0.09, joint + 0.01), (0.083, joint + 0.012)]
    profile += [(0.083, 1.59)]
    p.round.lathe((0.0, 0.14, 0.69), profile, "rust_metal", flue, sides=10, caps="t")
    p.round.cyl((-0.11, 0.14, 1.0), (0.11, 0.14, 1.0), 0.007, PAINT, (0.6, 0.6, 0.6), sides=4)
    p.round.lathe((-0.115, 0.14, 1.0), [(0.0, 0), (0.03, 0.002), (0.03, 0.008), (0.0, 0.01)], PAINT, (0.6, 0.6, 0.6), sides=6, axis=(-1, 0, 0), caps="")
    kettle = (0.34, 0.36, 0.42)
    p.round.lathe((-0.16, -0.10, 0.694), [(0.075, 0), (0.09, 0.03), (0.078, 0.10), (0.04, 0.125), (0.016, 0.135), (0.0, 0.14)], PAINT, kettle, sides=10, caps="")
    p.round.pipe([(-0.10, -0.10, 0.74), (-0.04, -0.10, 0.78), (-0.02, -0.10, 0.81)], 0.011, PAINT, kettle, sides=5)
    p.round.pipe([(-0.215, -0.10, 0.80), (-0.20, -0.10, 0.87), (-0.12, -0.10, 0.87), (-0.105, -0.10, 0.80)], 0.007, "plastic", BLACK, sides=4, caps=False)
    # Split logs beside the stove on the hearth.
    for index, (x, y, turn) in enumerate(((0.345, -0.25, 80), (0.36, -0.12, 96), (0.35, -0.19, 88))):
        start = p.round.mark()
        p.round.lathe((x, y - 0.0, 0.066 + (0.05 if index < 2 else 0.135)), [(0.05, -0.16), (0.048, 0.16)], "logs", (0.9, 0.85, 0.78), sides=6,
                      axis=(1, 0, 0), colors=[(0.9, 0.85, 0.78)])
        p.round.move(start, rot("Z", turn, (x, y, 0)))

    def soot(point, normal, key, color):
        if key == "concrete":
            near = max(0.0, 1.0 - math.hypot(point.x, point.y + 0.33) / 0.3)
            return mix(color, mul(color, grey(0.45)), near)
        if key == "rust_metal":
            return mix(color, mul(color, (1.5, 0.9, 0.6)), max(0.0, vnoise(point.x * 8 + point.y * 6, point.z * 6, 4) - 0.6) * 1.2)
        return color
    return p.build(asset, worn(0.2, 0.3, grain=0.08, edge=1.3, extra=soot), soft_age(0.0001, 0.0, soot))


def desk(asset):
    """Steel office desk: laminate top with an edge band, a three-drawer pedestal, a modesty
    panel, tube legs with levelling feet; a telephone, a document tray and a pen mug on top."""
    p = Piece("desk")
    grey_paint = (0.62, 0.66, 0.74)
    p.soft.span(-0.675, 0.675, -0.315, 0.315, 0.715, 0.745, "wood_furniture", WOOD_PALE)
    p.hard.span(-0.6755, 0.6755, -0.3155, 0.3155, 0.72, 0.74, "plastic", (0.16, 0.16, 0.17), skip="tb")
    p.soft.span(0.24, 0.64, -0.285, 0.27, 0.10, 0.715, PAINT, grey_paint, skip="t", div=0.35)
    fronts(p.fine, [(0.25, 0.63, 0.50, 0.70), (0.25, 0.63, 0.31, 0.50), (0.25, 0.63, 0.11, 0.31)], -0.285, PAINT, mul(grey_paint, grey(1.08)), thickness=0.014)
    for z in (0.62, 0.42, 0.24):
        p.hard.span(0.37, 0.51, -0.3005, -0.299, z - 0.012, z + 0.012, "plastic", SHADOW, skip="k")
        p.hard.span(0.37, 0.51, -0.306, -0.299, z + 0.012, z + 0.018, METAL, CHROME, skip="k")
    p.hard.span(0.26, 0.62, -0.26, 0.25, 0.0, 0.10, "plastic", SHADOW, skip="bt")
    for y in (-0.27, 0.27):
        p.soft.span(-0.64, -0.60, y - 0.02, y + 0.02, 0.02, 0.715, PAINT, grey_paint, skip="tb")
        p.round.lathe((-0.62, y, 0.0), [(0.022, 0), (0.022, 0.012), (0.008, 0.02)], "plastic", BLACK, sides=6, caps="")
    p.hard.span(-0.635, -0.605, -0.25, 0.25, 0.08, 0.11, PAINT, grey_paint, skip="fk")
    p.hard.span(-0.60, 0.24, 0.24, 0.255, 0.28, 0.715, PAINT, mul(grey_paint, grey(0.92)), skip="tlr")
    p.hard.span(-0.60, 0.24, -0.285, 0.24, 0.66, 0.715, PAINT, mul(grey_paint, grey(0.8)), skip="tk")
    # Telephone.
    phone = (0.80, 0.78, 0.74)
    start_soft, start_round = p.soft.mark(), p.round.mark()
    p.soft.loft([[(-0.10, -0.10, 0.745), (0.10, -0.10, 0.745), (0.10, 0.09, 0.745), (-0.10, 0.09, 0.745)],
                 [(-0.095, -0.095, 0.775), (0.095, -0.095, 0.775), (0.095, 0.085, 0.82), (-0.095, 0.085, 0.82)]], PAINT, phone, caps="e")
    p.round.pillow((-0.06, 0.0, 0.83), (0.055, 0.21, 0.04), PAINT, mul(phone, grey(0.95)), r=0.018, seg=1)
    p.round.move(start_round, rot("X", -13, (-0.06, 0.0, 0.80)))
    p.hard.span(0.0, 0.075, -0.07, 0.03, 0.80, 0.802, "plastic", (0.2, 0.2, 0.2), skip="b")
    p.hard.move(len(p.hard.vertices) - 8, rot("X", -13, (0, -0.02, 0.795)))
    turn = shift(-0.42, 0.14, 0) @ rot("Z", 14)
    p.soft.move(start_soft, turn)
    p.round.move(start_round, turn)
    p.hard.move(len(p.hard.vertices) - 8, turn)
    # Document trays with paper.
    for level in range(2):
        z = 0.745 + level * 0.06
        p.fine.span(0.26, 0.52, -0.02, 0.28, z, z + 0.012, "plastic", (0.12, 0.12, 0.13))
        p.hard.span(0.27, 0.51, 0.0, 0.27, z + 0.012, z + 0.025 + 0.01 * level, PAINT, (0.95, 0.93, 0.86), skip="b")
        for x in (0.262, 0.518):
            p.hard.span(x - 0.004, x + 0.004, -0.02, 0.28, z, z + 0.06, "plastic", (0.12, 0.12, 0.13), skip="b")
    p.round.lathe((0.0, 0.20, 0.745), [(0.04, 0), (0.04, 0.10), (0.034, 0.10), (0.034, 0.03), (0.0, 0.03)], PAINT, (0.30, 0.36, 0.52), sides=8, caps="")
    for index, (dx, dy) in enumerate(((0.012, 0.0), (-0.01, 0.012), (0.0, -0.014))):
        p.round.cyl((0.0 + dx, 0.20 + dy, 0.78), (0.0 + dx * 3.2, 0.20 + dy * 3.2, 0.875), 0.0045, "plastic",
                    ((0.75, 0.2, 0.15), (0.15, 0.2, 0.6), (0.85, 0.75, 0.2))[index], sides=4)
    start = p.hard.mark()
    p.hard.span(-0.15, 0.06, -0.22, 0.08, 0.745, 0.748, PAINT, (0.95, 0.93, 0.86), skip="b")
    p.hard.move(start, rot("Z", -8, (-0.05, -0.07, 0)))

    def scratch(point, normal, key, color):
        if key == PAINT and abs(normal.z) < 0.3:
            return mul(color, grey(0.86 + 0.14 * vnoise(point.x * 7.0 + point.y * 5.0, point.z * 8.0, 15)))
        return color
    return p.build(asset, worn(0.3, 0.4, grain=0.05, edge=1.12, extra=scratch), soft_age(0.0001, 0.0))


MODELS = {
    "sofa": (("buildings/sofa",), sofa, 2200),
    "bed": (("buildings/bed",), bed, 2200),
    "table": (("buildings/table",), table, 1500),  # round 3: realpilot_env_furniture_fab.py replaces it
    "chair": (("buildings/chair",), chair, 1500),
    "kitchen": (("buildings/kitchen",), kitchen, 2200),
    "shelf": (("buildings/shelf",), shelf, 2200),
    "counter": (("buildings/counter",), counter, 1500),
    "cabinet": (("dev_cabinet",), cabinet, 1500),  # round 3: realpilot_env_furniture_fab.py replaces it
    "crate": (("dev_crate",), crate, 1500),
    "chest": (("dev_storage_box", "dev_storage_box_container"), chest, 1500),
    "stacked_boxes": (("buildings/stacked_boxes",), stacked_boxes, 1500),
    "trailer_bed": (("buildings/trailer_bed",), trailer_bed, 1800),
    "trailer_kitchen": (("buildings/trailer_kitchen",), trailer_kitchen, 1800),
    "trailer_table": (("buildings/trailer_table",), trailer_table, 1500),
    "cabin_stove": (("buildings/cabin_stove",), cabin_stove, 1800),
    "desk": (("buildings/desk",), desk, 1800),
}


if __name__ == "__main__":
    kit.run(MODELS, "furniture2")
