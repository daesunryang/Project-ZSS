"""BP-3 bullpup rifle: 5.56, the magazine behind the hand, 73.5 cm in all; the design is our own, no maker's marks.

The grip, the magazine, the catch and the sockets are where those of the model before it were: the hands go there.
"""
import math

import numpy as np

from kit import (Soft, bevel, boolean, box, curve, disc, engrave, lathe, line_distance, loft, prism, rail, rect,
                 rounded, rounded_rect, smax, smin, smooth)

ID = "gun_bp3_bullpup"
BORE_Z = 66.0
MUZZLE = 387.7
BORE = (BORE_Z, 2.9, MUZZLE)
RAIL_FOOT = 92.0
RAIL_TOP = RAIL_FOOT + 7.8
SOCKETS = {"top": (0, -28.8, RAIL_TOP), "under": (0, 150.0, 28.2), "muzzle": (0, MUZZLE, BORE_Z), "magazine": (0, -100.0, -142.0)}
MARKS_CORNER = (-265.0, -40.0)
MARKS_BESIDE = 10.0
MARKS = {
    "l": [("BP-3", -172, 56.0, 9.0), ("5.56", -170, 45.0, 5.0)],
    "r": [("BP3 24 00917", -250, 30.0, 3.6)],
}


def mag_mid(z):
    """The magazine curves: its foot lies further forward."""
    return -114.0 + 0.0008 * np.minimum(z, 0.0) ** 2


# ------------------------------------------------------------------ the chassis
BODY = curve([
    (-338, 86, 1), (188, 86, 1), (196, 80), (196, 44), (190, 36, 1), (74, 34), (62, 16, 1), (-28, 14, 1), (-44, 2), (-66, -6),
    (-74, -30, 1), (-150, -30, 1), (-158, -10), (-176, -16), (-204, -18), (-262, -34), (-316, -50), (-338, -48, 1),
])
# The guard closes around the trigger.
GUARD = curve([(14, 20, 1), (100, 20, 1), (104, 6), (101, -14), (92, -23), (74, -26), (52, -26), (16, -22, 1)])
HOLE = curve([(31, 8), (50, 12), (80, 12), (92, 8), (95, -2), (91, -13), (82, -18), (62, -19), (46, -17), (31, -10)])


def frame_field(X, Y, Z, fine):
    ax = np.abs(X)
    fore = smooth(20, 44, Y)
    butt = smooth(-190, -250, Y)
    w = 17.0 + 2.6 * fore - 1.4 * butt - 2.0 * smooth(70, 86, Z) - 1.6 * smooth(-12, -30, Z)
    body = rounded(line_distance(BODY, Y, Z), ax - w, 7.0)
    hole = line_distance(HOLE, Y, Z)
    guard = rounded(np.maximum(line_distance(GUARD, Y, Z), -hole), ax - 6.0, 2.4)
    d = smin(body, guard, 4.0)
    d = smax(d, -hole, 1.2)
    # The barrel leaves the front through a bore of its own.
    d = np.maximum(d, -np.maximum(np.hypot(X, Z - BORE_Z) - 11.0, 150.0 - Y))
    well = rounded(np.abs(Y - mag_mid(Z)) - 31.2, ax - 12.0, 2.0)
    well = np.maximum(well, Z - 58.0)
    if not fine:
        return np.maximum(d, -well)
    # The port the cases leave by, on the right only.
    port = rect(Y, Z, -138, -74, 31, 56, 6.0)
    d = np.where(X > 0, engrave(d, port, 4.0), d)
    # Long slots through the fore end, ribs on the butt, the line between the two halves.
    for y in (100.0, 128.0, 156.0):
        d = engrave(d, rect(Y, Z, y, y + 20, 50, 59, 4.5), 3.0)
        d = engrave(d, rect(Y, Z, y, y + 20, 67, 76, 4.5), 3.0)
    for z in (-26.0, -16.0, -6.0):
        d = engrave(d, rect(Y, Z, -322, -262, z, z + 3.0, 1.4), 1.2)
    d = engrave(d, line_distance(np.array([(-336.0, 14.0), (-204.0, 14.0), (-168.0, 26.0), (30.0, 26.0), (48.0, 43.0), (190.0, 43.0)]), Y, Z, closed=False) - 0.4, 0.7)
    for y, z in ((-226.0, 62.0), (-60.0, 62.0), (44.0, 62.0)):
        d = engrave(d, np.hypot(Y - y, Z - z) - 4.6, 1.0)
    return np.maximum(d, -well)


# ------------------------------------------------------------------ the rubber around the grip
GRIP = curve([
    (30.0, 25, 1), (28.0, -6), (21.0, -44), (11.0, -84, 1), (-36.0, -90, 1), (-33.0, -66), (-25.0, -30), (-22.0, -12), (-25.0, 0), (-34, 23, 1),
])


def front_line(z):
    return 27.0 + 0.24 * z


def back_line(z):
    return -22.0 + 0.19 * z


def grips_field(X, Y, Z, fine):
    ax = np.abs(X)
    middle = 0.5 * (front_line(Z) + back_line(Z))
    swell = 1.0 * np.exp(-(((Z + 40) / 22.0) ** 2))
    w = 15.0 + swell - 0.0016 * (Y - middle) ** 2 - 1.2 * smooth(-4, 14, Z)
    fingers = 1.4 * np.maximum(np.cos((Z + 18.0) * 2 * math.pi / 20.0), -0.2) * smooth(-12, -18, Z) * smooth(-78, -70, Z)
    line = line_distance(GRIP, Y, Z) + (fingers - 1.0) * smooth(6, 22, Y - middle)
    d = rounded(line, ax - w, 8.0)
    return smax(d, -90.0 - Z, 1.6)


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
    return {"pad_s": (s + t) * k + 200 * 1.9, "pad_t": (s - t) * k + 200 * 1.9, "pad_m": smooth(-12, -17, z) * smooth(-84, -80, z)}


SOFTS = [
    Soft("frame", "body", frame_field, (-22, -341, -54), (22, 199, 89), 4200, steps=(0.6, 0.9)),
    Soft("grips", "rubber", grips_field, (-18.5, -40, -92), (18.5, 33, 27), 900, values=grips_values),
]


# ------------------------------------------------------------------ steel and what is screwed on
def barrel_parts():
    barrel = lathe("barrel", [(150, 0), (150, 9.6), (262, 9.6), (262, 8.0), (356, 8.0), (356, 0)], BORE_Z, 16)
    block = lathe("block", [(250, 0), (250, 11.0), (252, 12.4), (272, 12.4), (274, 11.0), (274, 0)], BORE_Z, 14)
    tube = lathe("tube", [(190, 0), (190, 4.4), (252, 4.4), (252, 0)], BORE_Z + 15.0, 10)
    muzzle = lathe("muzzle", [(354, 0), (354, 9.4), (358, 11.0), (384, 11.0), (MUZZLE, 9.6), (MUZZLE, 2.9), (374, 2.9), (374, 0)], BORE_Z, 16)
    boolean(muzzle, [box("slot", -20, 20, 364, 380, BORE_Z - 1.6, BORE_Z + 1.6), box("slot2", -1.6, 1.6, 364, 380, BORE_Z + 3.0, 90)])
    return {"barrel": [barrel], "block": [block], "tube": [tube], "muzzle": [bevel(muzzle, 0.4, 1, 40)]}


def rail_parts():
    riser = bevel(prism("riser", [(-9.0, 84.0), (9.0, 84.0), (7.4, RAIL_FOOT + 0.4), (-7.4, RAIL_FOOT + 0.4)], -150, 184, "y"), 0.6, 1)
    top = rail("rail", -152, 186, RAIL_FOOT)
    under = rail("under", 100, 190, 36.0, up=-1)
    front = prism("front_sight", [(166, RAIL_TOP - 1), (166, 114), (170, 115), (182, RAIL_TOP - 1)], -2.0, 2.0)
    rear = prism("rear_sight", [(-146, RAIL_TOP - 1), (-146, 113), (-136, 113), (-126, RAIL_TOP - 1)], -9.0, 9.0)
    boolean(rear, [box("notch", -1.8, 1.8, -160, -110, 108.5, 130)])
    return {"riser": [riser], "rail": [top, under], "sight": [bevel(front, 0.3, 1), bevel(rear, 0.4, 1)],
            "dot": [disc("dot_f", 0, 165.8, 112.0, 1.0)]}


def lever_parts():
    pad = bevel(prism("pad", [(-347, -50), (-336, -51), (-336, 88), (-346, 86), (-347.3, 60), (-347.3, -30)], -17.6, 17.6), 2.4, 1, 40)
    boolean(pad, [box("rib", -30, 30, -350, -346, z, z + 2.4) for z in range(-38, 74, 11)])
    blade = curve([(46, 14, 1), (48, 6), (50, -2), (54, -9), (59, -12.5), (62, -11.5), (59, -7), (57, -1), (58, 8), (61, 14, 1)], 3)
    trigger = bevel(prism("trigger", [tuple(p) for p in blade], -3.8, 3.8), 1.0, 2, 50)
    # The catch behind the magazine, under the thumb of the left hand.
    catch = bevel(prism("catch", [(-202, -20), (-180, -20), (-178, -8), (-184, -3), (-204, -5)], -20.0, -14.0), 1.0, 1, 40)
    handle = [lathe("stem", [(-24.0, 0), (-24.0, 3.2), (-17.0, 3.2), (-17.0, 0)], 74.0, 10, 58.0, "x"),
              lathe("knob", [(-31.0, 0), (-31.0, 4.4), (-30.0, 5.4), (-23.0, 5.4), (-23.0, 0)], 74.0, 14, 58.0, "x")]
    safety = [lathe("safety", [(-19.0, 0), (-19.0, 4.6), (19.0, 4.6), (19.0, 0)], 24.0, 14, -8.0, "x")]
    pins = [lathe("pin", [(-w, 0), (-w, r), (w, r), (w, 0)], z, 12, y, "x") for y, z, r, w in ((-226.0, 62.0, 3.4, 17.2), (-60.0, 62.0, 3.4, 17.8), (44.0, 62.0, 3.4, 19.6))]
    bolt = bevel(box("bolt", 11.6, 14.2, -134, -82, 35.5, 51.5), 0.8, 1)
    return {"butt": [pad], "trigger": [trigger], "catch": [catch], "handle": handle, "safety": safety, "pin": pins, "bolt": [bolt]}


def magazine_parts():
    rings = []
    for z in (-134.0, -112.0, -90.0, -68.0, -46.0, -24.0, 0.0, 26.0, 46.0):
        rings.append(rounded_rect(11.0, mag_mid(z) - 30.0, mag_mid(z) + 30.0, z, 3.0, 4.0, 3))
    mag = loft("mag", rings)
    # Two ribs pressed into each side.
    boolean(mag, [box("line", *sorted((s * 10.3, s * 14.0)), -131 + dy, -127 + dy, -122, -34) for s in (1, -1) for dy in (16.0, 34.0)])
    base = loft("base", [rounded_rect(half, mag_mid(z) - 32.0, mag_mid(z) + 32.0, z, 4.0, 4.0, 3) for z, half in
                         ((-142.0, 11.6), (-140.6, 12.6), (-134.0, 12.6), (-132.8, 11.8))])
    # The round on top, seen while the magazine is out.
    case = lathe("round", [(-138, 0), (-138, 4.6), (-104, 4.6), (-98, 3.0), (-92, 3.0), (-80, 0.4), (-80, 0)], 48.6, 10)
    return {"mag": [mag], "base": [base], "round": [case]}


def solids():
    lever = lever_parts()
    lever.update(rail_parts())
    return {"barrel": barrel_parts(), "lever": lever, "mag": magazine_parts()}


ONLY_BAKED = {}
SEES = {"frame": ["lever", "grips", "barrel"], "grips": ["frame", "lever"], "lever": ["frame", "grips"], "barrel": ["frame"]}
WEARS = {"barrel": "barrel", "block": "steel", "tube": "steel", "muzzle": "barrel", "butt": "rubber_plain", "trigger": "steel", "catch": "black",
         "handle": "black", "safety": "black", "pin": "steel", "bolt": "bright", "riser": "black", "rail": "black", "sight": "black", "dot": "dot",
         "mag": "mag", "base": "plain", "round": "brass"}


def unseen(name, p):
    x, y, z = p
    if name == "frame":
        return abs(y - mag_mid(z)) < 31.6 and abs(x) < 12.3 and -28 < z < 58
    if name == "grips":
        return abs(x) < 9.0 and line_distance(BODY, np.float64(y), np.float64(z)) < -1.0
    return False


def materials(material):
    steel = (0.42, 0.415, 0.40)
    olive = (0.078, 0.088, 0.052)
    black = (0.045, 0.046, 0.048)
    return {
        "body": material("body", olive, 0.62, 0.0, (0.17, 0.18, 0.12), 0.50, 0.0, 0.50, 0.6, grain=0.016, grain_mm=0.45, marks=True, dust=0.5, smears=0.12),
        "rubber": material("rubber", (0.0150, 0.0150, 0.0155), 0.74, 0.0, (0.050, 0.050, 0.050), 0.56, 0.0, 0.45, 0.6, grain=0.02, grain_mm=0.42,
                           pads=(1.9, 0.40, 0.55, 0.40), dust=0.45),
        "rubber_plain": material("rubber_plain", (0.0150, 0.0150, 0.0155), 0.72, 0.0, (0.050, 0.050, 0.050), 0.55, 0.0, 0.5, 0.8, grain=0.03, grain_mm=0.42, dust=0.45),
        "plain": material("plain", (0.0150, 0.0150, 0.0155), 0.60, 0.0, (0.050, 0.050, 0.050), 0.45, 0.0, 0.55, 0.4, grain=0.02, grain_mm=0.42, dust=0.4),
        "steel": material("steel", (0.060, 0.062, 0.064), 0.46, 0.90, steel, 0.28, 1.0, 0.70, 0.5, dust=0.4, smears=0.14),
        "barrel": material("barrel", (0.052, 0.054, 0.058), 0.44, 0.92, steel, 0.28, 1.0, 0.70, 0.5, bore=True, dust=0.35),
        "black": material("black", black, 0.46, 0.85, steel, 0.28, 1.0, 0.75, 0.4, dust=0.4),
        "bright": material("bright", (0.33, 0.325, 0.315), 0.31, 1.0, (0.55, 0.54, 0.52), 0.24, 1.0, 0.6, 0.35, brushed=0.13, dust=0.30),
        "mag": material("mag", (0.050, 0.052, 0.055), 0.46, 0.90, steel, 0.27, 1.0, 0.7, 0.5, brushed=0.12, dust=0.3, smears=0.17),
        "brass": material("brass", (0.62, 0.42, 0.16), 0.32, 1.0, (0.75, 0.56, 0.26), 0.25, 1.0, 0.4, 0.3, dust=0.25),
        "dot": material("dot", (0.62, 0.62, 0.58), 0.5, 0.0, (0.62, 0.62, 0.58), 0.5, 0.0, 0.0, dust=0.0, smears=0.02),
    }
