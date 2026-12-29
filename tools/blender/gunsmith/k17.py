"""K17 service pistol: a polymer frame and a steel slide, 17 rounds of 9 mm.

The sizes are those of a full-size service pistol; the design is our own, no
maker's marks.
"""
import math

import numpy as np

from kit import (Soft, bevel, boolean, box, curve, cut_plane, disc, engrave, grooves, lathe, line_distance, loft, prism, rect,
                 rounded, rounded_rect, smax, smin, smooth, upright)

ID = "gun_k17_service"
BORE_Z = 35.3
ROD_Z = 23.5
SLIDE_BACK, SLIDE_FRONT = -33.0, 153.0
FRAME_TOP = 22.2
GRIP_R = 11.6
# Height, radius and end of the bore.
BORE = (BORE_Z, 4.55, 154.6)
SOCKETS = {"muzzle": (0, 154.6, BORE_Z), "top": (0, 7.5, 47.6), "under": (0, 121, 6.8), "magazine": (0, -2.8, -87.4)}
MARKS_CORNER = (-40.0, -90.0)
MARKS_BESIDE = 11.5
MARKS = {
    "l": [("K17", 99.5, 34.8, 3.9), ("9x19", 85.8, 34.3, 2.5), ("SERVICE PISTOL", 99.9, 30.2, 1.8)],
    "r": [("KR 041723", 76.3, 30.4, 2.55)],
}


# ------------------------------------------------------------------ the frame
BODY = curve([
    (-34, FRAME_TOP, 1), (151, FRAME_TOP, 1), (151.4, 18), (150.4, 11.0), (147.5, 6.8, 1), (97, 6.8, 1),
    (62, 6.6), (50, 5.2), (43.4, 0), (40.4, -9), (38.9, -18), (36.9, -25), (33.6, -38), (29.7, -54),
    (26.6, -68), (25.8, -75), (27.4, -81), (30, -100, 1), (-40, -100, 1), (-35.4, -84), (-34.6, -76), (-34.0, -67),
    (-31.2, -55), (-26.4, -40), (-20.6, -24), (-17.2, -12.5), (-16.8, -4.5), (-19.2, 2.0), (-25.5, 6.8), (-34, 9.6), (-41.6, 11.6),
    (-44.4, 14.6), (-43.6, 18.6), (-39.6, 21.6),
])
GUARD = curve([
    (30, 8, 1), (99, 10, 1), (97.4, 0), (95.8, -12), (92.6, -20.8), (85.5, -25.4), (72, -27.0), (56, -27.4),
    (45, -26.4), (34, -23.5, 1), (30, -14, 1),
])
HOLE = curve([
    (44.4, 2.4), (50, 5.6), (60, 6.7), (83, 6.9), (88.6, 4.6), (90.2, -3), (88.6, -13), (84, -19.4), (74, -21.4),
    (58, -21.8), (48.4, -20.4), (43.6, -14.6), (41.6, -6),
])


def mag_mid(z):
    return 17.0 + 0.23 * z


def front_line(z):
    return np.interp(z, [-81, -75, -68, -54, -38, -25, -18], [27.4, 25.8, 26.6, 29.7, 33.6, 36.9, 38.9])


def back_line(z):
    return np.interp(z, [-81, -75, -67, -55, -40, -24, -12], [-35, -34.6, -34.0, -31.2, -26.4, -20.6, -17.4])


def panel_region(Y, Z):
    """The rough part of the grip (all around it)."""
    return np.maximum(Z + 21.0 + 0.10 * (Y - 10), -74.5 - Z)


def around_grip(x, y, z):
    """How far around the grip a point of its skin is (mm, 0: middle of a side)."""
    middle, half = 0.5 * (front_line(z) + back_line(z)), 0.5 * (front_line(z) - back_line(z)) * 0.965
    a = (y - middle) * 0.965
    straight = half - GRIP_R
    flat = 14.4 - GRIP_R
    turn = np.arctan2(np.maximum(np.abs(a) - straight, 0), np.maximum(np.abs(x) - flat, 1e-6))
    way = np.where(np.abs(a) < straight, np.abs(a), straight + GRIP_R * turn)
    way = np.where(np.abs(x) < flat, straight + GRIP_R * math.pi / 2 + flat - np.abs(x), way)
    return np.sign(a) * way


def frame_field(X, Y, Z, fine):
    """X broadcasts against Y, Z."""
    ax = np.abs(X)
    grip = 1.0 - smooth(46, 60, Y)
    w = 13.6 + smooth(4, -24, Z) * grip + 1.1 * np.exp(-(((Z + 50) / 20.0) ** 2)) * grip
    w = w - 0.5 * np.exp(-(((Z + 4) / 7.0) ** 2)) * grip - 2.6 * smooth(13.6, 11.6, Z) * smooth(96, 98.5, Y)
    top_r = 0.9 + 4.4 * smooth(-22, -36, Y)
    grip_r = GRIP_R - 5.0 * smooth(-27, -15, Z) * smooth(4, 24, Y)
    r = top_r + (3.4 * (1 - grip) + grip_r * grip - top_r) * smooth(17, 1, Z)
    body = rounded(line_distance(BODY, Y, Z), ax - w, r)
    hole = line_distance(HOLE, Y, Z)
    guard_w = 5.0 + 1.6 * smooth(-16, 2, Z) + 1.4 * smooth(-18, -26, Z)
    guard = rounded(np.maximum(line_distance(GUARD, Y, Z), -hole), ax - guard_w, 2.3)
    d = smin(body, guard, 4.5)
    d = smax(d, -hole, 1.6)

    # Where the slide's tongue and the recoil spring run.
    trough = np.where(Z > ROD_Z, ax - 6.6, np.hypot(ax, Z - ROD_Z) - 6.6)
    d = np.maximum(d, -np.maximum(trough, 58 - Y))
    # The foot of the grip.
    d = smax(d, -80.4 - Z, 1.0)
    # Rails for a light: a groove along each side, slots across.
    d = engrave(d, rect(Y, Z, 99, 170, 9.3, 12.2, 0.3), 1.9)
    for slot in (110.0, 121.0, 132.0):
        d = np.maximum(d, -rect(Y, Z, slot - 2.6, slot + 2.6, -10, 9.3, 0.4))
    # Seats of the levers and of the magazine catch.
    d = engrave(d, rect(Y, Z, 69.5, 80.5, 13.4, 19.6, 1.5), 1.3)
    d = engrave(d, rect(Y, Z, 13.5, 50.0, 15.6, 30.0, 1.5), 1.2)
    d = engrave(d, rect(Y, Z, 24.4, 36.0, -17.8, -8.8, 2.2), 1.1)
    # A rest for the thumb.
    thumb = np.sqrt(((Y - 6) / 17.0) ** 2 + ((Z - 4.5) / 6.5) ** 2 + ((ax - 16.2) / 3.4) ** 2) - 1.0
    d = smax(d, -thumb * 3.4, 2.0)
    # The magazine well; walls get thin here, so nothing may be sunk into them after it.
    well = rounded(np.abs(Y - mag_mid(Z)) - 17.0, ax - 11.1, 4.0)
    if not fine:
        return np.maximum(d, -well)
    # A flat for the trigger finger, ribs at the front of the guard.
    d = engrave(d, rect(Y, Z, 84, 96, 10.6, 17.4, 3.0), 0.45)
    for z in np.arange(-17.5, -4.0, 2.3):
        d = engrave(d, np.maximum(np.abs(Z - z) - 0.45, 91.5 - Y), 0.55)
    for y, z, size in ((52.0, 11.8, 2.9), (62.5, 15.2, 2.1), (-12.0, 7.0, 2.2)):
        d = engrave(d, np.hypot(Y - y, Z - z) - size, 0.7)
    # The rough panels, and the seam of the exchangeable back of the grip.
    d = engrave(d, panel_region(Y, Z), 0.45)
    zs = np.linspace(-79, -8, 24)
    seam = np.stack([back_line(zs) + 10.5, zs], 1)
    d = engrave(d, line_distance(seam, Y, Z, closed=False) - 0.4, 0.7)
    return np.maximum(d, -well)


def frame_values(co):
    inside = panel_region(co[:, 1], co[:, 2])
    seam = np.abs(co[:, 1] - (back_line(co[:, 2]) + 10.5))
    well = (np.abs(co[:, 1] - mag_mid(co[:, 2])) < 17.2) & (np.abs(co[:, 0]) < 11.3)
    return {
        "pad_s": around_grip(co[:, 0], co[:, 1], co[:, 2]) + 100 * 2.6,
        "pad_t": (co[:, 2] + 100.0) * 1.03,
        "pad_m": smooth(-0.7, -1.3, inside) * smooth(0.9, 1.5, seam) * ~well,
    }


SOFTS = [Soft("frame", "polymer", frame_field, (-18.5, -49, -84), (18.5, 154, 24), 6200, values=frame_values)]


# ------------------------------------------------------------------ steel
def slide_parts():
    half = 12.75
    slide = prism("slide", [(half, 22.6), (half, 40.6), (9.0, 47.4), (-9.0, 47.4), (-half, 40.6), (-half, 22.6)], SLIDE_BACK, SLIDE_FRONT, "y")
    for s in (1, -1):
        cut_plane(slide, (s * half, 142.0, 0), (s * 11.0, 2.2, 0))
        cut_plane(slide, (s * half, 0, 24.6), (s * 1.2, 0, -1.0))
    cut_plane(slide, (0, 145.5, 47.4), (0, 3.2, 7.5))
    cut_plane(slide, (0, 145.0, 22.6), (0, 3.6, -8.0))
    cut_plane(slide, (0, SLIDE_BACK, 30), (0, -24, 2.2))
    tongue = [(5.7 * math.cos(math.pi * (1 + i / 8)), ROD_Z + 5.7 * math.sin(math.pi * (1 + i / 8))) for i in range(9)]
    boolean(slide, [prism("tongue", tongue + [(5.7, 27.5), (-5.7, 27.5)], 62, 152.4, "y")], "UNION")
    boolean(slide, [
        box("cave_front", -9.3, 9.3, 34, 146, 27.6, 40.4), box("cave_low", -9.3, 9.3, 34, 60, 10, 30),
        box("cave_back", -9.3, 9.3, -22, 34.5, 10, 31),
        bevel(box("port", -7.4, 30, 34, 70, 33.6, 60), 1.8, 2, 80),
        box("plate_seat", -8.7, 8.7, -12.2, 27.2, 46.7, 60),
        lathe("hole", [(140, 7.35), (160, 7.35)], BORE_Z, 32), lathe("rod_hole", [(135, 3.7), (160, 3.7)], ROD_Z, 20),
        box("claw_seat", 11.4, 20, 19.4, 34.4, 36.2, 41.0),
    ])
    bevel(slide, 0.55, 1)
    boolean(slide, [
        grooves("back_grooves", [-25.6 + 3.35 * i for i in range(8)], 25.6, 60, 9, 0.95),
        grooves("front_grooves", [113.5 + 3.35 * i for i in range(6)], 25.6, 60, 9, 0.95),
    ])
    plate = bevel(box("plate", -8.45, 8.45, -11.9, 26.9, 46.3, 47.55), 0.3, 1)
    screws = []
    for y in (-7.5, 22.5):
        screws.append(upright("screw", [(47.3, 1.9), (47.78, 1.9), (47.78, 1.0), (47.2, 0.9), (47.2, 0)], 0, y))
    claw = bevel(box("claw", 11.0, 13.05, 19.7, 34.1, 36.5, 40.7), 0.45, 1)
    cap = prism("cap", [(-9.0, 25.2), (9.0, 25.2), (9.0, 39.8), (6.4, 44.6), (-6.4, 44.6), (-9.0, 39.8)], -33.6, -30.5, "y")
    cut_plane(cap, (0, -33.45, 30), (0, -24, 2.2))
    bevel(cap, 0.4, 1)
    rear = prism("rear_sight", [(-28.2, 47.0), (-28.2, 53.2), (-22.5, 53.2), (-15.0, 49.2), (-15.0, 47.0)], -10.2, 10.2)
    boolean(rear, [box("notch", -1.9, 1.9, -40, -10, 50.0, 60)])
    for s in (1, -1):
        cut_plane(rear, (s * 10.2, 0, 50.8), (s * 2.4, 0, 1.6))
    bevel(rear, 0.35, 1)
    front = bevel(prism("front_sight", [(139.4, 47.0), (139.4, 52.0), (141.6, 52.2), (147.4, 46.4)], -1.9, 1.9), 0.3, 1)
    dots = [disc("dot_r", 5.6, -28.6, 51.0, 1.0), disc("dot_l", -5.6, -28.6, 51.0, 1.0), disc("dot_f", 0, 139.0, 50.2, 1.15)]
    return {"slide": [slide], "plate": [plate], "screw": screws, "claw": [claw], "cap": [cap], "sight": [rear, front], "dot": dots}


def barrel_parts():
    tube = lathe("barrel", [(66, 0), (66, 7.05), (153.7, 7.05), (154.6, 6.3), (154.6, 5.4), (153.7, 4.6), (122, 4.55), (122, 0)], BORE_Z, 32)
    block = bevel(prism("block", [(12.0, 29.4), (12.0, 40.2), (8.4, 46.6), (-7.1, 46.6), (-7.1, 29.4)], 34.35, 69.65, "y"), 0.7, 1)
    boolean(tube, [block], "UNION")
    rod = lathe("rod", [(118, 0), (118, 3.3), (153.3, 3.3), (153.9, 2.7), (153.9, 1.4), (152.2, 1.2), (152.2, 0)], ROD_Z, 16)
    return {"barrel": [tube], "rod": [rod]}


def lever_parts():
    stops, catch = [], []
    shape = [(15.2, 17.2), (36, 16.9), (46.4, 17.3), (48.3, 18.9), (47.0, 20.4), (38, 20.0), (27.5, 20.2), (24.5, 21.9), (16.0, 21.9), (15.0, 20.6)]
    for s in (1, -1):
        stop = prism("stop", shape, s * 11.5, s * 14.0)
        boolean(stop, [prism("pad", [(15.25, 18.6), (24.6, 18.4), (23.8, 21.85), (15.8, 21.85)], s * 13.0, s * 15.3)], "UNION")
        stops.append(bevel(stop, 0.4, 1))
        catch.append(bevel(prism("catch", [(26.0, -16.3), (34.6, -16.3), (34.6, -10.3), (26.0, -10.3)], s * 11.0, s * 15.2), 1.0, 2))
    take = bevel(box("takedown", -14.1, 14.1, 70.9, 79.1, 14.6, 18.5), 0.6, 1)
    pins = [
        lathe("pin", [(-13.35, 0), (-13.35, 1.8), (-13.0, 2.25), (13.0, 2.25), (13.35, 1.8), (13.35, 0)], 11.8, 14, 52.0, "x"),
        lathe("pin", [(-13.25, 0), (-13.25, 1.6), (13.25, 1.6), (13.25, 0)], 15.2, 12, 62.5, "x"),
        lathe("pin", [(-13.2, 0), (-13.2, 1.7), (13.2, 1.7), (13.2, 0)], 7.0, 12, -12.0, "x"),
    ]
    blade = curve([
        (47.0, 7.5, 1), (47.6, 1.0), (48.6, -5.0), (50.8, -11.0), (54.6, -16.4), (57.6, -18.6), (60.0, -18.4), (60.2, -16.6),
        (57.4, -12.6), (55.4, -7.4), (55.0, -1.6), (56.8, 3.2), (59.0, 7.5, 1),
    ], 3)
    trigger = bevel(prism("trigger", [tuple(p) for p in blade], -4.1, 4.1), 1.1, 2, 50)
    tongue = curve([(50.0, 4.0, 1), (50.6, -6.0), (53.6, -12.6), (56.4, -15.0), (58.8, -14.2), (56.6, -9.4), (56.0, -3.0), (57.2, 1.6), (58.6, 4.0, 1)], 3)
    safety = bevel(prism("safety", [tuple(p) for p in tongue], -1.25, 1.25), 0.4, 1, 50)
    return {"stop": stops, "takedown": [take], "pin": pins, "catch": catch, "trigger": [trigger], "safety": [safety]}


def magazine_parts():
    rings = []
    for z, half, shrink in ((-82.5, 10.4, 0), (4, 10.4, 0), (12.5, 8.4, 0.6), (19.6, 7.2, 1.4)):
        rings.append(rounded_rect(half, mag_mid(z) - 16.0 + shrink * 0.2, mag_mid(z) + 16.0 - shrink, z, 4.4, 3.0, 3))
    for z in (19.6, 16.6):
        rings.append(rounded_rect(6.2, mag_mid(19.6) - 14.6, mag_mid(19.6) + 13.4, z, 3.4, 2.2, 3))
    base = loft("base", [
        rounded_rect(13.6, -33.4, 27.4, -87.4, 10.0, 7.6), rounded_rect(14.6, -34.8, 29.2, -86.2, 10.6, 8.2),
        rounded_rect(14.6, -34.8, 29.2, -81.6, 10.6, 8.2), rounded_rect(14.0, -34.0, 28.2, -80.5, 10.4, 8.0),
    ])
    return {"mag": [loft("mag", rings)], "base": [base]}


def solids():
    return {"slide": slide_parts(), "barrel": barrel_parts(), "lever": lever_parts(), "mag": magazine_parts()}


# The pins lie deeper than the coarse frame.
ONLY_BAKED = {"frame": "pin"}
SEES = {"frame": ["lever"], "lever": ["frame"]}
WEARS = {"slide": "slide", "plate": "slide", "screw": "lever", "claw": "lever", "cap": "plain", "sight": "plain", "dot": "dot",
         "barrel": "barrel", "rod": "lever", "stop": "lever", "takedown": "lever", "pin": "pin", "catch": "plain",
         "trigger": "plain", "safety": "plain", "mag": "mag", "base": "plain"}


def unseen(name, p):
    x, y, z = p
    if name == "frame":
        return abs(y - mag_mid(z)) < 17.4 and abs(x) < 11.4 and z > -79
    if name == "slide_slide":
        return abs(x) < 9.4 and -23 < y < 146.4 and z < 40.6
    if name.startswith("barrel_"):
        return y < 34.3 or 72 < y < 116
    return name.startswith("lever_") and abs(x) < 11.6 and "trigger" not in name and "safety" not in name


def materials(material):
    steel = (0.40, 0.395, 0.385)
    return {
        "slide": material("slide", (0.052, 0.054, 0.059), 0.53, 0.90, steel, 0.27, 1.0, 0.62, 0.45, brushed=0.10, marks=True, dust=0.55, smears=0.17),
        "lever": material("lever", (0.060, 0.062, 0.067), 0.38, 0.92, steel, 0.27, 1.0, 0.80, 0.35, dust=0.4),
        "pin": material("pin", (0.17, 0.17, 0.175), 0.36, 1.0, (0.45, 0.44, 0.43), 0.28, 1.0, 0.7, 0.3, dust=0.4),
        "polymer": material("polymer", (0.0150, 0.0153, 0.0162), 0.62, 0.0, (0.060, 0.060, 0.061), 0.43, 0.0, 0.55, 0.45, grain=0.035, grain_mm=0.42,
                            pads=(2.6, 0.5, 0.66, 0.14), dust=0.42),
        "plain": material("plain", (0.0140, 0.0143, 0.0150), 0.57, 0.0, (0.060, 0.060, 0.061), 0.42, 0.0, 0.55, 0.4, grain=0.02, grain_mm=0.42, dust=0.4),
        "barrel": material("barrel", (0.21, 0.205, 0.20), 0.30, 1.0, (0.50, 0.49, 0.47), 0.24, 1.0, 0.7, 0.4, brushed=0.14, bore=True, dust=0.25),
        "mag": material("mag", (0.050, 0.052, 0.057), 0.50, 0.90, steel, 0.27, 1.0, 0.7, 0.5, brushed=0.12, dust=0.3, smears=0.17),
        "dot": material("dot", (0.62, 0.62, 0.58), 0.5, 0.0, (0.62, 0.62, 0.58), 0.5, 0.0, 0.0, dust=0.0, smears=0.02),
    }
