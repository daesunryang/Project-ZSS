"""K45 military pistol: steel, a hammer, walnut grips, a rail; 8 rounds of .45 in one row.

The sizes are those of a full-size single-stack .45; the design is our own, no
maker's marks.
"""
import math

import numpy as np

from kit import (Soft, arc, bevel, boolean, box, curve, cut_plane, disc, engrave, grooves, lathe, line_distance, loft, prism, rect,
                 rounded, rounded_rect, smax, smin, smooth)

ID = "gun_k45_military"
BORE_Z = 33.5
ROD_Z = 17.5
SLIDE_BACK, SLIDE_FRONT = -37.0, 149.6
SLIDE_R = 11.7
SLIDE_TOP = 44.6
FRAME_TOP = 20.0
# How far the grip leans back for every mm down.
LEAN = 0.3065
BORE = (BORE_Z, 5.72, 164.8)
SOCKETS = {"muzzle": (0, 164.8, BORE_Z), "top": (0, 10.0, SLIDE_TOP), "under": (0, 109, 4.0), "magazine": (0, -9.1, -95.0)}
MARKS_CORNER = (-60.0, -100.0)
MARKS_BESIDE = 9.6
MARKS = {
    "l": [("K45", 108, 26.6, 4.2), ("CAL .45", 91, 27.0, 2.6), ("MILITARY", 91, 22.9, 1.9)],
    "r": [("MIL 208 4417", 74, 23.6, 2.2), ("No. 208 4417", 64, 8.6, 2.0)],
}

# ------------------------------------------------------------------ the frame
BODY = curve([
    (-37, FRAME_TOP, 1), (128, FRAME_TOP, 1), (128, 5.0, 1), (126.8, 4.0, 1), (91, 4.0, 1), (88.4, 6.2, 1), (62, 6.2), (49, 5.0), (41, 1.0),
    (38.0, -6), (36.1, -14), (33.6, -22), (24.1, -53), (13.7, -87), (9.7, -100, 1), (-42.5, -100, 1), (-38.5, -87), (-29.0, -56), (-20.4, -28), (-17.6, -16),
    (-17.9, -7), (-21.5, 0.5), (-30, 6.4), (-42, 10.0), (-53.5, 12.6), (-59.2, 15.4), (-57.6, 18.0), (-50, 17.6), (-43, 15.0), (-39.5, 15.4, 1),
])
GUARD = curve([
    (31, 7, 1), (99, 7.4, 1), (98.2, -1), (95.6, -9.5), (90.2, -16.8), (81.5, -21.2), (68, -22.6), (52, -22.8), (42, -22.4), (32, -21, 1), (31, -12, 1),
])
HOLE = curve([
    (42.6, 2.4), (49, 5.2), (60, 6.0), (80, 6.0), (89.2, 4.8), (92.4, 1), (91.2, -6.4), (87.0, -12.4), (79.8, -16.2), (67.4, -17.6),
    (54, -17.8), (45.4, -16.6), (41.4, -11.6), (40.2, -4.6),
])
PANEL = curve([
    (12.4, -82.5, 1), (30.4, -24, 1), (25.2, -13.5), (23.4, -4), (22.8, 5.0, 1), (18, 7.6, 1), (4.0, 7.6, 1), (0.4, 2, 1), (-5.9, -20, 1), (-25.0, -82.5, 1),
], 6)
SCREWS = ((17.2, -6.0), (-3.6, -74.6))


def mag_mid(z):
    return 20.0 + LEAN * z


def front_line(z):
    return 33.6 + LEAN * (z + 22.0)


def back_line(z):
    return -20.4 + 0.3055 * (z + 28.0)


def frame_field(X, Y, Z, fine):
    ax = np.abs(X)
    grip = smooth(2, -14, Z) * (1.0 - smooth(40, 52, Y))
    rear = smooth(-30, -44, Y)
    dust = smooth(88.2, 89.6, Y)
    w = 9.5 + 0.9 * dust - 0.9 * rear
    r = 0.7 + 6.6 * grip + 4.4 * rear + 0.5 * dust
    body = rounded(line_distance(BODY, Y, Z), ax - w, r)
    hole = line_distance(HOLE, Y, Z)
    guard = rounded(np.maximum(line_distance(GUARD, Y, Z), -hole), ax - 4.9, 1.9)
    d = smin(body, guard, 3.0)
    d = smax(d, -hole, 1.0)
    # Where the spring's tunnel under the slide runs.
    trough = np.where(Z > ROD_Z, ax - 9.1, np.hypot(ax, Z - ROD_Z) - 9.1)
    d = np.maximum(d, -np.maximum(trough, 58 - Y))
    d = smax(d, -87.4 - Z, 0.8)
    # The rail for a light.
    d = engrave(d, rect(Y, Z, 93, 140, 7.2, 10.4, 0.2), 2.1)
    for slot in (99.0, 109.0, 119.0):
        d = np.maximum(d, -rect(Y, Z, slot - 2.65, slot + 2.65, -10, 7.2, 0.3))
    # The hammer's slot.
    d = np.maximum(d, -np.maximum(np.maximum(ax - 4.3, 8.0 - Z), Y + 28.5))
    # A flat for the magazine catch on both sides.
    d = engrave(d, np.hypot(Y - 33.2, Z + 9.0) - 5.4, 0.5)
    well = rounded(np.abs(Y - mag_mid(Z)) - 17.8, ax - 7.3, 2.4)
    if not fine:
        return np.maximum(d, -well)
    # The seams of the grip safety and of the housing below it.
    seam = np.array([(-6.5, 13.5), (-9.5, 4), (-10.4, -6), (-11.6, -16), (-14.6, -26), (-18.6, -29.6), (-26, -29.6)])
    d = engrave(d, line_distance(seam, Y, Z, closed=False) - 0.32, 0.6)
    zs = np.linspace(-90, -29.6, 12)
    d = engrave(d, line_distance(np.stack([back_line(zs) + 8.6, zs], 1), Y, Z, closed=False) - 0.28, 0.5)
    # Two cuts along the frame below the slide.
    d = engrave(d, rect(Y, Z, 70, 88, 12.8, 13.6, 0.2), 0.35)
    return np.maximum(d, -well)


def frame_values(co):
    x, y, z = co.T
    front = smooth(front_line(z) - 5.4, front_line(z) - 4.8, y) * smooth(-24, -25, z)
    back = smooth(back_line(z) + 5.6, back_line(z) + 5.0, y) * smooth(-31.4, -32.2, z)
    well = (np.abs(y - mag_mid(z)) < 18.0) & (np.abs(x) < 7.5)
    return {"pad_s": x + 150.0, "pad_t": z * 1.046 + 157.5, "pad_m": np.maximum(front, back) * smooth(-83, -82, z) * smooth(8.2, 7.4, np.abs(x)) * ~well}


# ------------------------------------------------------------------ the grips
def along_across(y, z):
    """In the lean of the grip: up it, and across it from its middle."""
    k = 1.0 / math.hypot(1.0, LEAN)
    return (z + LEAN * y) * k, (y - (LEAN * (z + 22.0) + 12.4)) * k


def diamonds(y, z):
    """Below 0 in the smooth diamonds around the screws."""
    out = np.full(np.shape(y), 9.0)
    for sy, sz in SCREWS:
        a0, c0 = along_across(sy, sz)
        a, c = along_across(y, z)
        out = np.minimum(out, (np.abs(c - c0) / 9.0 + np.abs(a - a0) / 15.0 - 1.0) * 7.7)
    return out


def grips_field(X, Y, Z, fine):
    ax = np.abs(X)
    _, across = along_across(Y, Z)
    outer = 15.9 - 0.0108 * across**2
    line = line_distance(PANEL, Y, Z)
    d = np.maximum(rounded(line, (ax - outer) * 0.95, 1.5), 9.3 - ax)
    for sy, sz in SCREWS:
        d = engrave(d, np.hypot(Y - sy, Z - sz) - 3.7, 1.3)
    if fine:
        d = engrave(d, np.abs(np.maximum(line + 2.4, -diamonds(Y, Z))) - 0.24, 0.35)
    return d


def grips_values(co):
    _, y, z = co.T
    a, c = along_across(y, z)
    inside = np.maximum(line_distance(PANEL, y, z) + 2.7, 0.3 - diamonds(y, z))
    t = math.radians(32)
    return {"pad_s": a * math.sin(t) + c * math.cos(t) + 150.0, "pad_t": a * math.sin(t) - c * math.cos(t) + 150.0, "pad_m": smooth(0.0, -0.4, inside)}


SOFTS = [
    Soft("frame", "steel", frame_field, (-12, -61.5, -89.5), (12, 130.5, 22), 4500, values=frame_values),
    Soft("grips", "walnut", grips_field, (-17, -27.5, -85), (17, 33, 10), 970, values=grips_values),
]


# ------------------------------------------------------------------ steel
def slide_parts():
    outline = arc(0, BORE_Z, SLIDE_R, 0, 180, 14) + [(-SLIDE_R, 20.2), (SLIDE_R, 20.2)]
    slide = prism("slide", outline, SLIDE_BACK, SLIDE_FRONT, "y")
    cut_plane(slide, (0, 0, SLIDE_TOP), (0, 0, 1))
    cut_plane(slide, (0, SLIDE_BACK, 30), (0, -24, 1.6))
    for s in (1, -1):
        cut_plane(slide, (s * SLIDE_R, 140.5, 0), (s * 11.0, 2.0, 0))
    cut_plane(slide, (0, 144.5, SLIDE_TOP), (0, 3.0, 8.0))
    boolean(slide, [prism("tunnel", arc(0, ROD_Z, 8.8, 180, 360, 12) + [(8.8, 26), (-8.8, 26)], 60, SLIDE_FRONT - 0.2, "y")], "UNION")
    boolean(slide, [
        box("cave_front", -8.4, 8.4, 36, 142, 25.0, 39.4), box("cave_low", -7.9, 7.9, 36, 58, 0, 28), box("cave_back", -7.9, 7.9, -24, 36.5, 0, 30),
        bevel(box("port", -5.0, 30, 38, 74, 31.0, 60), 1.4, 2, 80),
        lathe("hole", [(138, 9.7), (160, 9.7)], BORE_Z, 32), lathe("rod_hole", [(138, 7.7), (160, 7.7)], ROD_Z, 24),
        box("hammer_slot", -4.4, 4.4, -60, -30, 0, 28.5),
        box("seat", -30, 30, -28.6, -15.0, 43.4, 60),
    ])
    bevel(slide, 0.5, 1)
    boolean(slide, [
        grooves("back_grooves", [-31.5 + 2.9 * i for i in range(9)], 21.6, 60, 10, 0.85, at=SLIDE_R),
        grooves("front_grooves", [117.5 + 2.9 * i for i in range(7)], 21.6, 60, 10, 0.85, at=SLIDE_R),
    ])
    plate = bevel(prism("plate", [(-4.6, 29.2), (4.6, 29.2), (4.6, 38.2), (2.8, 40.6), (-2.8, 40.6), (-4.6, 38.2)], SLIDE_BACK - 0.75, SLIDE_BACK + 1.5, "y"), 0.35, 1)
    pin = lathe("firing", [(SLIDE_BACK - 1.1, 0), (SLIDE_BACK - 1.1, 1.3), (SLIDE_BACK, 1.6), (SLIDE_BACK, 0)], 35.2, 12)
    rear = prism("rear_sight", [(-31.0, 43.6), (-31.0, 51.4), (-26.4, 51.4), (-14.8, 45.6), (-14.8, 43.6)], -9.4, 9.4)
    boolean(rear, [box("notch", -1.8, 1.8, -50, -10, 48.4, 60)])
    for s in (1, -1):
        cut_plane(rear, (s * 9.4, 0, 48.8), (s * 2.4, 0, 1.5))
    bevel(rear, 0.35, 1)
    front = bevel(prism("front_sight", [(137.0, 44.0), (137.0, 50.6), (139.2, 50.8), (147.0, 43.0)], -1.75, 1.75), 0.3, 1)
    dots = [disc("dot_r", 5.2, -31.4, 49.2, 1.0), disc("dot_l", -5.2, -31.4, 49.2, 1.0), disc("dot_f", 0, 136.6, 48.8, 1.1)]
    bushing = lathe("bushing", [(141, 7.3), (141, 9.5), (150.6, 9.5), (151.3, 8.8), (151.3, 7.3)], BORE_Z, 32)
    foot = bevel(box("foot", -4.2, 4.2, 149.4, 151.0, 21.0, 25.8), 0.4, 1)
    plug = lathe("plug", [(140, 0), (140, 7.45), (150.4, 7.45), (151.2, 6.7), (151.2, 3.4), (149.8, 3.0), (149.8, 0)], ROD_Z, 24)
    return {"slide": [slide], "plate": [plate, pin], "sight": [rear, front], "dot": dots, "bushing": [bushing, foot, plug]}


def barrel_parts():
    tube = lathe("barrel", [(72, 0), (72, 7.35), (163.6, 7.35), (164.8, 6.6), (164.8, 6.2), (164.0, 5.75), (130, 5.72), (130, 0)], BORE_Z, 32)
    hood = bevel(prism("hood", arc(0, BORE_Z, 10.6, -14, 194, 14), 38.4, 73.6, "y"), 0.6, 1)
    boolean(tube, [hood], "UNION")
    cap = lathe("cap", [(152.6, 7.2), (152.6, 8.4), (153.3, 9.1), (157.4, 9.1), (157.9, 8.6), (158.4, 9.1), (163.0, 9.1), (163.8, 8.3), (163.8, 7.2)], BORE_Z, 24)
    return {"barrel": [tube], "cap": [cap]}


def hammer():
    """Cocked, as a loaded one is carried."""
    line = curve([(-4.4, -3.4), (3.6, -3.8), (4.4, 6), (4.0, 16, 1), (3.6, 23.6, 1), (-2.6, 24.6), (-8.6, 27.2), (-13.4, 25.4), (-14.0, 19.8), (-10.4, 15.2), (-5.8, 12.4), (-4.8, 5)], 3)
    ring = [(-7.9 + 3.3 * math.cos(t), 20.9 + 3.3 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
    c, s = math.cos(math.radians(34)), math.sin(math.radians(34))
    turned = lambda ps: [(-34.0 + u * c - v * s, 12.0 + u * s + v * c) for u, v in ps]
    ob = prism("hammer", turned(line), -3.8, 3.8)
    boolean(ob, [prism("ring", turned(ring), -9, 9)])
    return bevel(ob, 0.5, 1, 40)


def lever_parts():
    stop = prism("stop", [tuple(p) for p in curve([
        (25.0, 13.6), (24.2, 17.0), (26.0, 19.5, 1), (34.0, 19.6, 1), (39.0, 17.0), (57.0, 16.8), (66.0, 15.9), (68.2, 12.8), (65.8, 9.8), (61.0, 9.6),
        (56.0, 12.0), (38.0, 13.0)], 3)], -12.3, -9.2)
    boolean(stop, [prism("pad", [(24.9, 14.4), (34.4, 14.2), (33.4, 19.4), (25.6, 19.4)], -14.4, -11.0)], "UNION")
    boolean(stop, [box("rib", -20, -13.7, 26.4 + 1.7 * i, 27.2 + 1.7 * i, 10, 30) for i in range(4)])
    bevel(stop, 0.35, 1)
    end = lathe("end", [(9.2, 0), (9.2, 2.7), (10.5, 2.7), (10.9, 2.2), (10.9, 0)], 12.8, 16, 62.4, "x")
    # Its pin goes through the frame: lever and end are one piece, which the game cannot take for a part of the slide.
    boolean(stop, [end, lathe("axle", [(-10.0, 0), (-10.0, 1.5), (10.0, 1.5), (10.0, 0)], 12.8, 8, 62.4, "x")], "UNION")
    safeties, buttons = [], []
    for s in (1, -1):
        blade = prism("safety", [tuple(p) for p in curve([
            (-27.4, 10.4), (-29.6, 15.0), (-26.0, 19.0), (-14, 18.9), (-2, 18.7), (6.6, 18.3), (8.0, 16.3), (4.0, 14.5), (-8, 14.6), (-18, 12.6), (-22.4, 9.4)], 3)], s * 9.0, s * 12.4)
        boolean(blade, [prism("shelf", [(-9.5, 15.4), (7.0, 15.2), (7.2, 18.0), (-9.0, 18.4)], s * 11.8, s * 16.0)], "UNION")
        safeties.append(bevel(blade, 0.45, 1))
    buttons.append(lathe("button", [(-8.6, 0), (-8.6, 4.2), (-13.6, 4.2), (-14.4, 3.4), (-14.4, 0)], -9.0, 16, 33.2, "x"))
    buttons.append(lathe("button", [(8.6, 0), (8.6, 3.5), (10.2, 3.5), (10.6, 3.0), (10.6, 1.1), (9.9, 1.0), (9.9, 0)], -9.0, 16, 33.2, "x"))
    tube = prism("tube", [(-12.9, 14.6), (-12.2, 13.9), (-9.2, 13.9), (-9.2, 18.3), (-12.2, 18.3), (-12.9, 17.6)], 10.6, 22.4, "y")
    bevel(tube, 0.3, 1)
    blade = [tuple(p) for p in curve([(36, 3.6, 1), (52.0, 3.8, 1), (54.0, 1.2), (53.2, -4), (53.4, -9.4), (55.2, -13.4), (53.4, -14.6), (48, -13.8), (43.0, -12.6, 1), (36, -12.6, 1)], 4)]
    trigger = prism("trigger", blade, -3.2, 3.2)
    boolean(trigger, [lathe("light", [(-9, r), (9, r)], z, 10, y, "x") for y, z, r in ((47.6, -0.8, 1.9), (47.0, -5.6, 1.7), (47.8, -9.8, 1.4))])
    bevel(trigger, 0.5, 1, 50)
    screws = []
    for s in (1, -1):
        for y, z in SCREWS:
            screws.append(lathe("screw", [(s * 11, 0), (s * 11, 3.45), (s * 14.8, 3.45), (s * 15.2, 3.0), (s * 15.2, 1.7), (s * 14.0, 1.5), (s * 14.0, 0)], z, 12, y, "x"))
    pins = [lathe("pin", [(-w, 0), (-w, r), (w, r), (w, 0)], z, 12, y, "x") for y, z, r, w in ((-21.0, 8.4, 1.5, 9.7), (-32.4, -80.0, 1.6, 9.7), (72.0, 9.0, 1.2, 9.7))]
    return {"stop": [stop],"safety": safeties, "button": buttons, "tube": [tube], "hammer": [hammer()], "trigger": [trigger], "screw": screws, "pin": pins}


def magazine_parts():
    rings = []
    for z, half, shrink in ((-88.6, 6.9, 0), (6, 6.9, 0), (13.0, 5.6, 0.6), (18.0, 5.0, 1.4)):
        rings.append(rounded_rect(half, mag_mid(z) - 17.0 + shrink * 0.2, mag_mid(z) + 17.0 - shrink, z, 3.4, 5.0, 3))
    for z in (18.0, 15.0):
        rings.append(rounded_rect(4.1, mag_mid(18) - 15.6, mag_mid(18) + 14.2, z, 2.6, 3.2, 3))
    base = loft("base", [rounded_rect(half, mag_mid(z) - 19.0 + inset, mag_mid(z) + 18.6 - inset, z, 5.0, 6.0) for z, half, inset in
                         ((-95.0, 7.4, 1.0), (-94.0, 8.5, 0), (-89.0, 8.5, 0), (-88.0, 7.8, 0.8))])
    return {"mag": [loft("mag", rings)], "base": [base]}


def solids():
    return {"slide": slide_parts(), "barrel": barrel_parts(), "lever": lever_parts(), "mag": magazine_parts()}


ONLY_BAKED = {"frame": "pin"}
SEES = {"frame": ["lever", "grips"], "grips": ["frame", "lever"], "lever": ["frame", "grips"]}
WEARS = {"slide": "slide", "plate": "lever", "sight": "lever", "dot": "dot", "bushing": "bright", "barrel": "bright", "cap": "lever", "stop": "lever",
         "safety": "lever", "button": "lever", "tube": "lever", "hammer": "lever", "trigger": "bright", "screw": "lever", "pin": "lever", "mag": "mag", "base": "rubber"}


def unseen(name, p):
    x, y, z = p
    if name == "frame":
        if abs(y - mag_mid(z)) < 18.0 and abs(x) < 7.5 and z > -86:
            return True
        return 9.0 < abs(x) < 10.0 and line_distance(PANEL, np.float64(y), np.float64(z)) < -1.2
    if name == "grips":
        return abs(x) < 9.5
    if name == "slide_slide":
        return abs(x) < 8.5 and -25 < y < 138.4 and z < 39.6
    if name.startswith("barrel_barrel"):
        return y < 38.6 or 74 < y < 118
    return name.startswith("lever_") and abs(x) < 9.6 and "trigger" not in name and "hammer" not in name


def materials(material):
    steel = (0.42, 0.415, 0.40)
    # Parkerized: grey with a little green, dull.
    grey = (0.088, 0.092, 0.084)
    return {
        "slide": material("slide", grey, 0.60, 0.82, steel, 0.30, 1.0, 0.60, 0.45, grain=0.018, grain_mm=0.30, brushed=0.05, marks=True, dust=0.5, smears=0.14),
        "steel": material("steel", grey, 0.62, 0.82, steel, 0.31, 1.0, 0.62, 0.45, grain=0.018, grain_mm=0.30, marks=True, pads=(1.5, 0.34, 0.52, 0.42), dust=0.5, smears=0.14),
        "lever": material("lever", (0.060, 0.062, 0.062), 0.44, 0.90, steel, 0.28, 1.0, 0.80, 0.35, dust=0.4),
        "bright": material("bright", (0.33, 0.325, 0.315), 0.31, 1.0, (0.55, 0.54, 0.52), 0.24, 1.0, 0.6, 0.35, brushed=0.13, bore=True, dust=0.30),
        "walnut": material("walnut", (0.215, 0.086, 0.036), 0.42, 0.0, (0.30, 0.150, 0.075), 0.36, 0.0, 0.45, 0.5, pads=(1.45, 0.36, 0.52, 0.44), dust=0.40, smears=0.08, wood=(0.060, 0.021, 0.010)),
        "mag": material("mag", (0.050, 0.052, 0.055), 0.46, 0.90, steel, 0.27, 1.0, 0.7, 0.5, brushed=0.12, dust=0.3, smears=0.17),
        "rubber": material("rubber", (0.0150, 0.0150, 0.0155), 0.72, 0.0, (0.050, 0.050, 0.050), 0.55, 0.0, 0.5, 0.5, grain=0.03, grain_mm=0.42, dust=0.45),
        "dot": material("dot", (0.62, 0.62, 0.58), 0.5, 0.0, (0.62, 0.62, 0.58), 0.5, 0.0, 0.0, dust=0.0, smears=0.02),
    }
