"""HX45 heavy pistol: gas operated, the barrel stands still and only the back of the gun moves; 7 rounds of .45.

As big as such hunting pistols are; the design is our own, no maker's marks.
"""
import math

import numpy as np

from kit import (Soft, arc, bevel, boolean, box, curve, cut_plane, disc, engrave, grooves, lathe, line_distance, loft, prism, rail, rect,
                 rounded, rounded_rect, smax, smin, smooth)

ID = "gun_hx45_heavy"
BORE_Z = 36.0
FRAME_TOP = 17.6
SLIDE_BACK, SLIDE_FRONT = -47.0, 41.6
MUZZLE = 205.0
LEAN = 0.27
BORE = (BORE_Z, 5.72, MUZZLE)
RAIL_TOP = 57.4
SOCKETS = {"top": (0, 92.0, RAIL_TOP), "under": (0, 121, 0.6), "magazine": (0, -10.2, -98.0)}
MARKS_CORNER = (-10.0, -95.0)
MARKS_BESIDE = 9.0
MARKS = {
    "l": [("HX45", 166, 36.0, 5.0), (".45 HEAVY", 138, 37.2, 2.6), ("GAS OPERATED", 138, 33.2, 1.7)],
    "r": [("HX 71 00362", 130, 34.4, 2.6)],
}

# ------------------------------------------------------------------ the frame
BODY = curve([
    (-44, FRAME_TOP, 1), (158, FRAME_TOP, 1), (158, 4.0, 1), (154.5, 0.6, 1), (103, 0.6, 1), (99, 4.4, 1), (66, 5.0), (52, 4.4), (44.6, 0.6),
    (41.6, -7), (40.2, -14), (37.6, -22), (29.0, -54), (19.0, -91), (16.6, -100, 1), (-46.0, -100, 1), (-43.6, -91), (-36.0, -62), (-25.8, -28), (-22.0, -15),
    (-21.6, -6), (-25.4, 1.6), (-35, 6.6), (-47, 9.6), (-56.6, 12.8), (-55.4, 16.4), (-48, 17.6, 1),
])
# The front of the guard is hooked for a finger of the other hand.
GUARD = curve([
    (34, 8, 1), (104, 8, 1), (103.4, 0), (104.6, -8), (107.0, -15.4), (105.4, -19.6), (99, -20.4), (90, -23.0), (76, -24.0), (58, -24.2), (46, -23.6), (35, -22, 1), (34, -12, 1),
])
HOLE = curve([
    (46.2, 2.0), (53, 4.2), (66, 4.6), (88, 4.4), (95.4, 2.6), (97.2, -3), (95.8, -10), (91.4, -15.6), (84, -18.2), (72, -18.8),
    (59, -18.8), (50, -17.4), (45.2, -12.4), (43.8, -5),
])


def mag_mid(z):
    return 16.4 + LEAN * z


def front_line(z):
    return 37.6 + LEAN * (z + 22.0)


def back_line(z):
    return -24.2 + 0.29 * (z + 22.0)


def frame_field(X, Y, Z, fine):
    ax = np.abs(X)
    grip = smooth(4, -14, Z) * (1.0 - smooth(44, 56, Y))
    rear = smooth(-34, -48, Y)
    dust = smooth(96, 104, Y)
    w = 12.6 - 1.6 * grip - 2.0 * rear - 1.2 * dust
    r = 1.0 + 8.4 * grip + 4.6 * rear + 0.4 * dust
    body = rounded(line_distance(BODY, Y, Z), ax - w, r)
    hole = line_distance(HOLE, Y, Z)
    guard = rounded(np.maximum(line_distance(GUARD, Y, Z), -hole), ax - 5.8, 2.2)
    d = smin(body, guard, 4.0)
    d = smax(d, -hole, 1.2)
    d = smax(d, -91.0 - Z, 1.0)
    # The arms of the slide run in a groove along the upper edge.
    d = engrave(d, rect(Y, Z, -80, 122, 13.4, 30, 0.4), 2.2)
    # The rail for a light.
    d = engrave(d, rect(Y, Z, 106, 170, 4.0, 7.4, 0.2), 2.2)
    for slot in (113.0, 123.0, 133.0, 143.0):
        d = np.maximum(d, -rect(Y, Z, slot - 2.65, slot + 2.65, -10, 4.0, 0.3))
    d = np.maximum(d, -np.maximum(np.maximum(ax - 4.8, 6.6 - Z), Y + 35.0))
    d = engrave(d, np.hypot(Y - 37.0, Z + 9.6) - 6.0, 0.6)
    well = rounded(np.abs(Y - mag_mid(Z)) - 18.6, ax - 7.6, 2.4)
    if not fine:
        return np.maximum(d, -well)
    # Weight taken out of the front, and a line along the side.
    d = engrave(d, rect(Y, Z, 62, 96, 7.4, 10.4, 1.4), 0.8)
    for y, z, size in ((57.0, 9.4, 2.4), (-30.0, 9.6, 2.2), (-13.0, 8.2, 1.8)):
        d = engrave(d, np.hypot(Y - y, Z - z) - size - 0.35, 0.5)
    return np.maximum(d, -well)


# ------------------------------------------------------------------ the rubber around the grip
GRIP = curve([
    (39.4, -15.4, 1), (37.0, -26), (29.6, -53), (20.6, -88.2, 1), (-45.4, -88.2, 1), (-38.4, -62), (-28.4, -29), (-24.4, -15), (-23.8, -6.0),
    (-26.4, 0.6), (-24, 7.6, 1), (4, 7.6, 1), (24, 4.0), (30.6, -4.4), (32.0, -14.6, 1),
])


def grips_field(X, Y, Z, fine):
    ax = np.abs(X)
    middle = 0.5 * (front_line(Z) + back_line(Z))
    swell = 1.0 * np.exp(-(((Z + 46) / 22.0) ** 2))
    w = 15.6 + swell - 0.0016 * (Y - middle) ** 2 - 1.5 * smooth(-4, 8, Z)
    # Hollows for the fingers at the front.
    fingers = 1.5 * np.maximum(np.cos((Z + 22.0) * 2 * math.pi / 21.0), -0.2) * smooth(-13, -19, Z) * smooth(-86, -78, Z)
    # The front is as much thicker as the hollows are deep, or the frame shows through them.
    line = line_distance(GRIP, Y, Z) + (fingers - 1.6) * smooth(6, 26, Y - middle)
    d = rounded(line, ax - w, 8.4)
    # Hollow: it is pulled over the frame.
    d = np.maximum(d, -np.maximum(line_distance(BODY, Y, Z) + 1.2, ax - 10.6))
    d = smax(d, -88.2 - Z, 1.6)
    d = engrave(d, np.hypot(Y - 37.0, Z + 9.6) - 7.0, 6.0)
    if fine:
        for sy, sz in ((4.0, -43.0),):
            d = engrave(d, np.abs(np.hypot((Y - sy - LEAN * (Z - sz)) / 1.0, (Z - sz) / 1.0) - 7.2) - 0.35, 0.5)
    return d


def rough(y, z):
    middle = 0.5 * (front_line(z) + back_line(z))
    out = np.maximum(np.maximum(z + 19.0, -80.0 - z), np.abs(y - middle) - 40.0)
    badge = 8.6 - np.hypot(y - 4.0 - LEAN * (z + 43.0), z + 43.0)
    return np.maximum(out, badge)


def grips_values(co):
    x, y, z = co.T
    middle, half = 0.5 * (front_line(z) + back_line(z)), 0.5 * (front_line(z) - back_line(z))
    a = y - middle
    flat = half - 9.0
    turn = np.arctan2(np.maximum(np.abs(a) - flat, 0), np.maximum(np.abs(x) - 6.6, 1e-6))
    way = np.where(np.abs(a) < flat, np.abs(a), flat + 9.4 * turn)
    way = np.where(np.abs(x) < 6.6, flat + 9.4 * math.pi / 2 + 6.6 - np.abs(x), way)
    s, t = np.sign(a) * way, z * 1.035
    k = math.sqrt(0.5)
    return {"pad_s": (s + t) * k + 200 * 1.9, "pad_t": (s - t) * k + 200 * 1.9, "pad_m": smooth(0.0, -1.2, rough(y, z))}


SOFTS = [
    Soft("frame", "tan", frame_field, (-14.5, -59, -93), (14.5, 160.5, 19), 3900),
    Soft("grips", "rubber", grips_field, (-18.5, -48.5, -90.5), (18.5, 42.5, 10), 1900, values=grips_values),
]


# ------------------------------------------------------------------ steel
def slide_parts():
    """The back half: it goes back alone, two arms run forward beside the barrel."""
    outline = [(14.6, 18.0), (14.6, 34.0), (10.6, 48.0), (7.6, 51.6), (-7.6, 51.6), (-10.6, 48.0), (-14.6, 34.0), (-14.6, 18.0)]
    slide = prism("slide", outline, SLIDE_BACK, SLIDE_FRONT, "y")
    cut_plane(slide, (0, SLIDE_BACK, 28), (0, -24, 5.0))
    cut_plane(slide, (0, SLIDE_BACK + 4.0, 51.6), (0, -6, 7.0))
    for s in (1, -1):
        cut_plane(slide, (s * 14.6, SLIDE_BACK + 5, 0), (s * 11.0, -5.0, 0))
    arms = [box("arm", *sorted((s * 11.0, s * 14.3)), 30, 117.5, 14.0, 20.8) for s in (1, -1)]
    for arm, s in zip(arms, (1, -1)):
        cut_plane(arm, (s * 14.3, 112.5, 0), (s * 8.0, 5.0, 0))
    boolean(slide, arms, "UNION")
    boolean(slide, [
        box("cave", -9.4, 9.4, -26, 60, 0, 30.0), box("room", -9.4, 9.4, 8.4, 60, 20, 45.6),
        bevel(box("port", -8.2, 30, 8.4, 60, 27.0, 70), 1.2, 2, 80),
        box("hammer_slot", -4.9, 4.9, -70, -38, 0, 30.5), box("seat", -30, 30, -37.6, -22.0, 50.2, 70),
    ])
    bevel(slide, 0.7, 1)
    boolean(slide, [grooves("back_grooves", [-37.5 + 4.1 * i for i in range(8)], 21.0, 46.0, 12, 1.15, half=0.85, at=14.6, middle=30)])
    bolt = lathe("bolt", [(2, 0), (2, 8.2), (36.6, 8.2), (37.0, 7.8), (37.0, 6.0), (35.6, 5.8), (35.6, 0)], BORE_Z, 24)
    lugs = []
    for i in range(3):
        t = math.radians(30 + 120 * i)
        lugs.append(lathe("lug", [(29.6, 0), (29.6, 1.8), (36.8, 1.8), (36.8, 0)], BORE_Z + 8.0 * math.sin(t), 8, 8.0 * math.cos(t)))
    claw = bevel(box("claw", 7.4, 9.3, 14.0, 36.4, 33.6, 38.0), 0.4, 1)
    rear = prism("rear_sight", [(-37.2, 50.0), (-37.2, 59.6), (-31.4, 59.6), (-23.0, 54.0), (-22.4, 50.0)], -9.6, 9.6)
    boolean(rear, [box("notch", -1.8, 1.8, -50, -10, 56.4, 70)])
    bevel(rear, 0.4, 1)
    dots = [disc("dot_r", 5.2, -37.6, 57.2, 1.0), disc("dot_l", -5.2, -37.6, 57.2, 1.0)]
    safeties = []
    for s in (1, -1):
        lever = prism("safety", [tuple(p) for p in curve([(-32, 23.4), (-34.4, 27.0), (-31, 30.4), (-22, 30.0), (-9.0, 27.6), (-7.6, 25.4), (-10.6, 23.8), (-22, 23.6)], 3)], s * 14.0, s * 16.6)
        safeties.append(bevel(lever, 0.6, 1))
    return {"slide": [slide], "bolt": [bolt, *lugs], "claw": [claw], "sight": [rear], "dot": dots, "safety": safeties}


def barrel_parts():
    """Six-sided, with the rail for sights cut into its top."""
    side = [(11.0, 18.2), (11.0, 25.6), (12.4, 28.4), (12.4, 36.0), (8.4, 48.8), (7.8, 49.6), (7.8, 51.2), (10.4, 53.6), (10.4, 54.8), (8.4, RAIL_TOP)]
    outline = side + [(-x, z) for x, z in side[::-1]]
    barrel = prism("barrel", outline, 42.4, MUZZLE - 1.0, "y")
    # The muzzle is stepped down to a crown.
    cut_plane(barrel, (0, MUZZLE - 9.0, RAIL_TOP), (0, 4.0, 5.0))
    cut_plane(barrel, (0, MUZZLE - 20.0, 18.2), (0, 3.0, -5.6))
    for s in (1, -1):
        cut_plane(barrel, (s * 12.4, MUZZLE - 8.0, 0), (s * 8.0, 3.0, 0))
    slots = [box("slot", -20, 20, 50.0 + 10 * i - 2.65, 50.0 + 10 * i + 2.65, 53.9, 70) for i in range(13)]
    front_seat = box("low", -20, 20, 176.0, 220, 54.0, 70)
    # Long cuts that make the front lighter.
    cuts = [prism("cut", [(s * 10.6, 40.0), (s * 9.4, 44.6), (s * 20, 47.4), (s * 20, 38.0)], 96, 178, "y") for s in (1, -1)]
    boolean(barrel, slots + [front_seat] + cuts)
    boolean(barrel, [lathe("bore", [(150, 5.72), (MUZZLE + 5, 5.72)], BORE_Z, 24), lathe("crown", [(MUZZLE - 2.6, 9.0), (MUZZLE + 5, 9.0)], BORE_Z, 24)])
    bevel(barrel, 0.55, 1)
    front = prism("front_sight", [(179.0, 53.0), (179.0, 60.4), (181.4, 60.6), (193.0, 53.0)], -1.75, 1.75)
    bevel(front, 0.3, 1)
    foot = bevel(box("foot", -4.4, 4.4, 177.6, 193.6, 53.2, 55.0), 0.4, 1)
    return {"barrel": [barrel], "front": [front, foot], "dot_front": [disc("dot_f", 0, 178.6, 58.6, 1.1)]}


def hammer():
    line = curve([(-4.6, -3.6), (3.8, -4.0), (4.8, 6), (4.4, 16, 1), (4.0, 25.0, 1), (-3.0, 26.2), (-10.0, 28.8), (-15.0, 27.0), (-13.6, 22.4), (-8.4, 18.6), (-6.0, 13.0), (-5.0, 5)], 3)
    c, s = math.cos(math.radians(30)), math.sin(math.radians(30))
    ob = prism("hammer", [(-41.0 + u * c - v * s, 10.0 + u * s + v * c) for u, v in line], -4.3, 4.3)
    boolean(ob, [box("rib", -9, 9, -64.6 + 2.0 * i, -63.7 + 2.0 * i, 26.4 - 0.4 * i, 40) for i in range(4)])
    return bevel(ob, 0.6, 1, 40)


def lever_parts():
    stop = prism("stop", [tuple(p) for p in curve([
        (31.0, 6.4), (30.0, 9.6), (32.0, 12.6, 1), (41.0, 12.8, 1), (47.0, 10.2), (57.0, 9.8), (61.4, 8.0), (60.4, 5.0), (56.0, 4.6), (46.0, 6.4)], 3)], -15.2, -12.2)
    boolean(stop, [prism("pad", [(30.8, 7.4), (41.4, 7.2), (40.4, 12.6), (31.8, 12.6)], -17.4, -14.0)], "UNION")
    boolean(stop, [box("rib", -20, -16.6, 32.6 + 1.9 * i, 33.5 + 1.9 * i, 0, 30) for i in range(4)])
    bevel(stop, 0.4, 1)
    take = lathe("take", [(12.2, 0), (12.2, 3.6), (14.0, 3.6), (14.6, 3.0), (14.6, 0)], 7.6, 16, 57.0, "x")
    buttons = [lathe("button", [(-9.6, 0), (-9.6, 4.6), (-15.2, 4.6), (-16.0, 3.8), (-16.0, 0)], -9.6, 16, 37.0, "x"),
               lathe("button", [(9.6, 0), (9.6, 4.0), (13.2, 4.0), (13.8, 3.2), (13.8, 0)], -9.6, 16, 37.0, "x")]
    blade = curve([
        (47.0, 6.2, 1), (48.0, 0.0), (49.6, -6.4), (52.6, -12.0), (56.6, -15.6), (60.2, -16.0), (60.0, -13.6), (57.4, -9.8), (56.2, -4.4),
        (57.0, 1.6), (59.6, 6.2, 1)], 3)
    trigger = bevel(prism("trigger", [tuple(p) for p in blade], -4.4, 4.4), 1.2, 2, 50)
    pins = [lathe("pin", [(-w, 0), (-w, r), (w, r), (w, 0)], z, 14, y, "x") for y, z, r, w in ((57.0, 9.4, 2.3, 12.7), (-30.0, 9.6, 2.1, 12.7), (-13.0, 8.2, 1.7, 12.7))]
    return {"stop": [stop], "take": [take], "button": buttons, "hammer": [hammer()], "trigger": [trigger], "pin": pins}


def magazine_parts():
    rings = []
    for z, half, shrink in ((-92.0, 7.2, 0), (4, 7.2, 0), (11.0, 5.8, 0.6), (16.4, 5.0, 1.4)):
        rings.append(rounded_rect(half, mag_mid(z) - 17.8 + shrink * 0.2, mag_mid(z) + 17.8 - shrink, z, 3.4, 5.0, 3))
    for z in (16.4, 13.6):
        rings.append(rounded_rect(4.1, mag_mid(16) - 16.2, mag_mid(16) + 14.8, z, 2.6, 3.2, 3))
    base = loft("base", [rounded_rect(half, mag_mid(z) - 24.0 + inset, mag_mid(z) + 22.6 - inset, z, 8.0, 8.0) for z, half, inset in
                         ((-98.0, 10.6, 1.2), (-96.8, 11.8, 0), (-93.0, 11.8, 0), (-92.0, 11.0, 0.8))])
    return {"mag": [loft("mag", rings)], "base": [base]}


def solids():
    barrel = barrel_parts()
    return {"slide": slide_parts(), "barrel": barrel, "lever": lever_parts(), "mag": magazine_parts()}


ONLY_BAKED = {"frame": "pin"}
SEES = {"frame": ["lever", "grips"], "grips": ["frame", "lever"], "lever": ["frame", "grips"], "slide": ["barrel"], "barrel": ["slide"]}
WEARS = {"slide": "slide", "bolt": "bright", "claw": "lever", "sight": "lever", "dot": "dot", "safety": "lever", "barrel": "tan_barrel", "front": "lever",
         "dot_front": "dot", "stop": "lever", "take": "lever", "button": "lever", "hammer": "lever", "trigger": "lever", "pin": "lever", "mag": "mag", "base": "plain"}


def unseen(name, p):
    x, y, z = p
    if name == "frame":
        if abs(y - mag_mid(z)) < 18.8 and abs(x) < 7.8 and z > -90:
            return True
        return z < -17 and z > -87 and line_distance(GRIP, np.float64(y), np.float64(z)) < -1.0
    if name == "grips":
        return abs(x) < 10.9 and line_distance(BODY, np.float64(y), np.float64(z)) < -0.8 and z > -87.8
    if name == "slide_slide":
        return abs(x) < 9.6 and -27 < y < 8 and z < 30.2 or abs(x) < 11.3 and y > 42 and z < 21
    if name == "barrel_barrel":
        return z < 18.6
    return name.startswith("lever_") and abs(x) < 12.4 and "trigger" not in name and "hammer" not in name and "button" not in name


def materials(material):
    steel = (0.42, 0.415, 0.40)
    tan = (0.255, 0.187, 0.112)
    bare = (0.30, 0.29, 0.27)
    coat = dict(grain=0.012, grain_mm=0.35, dust=0.45, smears=0.10)
    return {
        "slide": material("slide", tan, 0.56, 0.12, bare, 0.34, 0.95, 0.50, 0.55, marks=False, **coat),
        "tan": material("tan", tan, 0.58, 0.12, bare, 0.34, 0.95, 0.46, 0.5, **coat),
        "tan_barrel": material("tan_barrel", tan, 0.56, 0.12, bare, 0.34, 0.95, 0.50, 0.55, marks=True, bore=True, **coat),
        "lever": material("lever", (0.045, 0.046, 0.048), 0.46, 0.88, steel, 0.28, 1.0, 0.75, 0.4, dust=0.4),
        "bright": material("bright", (0.33, 0.325, 0.315), 0.31, 1.0, (0.55, 0.54, 0.52), 0.24, 1.0, 0.6, 0.35, brushed=0.13, dust=0.30),
        "rubber": material("rubber", (0.0150, 0.0150, 0.0155), 0.74, 0.0, (0.050, 0.050, 0.050), 0.56, 0.0, 0.45, 0.6, grain=0.02, grain_mm=0.42,
                           pads=(1.9, 0.40, 0.55, 0.40), dust=0.45),
        "plain": material("plain", (0.0150, 0.0150, 0.0155), 0.60, 0.0, (0.050, 0.050, 0.050), 0.45, 0.0, 0.55, 0.4, grain=0.02, grain_mm=0.42, dust=0.4),
        "mag": material("mag", (0.050, 0.052, 0.055), 0.46, 0.90, steel, 0.27, 1.0, 0.7, 0.5, brushed=0.12, dust=0.3, smears=0.17),
        "dot": material("dot", (0.62, 0.62, 0.58), 0.5, 0.0, (0.62, 0.62, 0.58), 0.5, 0.0, 0.0, dust=0.0, smears=0.02),
    }
