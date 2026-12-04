"""Step 2 furniture pass, part 2: shops and public rooms (branch art-real-furniture).

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture3.py
  (optional: -- --only cart,lockers)

Market, pharmacy, school, church, clinic and station pieces. See realpilot_env_furniture_kit.py
for the method and realpilot_env_common.py for the rules of a pilot piece.
"""

import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_furniture_kit as kit  # noqa: E402
from realpilot_env_furniture_kit import (BLACK, SHADOW, Piece, fronts, goods, grey, hsh, mix, mul, rot, shift,  # noqa: E402
                                         vnoise, worn)
from realpilot_env_furniture2 import AGED, CHIPPED, CHROME, IVORY, METAL, PAINT, STEEL, WOOD, WOOD_DARK, WOOD_PALE, counter_body, fabric_fade, soft_age  # noqa: E402

WHITE_STEEL = (0.84, 0.85, 0.86)


def scratched(seed=15, amount=0.14):
    def fn(point, normal, key, color):
        if key == PAINT and abs(normal.z) < 0.5:
            return mul(color, grey(1.0 - amount + amount * vnoise(point.x * 7.0 + point.y * 5.0, point.z * 8.0, seed)))
        return color
    return fn


def gondola(p, depth, height, levels, both, frame, deck, back_y=None, paint=PAINT):
    """Uprights, back panel and shelf decks of a shop rack (painted with the layer `paint`).
    Returns the deck heights."""
    y_back = depth / 2 if back_y is None else back_y
    half = 0.925 if both else 0.85
    for x in (-half + 0.02, half - 0.02):
        p.soft.span(x - 0.02, x + 0.02, (-0.03 if both else y_back - 0.06), (0.03 if both else y_back), 0.0, height, paint, frame, skip="b")
    panel_y = (-0.012, 0.012) if both else (y_back - 0.03, y_back - 0.012)
    p.hard.span(-half + 0.04, half - 0.04, panel_y[0], panel_y[1], 0.12, height - 0.02, paint, mul(frame, grey(0.94)), div=0.45)
    zs = [0.14 + (height - 0.36) * i / (levels - 1) for i in range(levels)]
    for index, z in enumerate(zs):
        reach = depth / 2 * (1.0 if index == 0 else 0.86)
        y0 = -reach if both else y_back - 0.03 - reach * 2 + 0.03
        y1 = reach if both else y_back - 0.03
        p.soft.span(-half + 0.04, half - 0.04, y0, y1, z - 0.025, z, paint, deck, tones={"b": 0.7})
        for y, facing in ((y0 - 0.002, -1),) + (((y1 + 0.002, 1),) if both else ()):
            p.hard.quad([(-half + 0.045, y, z - 0.027), (half - 0.045, y, z - 0.027), (half - 0.045, y, z + 0.008), (-half + 0.045, y, z + 0.008)],
                        "plastic", (0.80, 0.16, 0.14) if index % 2 else (0.92, 0.90, 0.84), (0, facing, 0))
    p.hard.span(-half + 0.03, half - 0.03, (-depth / 2 + 0.03 if both else y_back - depth + 0.06), (depth / 2 - 0.03 if both else y_back), 0.0, 0.115,
                paint, mul(frame, grey(0.7)), skip="b")
    return zs


def market_shelf(asset):
    """Double-sided supermarket gondola: looted shelves with the last boxes, tins and bottles,
    red and white price rails."""
    p = Piece("market_shelf")
    zs = gondola(p, 0.78, 1.43, 4, True, WHITE_STEEL, (0.90, 0.90, 0.92), paint=CHIPPED)
    for side in (0, 1):
        marks = (p.hard.mark(), p.round.mark())
        for index, z in enumerate(zs):
            reach = 0.39 * (1.0 if index == 0 else 0.86)
            kind = ("box", "bottle", "tin", "box")[(index + side) % 4]
            goods(p.hard, p.round, -0.86, 0.86, -reach + 0.01, z, reach - 0.06, kind, 31 + index * 7 + side * 50,
                  fill=(0.55, 0.4, 0.5, 0.3)[index], height=0.24 if kind == "bottle" else 0.2)
        if side:
            p.hard.move(marks[0], rot("Z", 180))
            p.round.move(marks[1], rot("Z", 180))
    return p.build(asset, worn(0.25, 0.4, grain=0.05, dust=0.05, edge=1.08, extra=scratched()), soft_age(0.0001, 0.0))


def wall_display(asset):
    """Wall display rack: white uprights and back panel, timber-edged decks, a few leftovers."""
    p = Piece("wall_display")
    zs = gondola(p, 0.50, 1.77, 4, False, WHITE_STEEL, WOOD_PALE)
    for index, z in enumerate(zs[:3]):
        goods(p.hard, p.round, -0.78, 0.78, -0.21, z, 0.26, ("box", "jar", "box")[index], 71 + index * 5, fill=(0.3, 0.22, 0.15)[index], height=0.2)
    # Header board.
    p.soft.span(-0.85, 0.85, 0.19, 0.25, 1.62, 1.77, PAINT, (0.30, 0.42, 0.60))
    return p.build(asset, worn(0.25, 0.4, grain=0.05, dust=0.06, edge=1.08, extra=scratched(3)), soft_age(0.0001, 0.0))


def medicine_shelf(asset):
    """Pharmacy wall shelf: five white decks of small packs and bottles, mostly emptied, under a
    green header with a white cross."""
    p = Piece("medicine_shelf")
    zs = gondola(p, 0.50, 1.77, 5, False, WHITE_STEEL, WHITE_STEEL, paint=CHIPPED)
    for index, z in enumerate(zs):
        goods(p.hard, p.round, -0.78, 0.78, -0.20, z, 0.20, ("pack", "bottle", "pack", "jar", "pack")[index], 11 + index * 9,
              fill=(0.5, 0.45, 0.6, 0.4, 0.3)[index], height=(0.11, 0.15, 0.10, 0.16, 0.10)[index])
    p.soft.span(-0.85, 0.85, 0.17, 0.25, 1.60, 1.77, PAINT, (0.20, 0.52, 0.34))
    for w, h in ((0.035, 0.11), (0.11, 0.035)):
        p.hard.span(-w / 2, w / 2, 0.165, 0.17, 1.685 - h / 2, 1.685 + h / 2, PAINT, (1.0, 1.0, 1.0), skip="k")
    return p.build(asset, worn(0.25, 0.4, grain=0.05, dust=0.06, edge=1.08, extra=scratched(7)), soft_age(0.0001, 0.0))


def pharmacy_counter(asset):
    """Pharmacy counter: white laminate with a green band, a pill counting tray, paper bags and
    a spilled bottle."""
    p = Piece("pharmacy_counter")
    counter_body(p, (CHIPPED, mul(IVORY, grey(0.9))), (CHIPPED, IVORY), top=(0.92, 0.94, 0.98), panels=4)
    p.hard.span(-0.826, 0.826, -0.3105, -0.31, 0.68, 0.76, PAINT, (0.20, 0.52, 0.34), skip="k")
    p.fine.span(-0.60, -0.36, -0.14, 0.04, 0.85, 0.862, PAINT, (0.30, 0.44, 0.62))
    for index in range(7):
        p.round.lathe((-0.56 + 0.028 * index, -0.07 + 0.03 * hsh(index, 2, 4), 0.862), [(0.008, 0), (0.008, 0.006), (0.0, 0.007)], PAINT,
                      (1.0, 1.0, 1.0), sides=5, caps="")
    for index, (x, y, turn) in enumerate(((0.10, 0.05, 12), (0.30, -0.08, -20))):
        start = p.round.mark()
        p.round.pillow((x, y, 0.868), (0.20, 0.13, 0.035), "fabric", (0.86, 0.80, 0.66), r=0.012, seg=1, skip="b")
        p.round.move(start, rot("Z", turn, (x, y, 0)))
    p.round.lathe((0.58, 0.02, 0.874), [(0.024, -0.05), (0.024, 0.02), (0.012, 0.035), (0.012, 0.05)], PAINT, (0.62, 0.40, 0.20), sides=7,
                  axis=(1, 0.4, 0), caps="bt", colors=[(0.62, 0.40, 0.20), (0.62, 0.40, 0.20), (0.95, 0.95, 0.95)])
    return p.build(asset, worn(0.3, 0.45, grain=0.05, edge=1.1, extra=scratched(9)), soft_age(0.0001, 0.0))


def checkout(asset):
    """Supermarket checkout: grey laminate body with a rubber belt between steel rails, a
    scanner window, a till with a small screen on a pole, a card reader and a bag hook."""
    p = Piece("checkout")
    body = (0.60, 0.64, 0.72)
    counter_body(p, (CHIPPED, mul(body, grey(0.85))), (CHIPPED, body), top=mul(STEEL, grey(0.95)), panels=2)
    p.hard.span(-0.84, 0.10, -0.26, 0.26, 0.85, 0.858, "plastic", (0.07, 0.07, 0.075), skip="b", div=0.2)
    for y in (-0.275, 0.275):
        p.soft.span(-0.86, 0.12, y - 0.017, y + 0.017, 0.85, 0.885, METAL, STEEL, skip="b")
    p.round.cyl((-0.845, -0.26, 0.852), (-0.845, 0.26, 0.852), 0.022, "plastic", (0.07, 0.07, 0.075), sides=6)
    p.hard.span(0.14, 0.42, -0.14, 0.14, 0.85, 0.853, "plastic", (0.10, 0.14, 0.16), skip="b")
    till = (0.20, 0.21, 0.23)
    p.soft.span(0.48, 0.80, -0.20, 0.20, 0.85, 0.95, PAINT, till, skip="b")
    p.soft.loft([[(0.50, -0.18, 0.95), (0.78, -0.18, 0.95), (0.78, 0.02, 0.95), (0.50, 0.02, 0.95)],
                 [(0.50, -0.18, 0.965), (0.78, -0.18, 0.965), (0.78, 0.02, 1.02), (0.50, 0.02, 1.02)]], PAINT, mul(till, grey(1.4)), caps="e")
    p.round.cyl((0.64, 0.12, 0.95), (0.64, 0.12, 1.05), 0.014, PAINT, till, sides=6, caps="")
    start = p.soft.mark()
    p.soft.span(0.51, 0.77, 0.10, 0.13, 0.99, 1.155, PAINT, till)
    p.hard.span(0.525, 0.755, 0.098, 0.10, 1.005, 1.14, "plastic", (0.10, 0.16, 0.20), skip="k")
    p.soft.move(start, rot("X", 12, (0.64, 0.12, 1.07)))
    p.hard.move(len(p.hard.vertices) - 8, rot("X", 12, (0.64, 0.12, 1.07)))
    p.soft.span(0.20, 0.28, -0.33, -0.25, 0.86, 0.90, "plastic", (0.12, 0.12, 0.13))
    p.round.pipe([(-0.5, -0.352, 0.70), (-0.5, -0.39, 0.70), (-0.5, -0.39, 0.74)], 0.006, METAL, CHROME, sides=4)
    return p.build(asset, worn(0.3, 0.45, grain=0.05, edge=1.1, extra=scratched(11)), soft_age(0.0001, 0.0))


def cart(asset):
    """Wire shopping trolley: tapered basket of rings and uprights, tube chassis, four castors,
    a red handle bar and a folded child seat."""
    p = Piece("cart")
    wire = (0.62, 0.63, 0.66)

    def ring(z, t):
        back, front = 0.275 - 0.04 * (1 - t), 0.20 + 0.03 * t
        y0, y1 = -0.40 + 0.06 * (1 - t), 0.44 + 0.03 * t
        return [(-front, y0, z), (front, y0, z), (back, y1, z + 0.02 * t), (-back, y1, z + 0.02 * t)]
    levels = [(0.40, 0.0), (0.53, 0.33), (0.66, 0.66), (0.80, 1.0)]
    for z, t in levels:
        p.round.pipe(ring(z, t), 0.0055 if t < 1.0 else 0.009, PAINT, wire, sides=4, closed=True)
    low, high = ring(0.40, 0.0), ring(0.80, 1.0)
    for edge in range(4):
        a0, b0 = low[edge], low[(edge + 1) % 4]
        a1, b1 = high[edge], high[(edge + 1) % 4]
        count = 9 if edge % 2 else 6
        for k in range(1, count):
            t = k / count
            start = [a0[i] + (b0[i] - a0[i]) * t for i in range(3)]
            end = [a1[i] + (b1[i] - a1[i]) * t for i in range(3)]
            p.round.cyl(start, end, 0.004, PAINT, wire, sides=3, caps="")
    for k in range(1, 6):
        t = k / 6
        p.round.cyl([low[0][i] + (low[1][i] - low[0][i]) * t for i in range(3)], [low[3][i] + (low[2][i] - low[3][i]) * t for i in range(3)],
                    0.004, PAINT, wire, sides=3, caps="")
    for k in range(1, 5):
        t = k / 5
        p.round.cyl([low[0][i] + (low[3][i] - low[0][i]) * t for i in range(3)], [low[1][i] + (low[2][i] - low[1][i]) * t for i in range(3)],
                    0.004, PAINT, wire, sides=3, caps="")
    # Chassis and castors.
    for side in (-1, 1):
        p.round.pipe([(side * 0.19, -0.36, 0.20), (side * 0.25, 0.36, 0.20), (side * 0.26, 0.47, 0.50), (side * 0.275, 0.47, 0.83)], 0.012, PAINT, wire, sides=5)
        p.round.pipe([(side * 0.19, -0.33, 0.20), (side * 0.21, -0.33, 0.40)], 0.008, PAINT, wire, sides=4, caps=False)
        for y in (-0.33, 0.34):
            x = side * (0.19 if y < 0 else 0.25)
            p.round.cyl((x - 0.016, y, 0.058), (x + 0.016, y, 0.058), 0.052, "plastic", (0.10, 0.10, 0.10), sides=8)
            p.hard.span(x - 0.022, x + 0.022, y - 0.006, y + 0.03, 0.06, 0.195, PAINT, (0.42, 0.43, 0.45), skip="b")
    p.round.pipe([(-0.19, -0.36, 0.20), (0.19, -0.36, 0.20)], 0.010, PAINT, wire, sides=4, caps=False)
    p.round.pipe([(-0.25, 0.36, 0.20), (0.25, 0.36, 0.20)], 0.010, PAINT, wire, sides=4, caps=False)
    p.round.cyl((-0.29, 0.49, 0.87), (0.29, 0.49, 0.87), 0.017, PAINT, (0.78, 0.16, 0.13), sides=6)
    for side in (-1, 1):
        p.round.pipe([(side * 0.275, 0.47, 0.83), (side * 0.275, 0.49, 0.87)], 0.012, PAINT, wire, sides=4)
    start = p.soft.mark()
    p.soft.span(-0.20, 0.20, 0.41, 0.425, 0.56, 0.78, PAINT, (0.78, 0.16, 0.13))
    p.soft.move(start, rot("X", 9, (0, 0.42, 0.56)))
    # Something left in the basket.
    start = p.soft.mark()
    p.soft.span(-0.10, 0.08, -0.20, 0.02, 0.405, 0.50, "fabric", (0.80, 0.62, 0.42), skip="b")
    p.soft.move(start, rot("Z", 18, (0, -0.1, 0)))
    return p.build(asset, soft_age(0.12, 0.35), soft_age(0.12, 0.35), ao=0.5)


def display_case(asset):
    """Glass display counter with the front pane smashed out: timber base with framed panels,
    chrome posts and rails, a dusty top pane, a few trays and jars left inside."""
    p = Piece("display_case")
    key = "wood_furniture"
    p.hard.span(-0.66, 0.66, -0.25, 0.26, 0.0, 0.08, "plastic", SHADOW, skip="bt")
    p.soft.span(-0.70, 0.70, -0.295, 0.30, 0.08, 0.60, key, WOOD_DARK, skip="b", div=0.4)
    rects = [(-0.69 + 0.46 * i, -0.69 + 0.46 * (i + 1), 0.11, 0.57) for i in range(3)]
    fronts(p.fine, rects, -0.295, key, WOOD, thickness=0.014, gap=0.012)
    for x0, x1, z0, z1 in rects:
        p.fine.span(x0 + 0.06, x1 - 0.06, -0.314, -0.309, z0 + 0.06, z1 - 0.06, key, mul(WOOD, grey(0.9)), skip="k")
    p.soft.span(-0.71, 0.71, -0.31, 0.31, 0.60, 0.635, PAINT, (0.30, 0.31, 0.34))
    p.hard.span(-0.68, 0.68, -0.28, 0.28, 0.635, 0.64, "fabric", (0.36, 0.14, 0.16), skip="b")
    for x in (-0.695, 0.0, 0.695):
        for y in (-0.295, 0.295):
            if x == 0.0 and y < 0:
                continue
            p.hard.span(x - 0.011, x + 0.011, y - 0.011, y + 0.011, 0.635, 0.90, METAL, CHROME, skip="bt")
    p.soft.span(-0.71, 0.71, -0.31, 0.31, 0.90, 0.924, METAL, CHROME, skip="b")
    glass = (0.30, 0.38, 0.42)
    p.hard.span(-0.685, 0.685, -0.285, 0.285, 0.9245, 0.925, PAINT, glass, skip="b", div=0.25)
    p.hard.span(-0.685, 0.685, 0.284, 0.286, 0.64, 0.90, PAINT, mul(glass, grey(0.8)), skip="tb")
    for x in (-0.686, 0.686):
        p.hard.span(x - 0.001, x + 0.001, -0.285, 0.285, 0.64, 0.90, PAINT, mul(glass, grey(0.9)), skip="tb", div=0.2)
    # Jagged remains of the front pane in the right bay.
    shard = [(0.01, 0.64), (0.69, 0.64), (0.69, 0.90), (0.52, 0.90), (0.44, 0.78), (0.33, 0.83), (0.24, 0.70), (0.12, 0.74)]
    for facing in (-1, 1):
        p.hard.quad([(x, -0.285, z) for x, z in shard], PAINT, glass, (0, facing, 0))
    p.fine.span(-0.60, -0.20, -0.20, 0.10, 0.64, 0.66, PAINT, (0.16, 0.16, 0.18))
    goods(p.hard, p.round, -0.58, -0.22, -0.16, 0.66, 0.2, "jar", 44, fill=0.6, height=0.14)
    goods(p.hard, p.round, 0.08, 0.60, -0.10, 0.64, 0.2, "pack", 45, fill=0.45, height=0.07)

    def dust(point, normal, key, color):
        if key == "plastic" and normal.z > 0.9 and point.z > 0.9:
            return mix(color, (0.62, 0.62, 0.58), 0.25 + 0.5 * vnoise(point.x * 5.0, point.y * 7.0, 3))
        return color
    return p.build(asset, worn(0.3, 0.45, edge=1.12, extra=dust), soft_age(0.0001, 0.0))


def school_desk(asset):
    """Korean school desk and chair: grey-green tube frames, a plywood top over a steel book
    box, a moulded plywood seat and back; a notebook and a pencil case on the desk."""
    p = Piece("school_desk")
    frame = (0.42, 0.52, 0.50)
    ply = (0.98, 0.90, 0.74)
    for x in (-0.30, 0.30):
        p.round.pipe([(x, -0.26, 0.012), (x, 0.26, 0.012)], 0.013, PAINT, frame, sides=5)
        p.round.pipe([(x, -0.20, 0.012), (x, -0.22, 0.70)], 0.013, PAINT, frame, sides=6, caps=False)
        p.round.pipe([(x, 0.22, 0.012), (x, 0.22, 0.70)], 0.013, PAINT, frame, sides=6, caps=False)
    p.round.pipe([(-0.30, 0.22, 0.20), (0.30, 0.22, 0.20)], 0.010, PAINT, frame, sides=4, caps=False)
    p.soft.span(-0.39, 0.39, -0.315, 0.315, 0.70, 0.725, "wood_furniture", ply)
    p.hard.span(-0.32, 0.32, -0.27, 0.25, 0.57, 0.70, PAINT, mul(frame, grey(0.9)), skip="tf")
    p.hard.span(-0.31, 0.31, -0.27, -0.269, 0.58, 0.69, "plastic", SHADOW, skip="k")
    p.round.pipe([(0.39, 0.0, 0.69), (0.42, 0.0, 0.66), (0.42, 0.0, 0.62)], 0.005, METAL, CHROME, sides=4)
    start = p.fine.mark()
    p.fine.span(-0.22, -0.02, -0.16, 0.10, 0.725, 0.737, PAINT, (0.30, 0.42, 0.62))
    p.fine.move(start, rot("Z", 8, (-0.12, -0.03, 0)))
    p.round.pillow((0.17, 0.03, 0.745), (0.20, 0.07, 0.04), "fabric", (0.70, 0.30, 0.34), r=0.018, seg=1)
    # Chair, facing the desk (+Y).
    for x in (-0.16, 0.16):
        p.round.pipe([(x, -0.42, 0.0), (x, -0.44, 0.40), (x, -0.70, 0.415), (x, -0.735, 0.78)], 0.011, PAINT, frame, sides=5)
        p.round.pipe([(x, -0.71, 0.0), (x, -0.70, 0.41)], 0.011, PAINT, frame, sides=5)
        p.round.pipe([(x, -0.43, 0.14), (x, -0.705, 0.14)], 0.008, PAINT, frame, sides=4, caps=False)

    def dish(n, q):
        q.z += 0.012 * n.x * n.x + (0.014 * n.y * n.y if n.y < 0 else 0.0)
        return q
    p.round.pillow((0, -0.565, 0.43), (0.40, 0.36, 0.022), "wood_furniture", ply, r=0.01, seg=1, div=(2, 2, 0), fn=dish)

    def curve(n, q):
        q.y -= 0.02 * (1 - n.x * n.x)
        return q
    start = p.round.mark()
    p.round.pillow((0, -0.735, 0.66), (0.40, 0.02, 0.22), "wood_furniture", ply, r=0.009, seg=1, div=(2, 0, 0), fn=curve)
    p.round.move(start, rot("X", -6, (0, -0.735, 0.55)))

    def scribble(point, normal, key, color):
        if key == "wood_furniture" and normal.z > 0.9 and point.z > 0.7:
            return mul(color, grey(0.86 + 0.14 * vnoise(point.x * 9.0, point.y * 9.0, 2)))
        return color
    return p.build(asset, worn(0.2, 0.4, edge=1.12, extra=scribble), soft_age(0.15, 0.3))


def board(asset):
    """Green chalkboard on a timber stand: aluminium frame, chalk tray with an eraser, half
    wiped chalk lines, splayed feet."""
    p = Piece("board")
    key = "wood_furniture"
    for x in (-0.86, 0.86):
        p.soft.span(x - 0.03, x + 0.03, -0.02, 0.04, 0.05, 1.93, key, WOOD_DARK)
        p.soft.span(x - 0.045, x + 0.045, -0.21, 0.135, 0.0, 0.06, key, WOOD_DARK)
        start = p.soft.mark()
        p.soft.span(x - 0.02, x + 0.02, -0.19, -0.15, 0.03, 0.38, key, WOOD_DARK, skip="b")
        p.soft.move(start, rot("X", -24, (x, -0.17, 0.04)))
    p.soft.span(-0.84, 0.84, -0.01, 0.03, 0.30, 0.36, key, WOOD_DARK, skip="lr")
    p.soft.span(-1.01, 1.01, -0.05, -0.012, 0.96, 1.96, PAINT, (0.66, 0.68, 0.74))
    slate = p.hard
    slate.span(-0.97, 0.97, -0.054, -0.05, 1.00, 1.92, "concrete", (0.20, 0.36, 0.28), skip="k", div=0.25)
    p.soft.span(-0.98, 0.98, -0.13, -0.05, 0.955, 0.985, PAINT, (0.66, 0.68, 0.74))
    p.soft.span(-0.97, 0.97, -0.134, -0.125, 0.955, 1.0, PAINT, (0.66, 0.68, 0.74), skip="b")
    p.round.pillow((0.55, -0.09, 1.003), (0.13, 0.05, 0.035), "fabric", (0.24, 0.26, 0.40), r=0.01, seg=1, skip="b")
    for index, x in enumerate((-0.30, -0.22, 0.10)):
        p.round.cyl((x, -0.10 + 0.01 * index, 0.992), (x + 0.07, -0.085 + 0.01 * index, 0.992), 0.006, PAINT,
                    ((1, 1, 1), (0.95, 0.85, 0.4), (1, 1, 1))[index], sides=4)
    chalk = (0.80, 0.84, 0.80)
    for index, (x, z, width) in enumerate(((-0.80, 1.78, 0.62), (-0.80, 1.66, 0.84), (-0.80, 1.54, 0.50), (-0.80, 1.42, 0.70), (0.30, 1.70, 0.40))):
        pieces = 4
        for k in range(pieces):
            if hsh(index, k, 5) > 0.8:
                continue
            x0 = x + width * k / pieces
            wobble = 0.01 * (hsh(index, k, 6) - 0.5)
            slate.quad([(x0, -0.0545, z + wobble), (x0 + width / pieces * 0.9, -0.0545, z + wobble), (x0 + width / pieces * 0.9, -0.0545, z + 0.02 + wobble),
                        (x0, -0.0545, z + 0.02 + wobble)], PAINT, mix((0.20, 0.36, 0.28), chalk, 0.5 + 0.4 * hsh(index, k, 7)), (0, -1, 0))

    def wiped(point, normal, key, color):
        if key == "concrete":
            smear = vnoise(point.x * 2.2 + 4, point.z * 3.0, 12)
            return mix(color, (0.42, 0.52, 0.46), max(0.0, smear - 0.45) * 1.1)
        return color
    return p.build(asset, worn(0.25, 0.4, edge=1.12, extra=wiped), soft_age(0.0001, 0.0))


def lockers(asset):
    """Three steel lockers: louvred doors with recessed handles and name cards, one door ajar,
    one padlocked, a dented kick plinth and a carton on top."""
    p = Piece("lockers")
    paint = (0.25, 0.29, 0.35)  # round 3: darker, the chipped paint layer is brighter than plaster was
    p.hard.span(-0.66, 0.66, -0.21, 0.23, 0.0, 0.09, CHIPPED, mul(paint, grey(0.55)), skip="bt")
    p.soft.span(-0.68, 0.68, -0.25, 0.245, 0.09, 1.72, CHIPPED, mul(paint, grey(0.9)), skip="b", div=0.45)
    p.hard.span(-0.66, 0.66, -0.2505, -0.25, 0.11, 1.70, "plastic", SHADOW, skip="k")
    for index, x in enumerate((-0.445, 0.0, 0.445)):
        marks = (p.fine.mark(), p.hard.mark(), p.round.mark())
        tone = mul(paint, grey((1.0, 0.94, 1.04)[index]))
        p.fine.span(x - 0.215, x + 0.215, -0.268, -0.25, 0.115, 1.695, CHIPPED, tone, skip="k", div=0.4)
        for k in range(4):
            for z in (1.50 + 0.035 * k, 0.26 + 0.035 * k):
                p.hard.quad([(x - 0.12, -0.2685, z), (x + 0.12, -0.2685, z), (x + 0.12, -0.2685, z + 0.016), (x - 0.12, -0.2685, z + 0.016)],
                            "plastic", SHADOW, (0, -1, 0))
                p.hard.quad([(x - 0.12, -0.2685, z + 0.016), (x + 0.12, -0.2685, z + 0.016), (x + 0.12, -0.276, z + 0.022), (x - 0.12, -0.276, z + 0.022)],
                            CHIPPED, mul(tone, grey(1.1)), (0, -0.6, 1))
        p.hard.span(x + 0.12, x + 0.18, -0.2685, -0.268, 0.86, 1.00, "plastic", SHADOW, skip="k")
        p.hard.span(x + 0.135, x + 0.165, -0.276, -0.268, 0.90, 0.96, METAL, CHROME, skip="k")
        p.hard.span(x - 0.07, x + 0.07, -0.2695, -0.268, 1.36, 1.41, CHIPPED, (0.95, 0.93, 0.86), skip="k")
        if index == 1:
            p.round.pipe([(x + 0.14, -0.28, 0.90), (x + 0.14, -0.30, 0.87), (x + 0.16, -0.30, 0.87), (x + 0.16, -0.28, 0.90)], 0.004, METAL, CHROME, sides=4)
            p.fine.span(x + 0.13, x + 0.17, -0.315, -0.29, 0.825, 0.872, CHIPPED, (0.72, 0.60, 0.26))
        if index == 2:
            turn = rot("Z", -9, (x - 0.215, -0.25, 0))
            p.fine.move(marks[0], turn)
            p.hard.move(marks[1], turn)
            p.round.move(marks[2], turn)
    kit.carton(p.soft, 0.30, 0.0, 1.72, (0.44, 0.34, 0.10), -6, 0.95, hard=p.hard)

    def dents(point, normal, key, color):
        if key == CHIPPED and normal.y < -0.5:
            scratch = vnoise(point.x * 6.0 + 2, point.z * 11.0, 17)
            color = mul(color, grey(0.88 + 0.14 * scratch))
            rust = max(0.0, vnoise(point.x * 4.0, point.z * 3.0, 4) - 0.62) * max(0.0, 1.0 - point.z / 0.8)
            color = mix(color, mul(color, (0.9, 0.55, 0.35)), rust * 4.0)
        return color
    return p.build(asset, worn(0.3, 0.45, grain=0.04, edge=1.12, extra=dents), soft_age(0.0001, 0.0))


def pew(asset):
    """Church pew: shaped end panels, a seat board with a rolled front, a raked plank back with
    a cap rail, a book rack behind and a hymn book left on the seat."""
    p = Piece("pew")
    key = "wood_furniture"
    profile = [(-0.26, 0.0), (0.38, 0.0), (0.38, 0.835), (0.30, 0.835), (0.20, 0.60), (0.02, 0.60), (-0.05, 0.56), (-0.26, 0.50)]
    for x in (-1.07, 1.01):
        p.soft.loft([[(x, y, z) for y, z in profile], [(x + 0.06, y, z) for y, z in profile]], key, WOOD_DARK, flip=True)
    p.soft.span(-1.01, 1.01, -0.22, 0.20, 0.40, 0.44, key, WOOD, skip="lr")
    p.round.cyl((-1.01, -0.215, 0.42), (1.01, -0.215, 0.42), 0.02, key, WOOD, sides=6, caps="")
    start = p.soft.mark()
    for index in range(3):
        z = 0.47 + index * 0.115
        p.soft.span(-1.01, 1.01, 0.245, 0.27, z, z + 0.11, key, mul(WOOD, grey(1.0 - 0.05 * index)), skip="lr")
    p.soft.move(start, rot("X", -11, (0, 0.26, 0.44)))
    p.soft.span(-1.01, 1.01, 0.275, 0.345, 0.80, 0.835, key, WOOD_DARK, skip="lr")
    p.soft.span(-1.01, 1.01, 0.18, 0.21, 0.08, 0.40, key, mul(WOOD_DARK, grey(0.9)), skip="lr")
    p.soft.span(-0.90, 0.90, 0.345, 0.38, 0.50, 0.53, key, WOOD_DARK)
    p.hard.span(-0.90, 0.90, 0.372, 0.38, 0.53, 0.60, key, WOOD_DARK, skip="b")
    start = p.fine.mark()
    p.fine.span(0.30, 0.44, -0.10, 0.10, 0.44, 0.475, "fabric", (0.36, 0.12, 0.12))
    p.fine.span(0.305, 0.435, -0.095, 0.101, 0.445, 0.47, PAINT, (0.95, 0.92, 0.80), skip="tbf")
    p.fine.move(start, rot("Z", 24, (0.37, 0, 0)))
    for x in (-0.5, 0.5):
        p.hard.span(x - 0.03, x + 0.03, -0.20, 0.19, 0.0, 0.40, key, mul(WOOD_DARK, grey(0.85)), skip="tb")
    return p.build(asset, worn(0.25, 0.45, edge=1.16), soft_age(0.0001, 0.0))


def altar(asset):
    """Altar: stone step, panelled timber table with a cross on the front, a thick top, a white
    runner hanging over the front edge, an open book and two brass candlesticks."""
    p = Piece("altar")
    key = "wood_furniture"
    slab = p.group(bevel=0.015)
    slab.span(-0.81, 0.81, -0.383, 0.38, 0.0, 0.16, "concrete", (0.86, 0.84, 0.80), div=0.4)
    p.soft.span(-0.67, 0.67, -0.265, 0.285, 0.16, 0.83, key, WOOD_DARK, skip="bt", div=0.4)
    rects = [(-0.66, -0.25, 0.20, 0.79), (0.25, 0.66, 0.20, 0.79)]
    fronts(p.fine, rects, -0.265, key, WOOD, thickness=0.016, gap=0.0)
    for x0, x1, z0, z1 in rects:
        p.fine.span(x0 + 0.07, x1 - 0.07, -0.288, -0.281, z0 + 0.07, z1 - 0.07, key, mul(WOOD, grey(0.88)), skip="k")
    p.soft.span(-0.88, 0.88, -0.36, 0.36, 0.83, 0.975, key, WOOD)

    def runner(u, v):
        x = -0.31 + 0.62 * u
        if v < 0.6:
            y, z = 0.34 - 0.70 * v / 0.6, 0.979
        else:
            t = (v - 0.6) / 0.4
            y, z = -0.365 - 0.006 * math.sin(u * 20.0) * t, 0.979 - 0.52 * t
        return (x, y, z)
    p.round.sheet(runner, 6, 10, "fabric", lambda u, v: (0.60, 0.50, 0.22) if (v > 0.9 or abs(u - 0.5) > 0.42) else (0.95, 0.93, 0.88), flip=True)
    for w, h, z in ((0.03, 0.20, 0.66), (0.13, 0.03, 0.69)):
        p.fine.span(-w / 2, w / 2, -0.374, -0.368, z - h / 2, z + h / 2, PAINT, (0.70, 0.58, 0.24), skip="k")
    brass = (0.76, 0.62, 0.28)
    for x in (-0.66, 0.66):
        p.round.lathe((x, 0.12, 0.975), [(0.05, 0), (0.05, 0.01), (0.015, 0.03), (0.02, 0.07), (0.012, 0.09), (0.03, 0.105), (0.03, 0.11)], PAINT, brass, sides=8, caps="t")
        p.round.lathe((x, 0.12, 1.085), [(0.012, 0), (0.012, 0.10)], PAINT, (0.98, 0.96, 0.88), sides=6, caps="t")
    for side in (-1, 1):
        start = p.fine.mark()
        p.fine.span(0.0, side * 0.15, -0.10, 0.12, 0.981, 1.0, PAINT, (0.95, 0.92, 0.82), skip="b")
        p.fine.move(start, rot("Y", side * -6, (0, 0, 0.981)))
    return p.build(asset, worn(0.3, 0.45, edge=1.14), soft_age(0.0001, 0.0, fabric_fade(4, 1.0)))


def clinic_bed(asset):
    """Hospital bed on castors: white tube head and foot frames with bars, a side rail, a
    vinyl mattress with a rumpled sheet, a folded blanket at the foot, a flat pillow and a
    chart hanging on the foot frame."""
    p = Piece("clinic_bed")
    white = (0.90, 0.92, 0.96)
    for y, top in ((0.955, 0.895), (-0.95, 0.60)):
        p.round.pipe([(-0.455, y, 0.10), (-0.455, y, top - 0.06), (-0.40, y, top), (0.40, y, top), (0.455, y, top - 0.06), (0.455, y, 0.10)], 0.016, PAINT, white, sides=6)
        p.round.pipe([(-0.455, y, 0.34), (0.455, y, 0.34)], 0.012, PAINT, white, sides=5, caps=False)
        for x in (-0.27, -0.09, 0.09, 0.27):
            p.round.cyl((x, y, 0.34), (x, y, top), 0.008, PAINT, white, sides=4, caps="")
        for x in (-0.455, 0.455):
            p.round.cyl((x - 0.014, y, 0.05), (x + 0.014, y, 0.05), 0.05, "rubber", (1.0, 1.0, 1.0), sides=8)
            p.hard.span(x - 0.02, x + 0.02, y - 0.01, y + 0.03, 0.05, 0.11, METAL, CHROME, skip="b")
    p.soft.span(-0.45, 0.45, -0.94, 0.945, 0.30, 0.35, PAINT, mul(white, grey(0.75)), div=0.5)
    p.round.pillow((0, 0.0, 0.425), (0.86, 1.84, 0.15), "leather", (0.30, 0.46, 0.50), r=0.04, seg=(1, 1, 2), div=(1, 2, 0), skip="b")

    def sheet(u, v):
        x = -0.44 + 0.88 * u
        y = -0.50 + 1.30 * v
        z = 0.522 + 0.010 * math.sin(u * 9.0 + v * 6.0) + 0.008 * math.sin(v * 21.0 + u * 3.0)
        edge = min(u, 1 - u)
        if edge < 0.07:
            z -= 0.09 * (1 - edge / 0.07)
        return (x, y, z)
    p.round.sheet(sheet, 10, 10, "fabric", (0.90, 0.90, 0.88))
    p.round.pillow((0.0, -0.70, 0.54), (0.80, 0.34, 0.09), "fabric", (0.62, 0.74, 0.84), r=0.035, seg=(1, 1, 2), div=(1, 0, 0), skip="b")

    def head(n, q):
        if n.z > 0:
            q.z -= 0.02 * (1 - n.x * n.x) * (1 - n.y * n.y)
        return q
    p.round.pillow((0.02, 0.70, 0.555), (0.54, 0.34, 0.11), "fabric", (0.92, 0.92, 0.90), r=0.05, seg=(2, 2, 1), div=(1, 1, 0), fn=head)
    p.round.pipe([(0.468, -0.30, 0.36), (0.468, -0.30, 0.66), (0.468, 0.45, 0.66), (0.468, 0.45, 0.36)], 0.011, PAINT, white, sides=5)
    p.round.pipe([(0.468, -0.30, 0.52), (0.468, 0.45, 0.52)], 0.008, PAINT, white, sides=4, caps=False)
    start = p.fine.mark()
    p.fine.span(-0.10, 0.10, -0.975, -0.966, 0.30, 0.56, "wood_furniture", WOOD_PALE)
    p.hard.span(-0.085, 0.085, -0.9762, -0.975, 0.31, 0.52, PAINT, (0.95, 0.93, 0.88), skip="k")
    p.fine.move(start, shift(0.15, 0, 0))
    p.hard.move(len(p.hard.vertices) - 8, shift(0.15, 0, 0))

    def stains(point, normal, key, color):
        if key != "fabric":
            return color
        blot = vnoise(point.x * 4.0 + 3, point.y * 3.0, 31)
        return mix(color, mul(color, (0.74, 0.62, 0.50)), max(0.0, blot - 0.58) * 2.0)
    return p.build(asset, soft_age(0.2, 0.3), soft_age(0.15, 0.25, stains))


def curtain(asset):
    """Clinic privacy screen: two posts on castor feet, a top rail with rings and a pleated
    cloth, stained and torn loose at one end."""
    p = Piece("curtain")
    tube = (0.86, 0.88, 0.92)
    for x in (-0.87, 0.87):
        p.round.cyl((x, 0, 0.09), (x, 0, 2.12), 0.018, PAINT, tube, sides=6, caps="")
        p.round.pipe([(x, -0.17, 0.075), (x, 0.17, 0.075)], 0.016, PAINT, tube, sides=5)
        for y in (-0.165, 0.165):
            p.round.cyl((x - 0.012, y, 0.035), (x + 0.012, y, 0.035), 0.035, "rubber", (1.0, 1.0, 1.0), sides=8)
    p.round.pipe([(-0.915, 0, 2.125), (0.915, 0, 2.125)], 0.014, PAINT, tube, sides=6)
    p.round.pipe([(-0.87, 0, 0.30), (0.87, 0, 0.30)], 0.011, PAINT, tube, sides=5, caps=False)

    def cloth(u, v):
        x = -0.83 + 1.56 * u
        pleat = math.sin(u * math.pi * 13.0)
        y = 0.06 * pleat * (0.55 + 0.45 * v) + 0.015 * math.sin(u * 5.0)
        z = 2.085 - 1.72 * v - (0.25 * max(0.0, u - 0.86) / 0.14 * (1 - v))
        return (x, y, z)

    def tones(u, v):
        return mul((0.58, 0.72, 0.70), grey(0.86 + 0.14 * math.sin(u * math.pi * 13.0)))
    p.round.sheet(cloth, 39, 3, "fabric", tones)
    p.round.sheet(lambda u, v: tuple(a + b for a, b in zip(cloth(u, v), (0, 0.001, 0))), 39, 3, "fabric", tones, flip=True)
    for k in range(12):
        x = -0.80 + 1.3 * k / 11
        p.hard.span(x - 0.004, x + 0.004, -0.02, 0.02, 2.08, 2.145, "plastic", (0.75, 0.75, 0.75), skip="tb")

    def stains(point, normal, key, color):
        if key != "fabric":
            return color
        blot = vnoise(point.x * 3.0, point.z * 2.5, 9)
        low = max(0.0, 1.0 - (point.z - 0.35) / 0.5)
        return mix(color, mul(color, (0.66, 0.58, 0.46)), max(0.0, blot - 0.55) * 1.6 + 0.4 * low)
    return p.build(asset, soft_age(0.15, 0.3), soft_age(0.12, 0.25, stains), ao=0.5)


def bars(asset):
    """Cell bars: two square posts, nine round bars through three flat rails, a lock box with a
    key plate, rust creeping up from the floor."""
    p = Piece("bars")
    iron = (0.36, 0.38, 0.42)
    for x in (-0.86, 0.86):
        p.soft.span(x - 0.05, x + 0.05, -0.10, 0.10, 0.0, 2.04, "rust_metal", iron, skip="b", div=0.5)
    for i in range(9):
        p.round.cyl((0.172 * (i - 4), 0, 0.04), (0.172 * (i - 4), 0, 2.0), 0.017, "rust_metal", mul(iron, grey(1.1)), sides=8, caps="")
    for z in (0.075, 0.95, 1.95):
        p.soft.span(-0.81, 0.81, -0.03, 0.03, z - 0.035, z + 0.035, "rust_metal", iron, skip="lr")
    p.soft.span(0.40, 0.64, -0.055, 0.055, 0.85, 1.12, "rust_metal", mul(iron, grey(0.85)))
    p.hard.span(0.47, 0.57, -0.058, -0.055, 0.93, 1.04, PAINT, (0.70, 0.60, 0.30), skip="k")
    p.round.lathe((0.52, -0.058, 0.985), [(0.012, 0), (0.0, 0.002)], "plastic", BLACK, sides=6, axis=(0, -1, 0), caps="")

    def rust(point, normal, key, color):
        if key != "rust_metal":
            return color
        patch = vnoise(point.x * 5.0 + point.y * 7.0, point.z * 4.0, 6)
        return mix(color, mul(color, (0.95, 0.60, 0.40)), max(0.0, patch - 0.55) * 1.5 + max(0.0, 1.0 - point.z / 0.35) * 0.6)
    return p.build(asset, worn(0.25, 0.4, edge=1.25, extra=rust), soft_age(0.0001, 0.0, rust), ao=0.5)


def hose_rack(asset):
    """Fire hose reel on a red steel stand: flanged drum wound with flat canvas hose, a brass
    nozzle hanging on its length of hose, a valve wheel and a sign plate."""
    p = Piece("hose_rack")
    red = (0.78, 0.14, 0.11)
    for x in (-0.36, 0.36):
        p.soft.span(x - 0.025, x + 0.025, -0.02, 0.03, 0.0, 1.36, PAINT, red, skip="b")
        p.soft.span(x - 0.035, x + 0.035, -0.33, 0.17, 0.0, 0.035, PAINT, red)
    p.soft.span(-0.40, 0.40, 0.03, 0.06, 0.45, 1.38, PAINT, mul(red, grey(0.92)), div=0.4)
    p.hard.span(-0.16, 0.16, 0.028, 0.03, 1.20, 1.32, PAINT, (0.95, 0.93, 0.88), skip="k")
    canvas = (0.82, 0.76, 0.60)
    profile = [(0.33, 0.0), (0.33, 0.012), (0.12, 0.012)]
    for k in range(5):
        profile += [(0.275 - 0.004 * (k % 2), 0.02 + 0.03 * k), (0.275 - 0.004 * (k % 2), 0.045 + 0.03 * k)]
    profile += [(0.12, 0.168), (0.19, 0.168), (0.19, 0.18), (0.05, 0.18)]
    tones = [red, red] + [canvas if k % 2 else mul(canvas, grey(0.86)) for k in range(11)] + [red, red, red]
    p.round.lathe((0, 0.03, 0.86), profile, "fabric", canvas, sides=14, axis=(0, -1, 0), caps="t", colors=tones)
    p.round.lathe((0, -0.15, 0.86), [(0.05, 0), (0.05, 0.03), (0.0, 0.03)], PAINT, (0.3, 0.3, 0.32), sides=8, axis=(0, -1, 0), caps="")
    p.round.pipe([(0.265, -0.07, 0.80), (0.29, -0.09, 0.62), (0.26, -0.11, 0.45), (0.22, -0.11, 0.38)], 0.03, "fabric", canvas, sides=6)
    brass = (0.76, 0.62, 0.28)
    p.round.lathe((0.22, -0.11, 0.39), [(0.034, 0), (0.034, 0.04), (0.022, 0.07), (0.016, 0.19), (0.02, 0.20)], PAINT, brass, sides=8, axis=(-0.25, 0, -1), caps="t")
    p.round.lathe((-0.28, 0.03, 0.58), [(0.012, 0), (0.012, 0.05), (0.06, 0.05), (0.06, 0.062), (0.0, 0.066)], PAINT, (0.7, 0.12, 0.1), sides=8, axis=(0, -1, 0), caps="")
    return p.build(asset, worn(0.2, 0.35, grain=0.05, edge=1.12, extra=scratched(21, 0.12)), soft_age(0.0001, 0.0, fabric_fade(2, 1.2)))


MODELS = {
    "market_shelf": (("buildings/market_shelf",), market_shelf, 2600),
    "wall_display": (("buildings/wall_display",), wall_display, 1500),  # round 3: realpilot_env_furniture_fab.py replaces it
    "medicine_shelf": (("buildings/medicine_shelf",), medicine_shelf, 2600),
    "pharmacy_counter": (("buildings/pharmacy_counter",), pharmacy_counter, 1500),
    "checkout": (("buildings/checkout",), checkout, 1500),
    "cart": (("buildings/cart",), cart, 1800),
    "display_case": (("buildings/display_case",), display_case, 1500),
    "school_desk": (("buildings/school_desk",), school_desk, 1500),
    "board": (("buildings/board",), board, 1500),
    "lockers": (("buildings/lockers",), lockers, 1500),
    "pew": (("buildings/pew",), pew, 1500),
    "altar": (("buildings/altar",), altar, 1500),
    "clinic_bed": (("buildings/clinic_bed",), clinic_bed, 2400),
    "curtain": (("buildings/curtain",), curtain, 1500),
    "bars": (("buildings/bars",), bars, 1500),
    "hose_rack": (("buildings/hose_rack",), hose_rack, 1500),
}


if __name__ == "__main__":
    kit.run(MODELS, "furniture3")
