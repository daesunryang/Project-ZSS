"""A large double-action revolver, .357: what R8 and RX share. Each of them calls gun() with its own numbers.

The sizes are those of real large frames; the design is our own, no maker's
marks. The cylinder, the rod and the crane are pieces of their own.
"""
import math

import numpy as np

from kit import (Soft, arc, bevel, boolean, box, curve, cut_plane, disc, engrave, lathe, line_distance, prism, rail, rect, rounded,
                 smax, smin, smooth)

AXIS_Z = 36.0
TOP = 66.4
BORE_R = 4.55
WINDOW = (18.2, 64.6, 13.2, 58.6)
FRONT = 73.0
GRIP_LEAN = 0.33

BODY = curve([
    (-9.5, TOP, 1), (FRONT, TOP, 1), (FRONT, 3.6, 1), (24, 3.6, 1), (22, -10, 1), (-17, -10, 1), (-22.4, -2), (-26.6, 10), (-27.8, 20),
    (-25.6, 30), (-21.8, 42), (-17.6, 53), (-13.6, 61.0),
])
GUARD = curve([
    (18, 5, 1), (73, 5, 1), (69.8, 0), (67.8, -6.5), (63.2, -13.4), (55.5, -18.4), (46, -20.2), (36, -19.8), (28, -17.6), (20, -14, 1),
])
HOLE = curve([
    (31, 0.4), (37, 2.8), (50, 3.4), (59.8, 2.4), (63.6, -2), (61.8, -8.4), (56, -13.6), (47, -15.8), (38, -15.6), (31.6, -12.8), (28.8, -6.6),
])


def frame_field(X, Y, Z, fine):
    ax = np.abs(X)
    low = smooth(16, 8, Z)
    rear = smooth(4, -14, Y)
    w = 8.3 + 0.9 * low * (1 - rear) + 0.4 * rear
    r = 1.7 + 0.9 * low + 3.6 * rear * smooth(66, 52, Z)
    body = rounded(line_distance(BODY, Y, Z), ax - w, r)
    # The shield the cases rest against, round as the cylinder.
    shield = rounded(np.hypot(X, Z - AXIS_Z) - 20.4, np.abs(Y - 11.4) - 6.6, 2.6)
    d = smin(body, shield, 5.0)
    hole = line_distance(HOLE, Y, Z)
    d = smin(d, rounded(np.maximum(line_distance(GUARD, Y, Z), -hole), ax - 5.2, 2.2), 3.0)
    d = smax(d, -hole, 1.2)
    d = smax(d, -rect(Y, Z, *WINDOW, 1.2), 0.5)
    # What the crane fills when it is closed: the left half of the front, and around the axis.
    crane = np.minimum(np.maximum(X - 1.2, rect(Y, Z, 60, 90, 8.0, 40, 0.0)), np.maximum(np.hypot(X, Z - AXIS_Z) - 8.7, 60 - Y))
    d = np.maximum(d, -crane)
    # The hammer's slot.
    d = np.maximum(d, -np.maximum(ax - 4.2, -np.minimum(Z - 33.0, 2.6 - Y)))
    if not fine:
        return d
    # The side plate, its screws, and the cut for the cylinder stop.
    plate = np.array([(17, 5.4), (17, 11), (12, 14.6), (-2, 15), (-8, 26), (-19, 27.4), (-24.6, 20), (-24, 9), (-19, 3)])
    d = np.where(X > 0, engrave(d, line_distance(plate, Y, Z, closed=False) - 0.2, 0.4), d)
    for y, z, size in ((58.0, 8.6, 2.3), (12.6, 9.4, 2.3), (-20.6, 21.0, 2.3)):
        d = np.where(X > 0, engrave(d, np.hypot(Y - y, Z - z) - size - 0.3, 0.6), d)
    d = np.where(X < 0, engrave(d, np.hypot(Y - 41.0, Z - 7.6) - 1.9, 0.5), d)
    return d


# ------------------------------------------------------------------ grips
def grip_middle(z):
    return -0.4 + GRIP_LEAN * (z + 10.0)


def grip_outline(flare):
    return curve([
        (21.0, 3.0, 1), (26.6, -6), (27.4, -15), (24.6, -26), (17.4, -46), (9.0, -66), (2.0 + flare, -85.0, 1), (-46.6 - flare, -85.0, 1),
        (-45.0 - 0.5 * flare, -73), (-37.6, -53), (-30.4, -33), (-27.2, -17), (-28.0, -2), (-29.6, 9), (-28.6, 17.6, 1), (-10, 20.0, 1), (4, 13.4, 1), (14.6, 5.2, 1),
    ])


def grips(outline, flare, fingers, wood):
    def field(X, Y, Z, fine):
        ax = np.abs(X)
        middle = grip_middle(Z)
        swell = 1.5 * np.exp(-(((Z + 40) / 20.0) ** 2)) + 0.12 * flare * smooth(-55, -85, Z)
        w = 13.8 + swell - 1.6 * smooth(-6, 16, Z) - 0.0018 * (Y - middle) ** 2
        waves = fingers * np.maximum(np.cos((Z + 28.0) * 2 * math.pi / 21.0), -0.25) * smooth(-14, -20, Z) * smooth(-86, -78, Z) * smooth(4, 20, Y - middle)
        line = line_distance(outline, Y, Z) + waves
        d = rounded(line, ax - w, 7.6)
        d = np.maximum(d, -np.maximum(line_distance(BODY, Y, Z) + 1.0, ax - 7.4))
        d = smax(d, -85.0 - Z, 1.8)
        if fine and wood:
            d = engrave(d, np.abs(np.maximum(panel(Y, Z), 9.0 - ax)) - 0.24, 0.35)
        return d

    def panel(y, z):
        """Below 0 in the rough part of a side."""
        a = y - grip_middle(z)
        return np.maximum(np.maximum(z + 20.0 - 0.35 * a, -70.0 - z - 0.2 * a), np.abs(a + 0.6) - 15.6)

    def values(co):
        x, y, z = co.T
        a, t = (y - grip_middle(z)) * 0.95, z * 1.05
        if wood:
            k, m = math.sin(math.radians(32)), math.cos(math.radians(32))
            return {"pad_s": t * k + a * m + 145.0, "pad_t": t * k - a * m + 145.0,
                    "pad_m": smooth(-0.3, -0.7, panel(y, z)) * smooth(9.0, 9.6, np.abs(x))}
        # Around the grip as well as up it.
        turn = np.arctan2(np.maximum(np.abs(a) - 14.0, 0), np.maximum(np.abs(x) - 7.0, 1e-6))
        way = np.where(np.abs(a) < 14.0, np.abs(a), 14.0 + 8.0 * turn)
        way = np.where(np.abs(x) < 7.0, 14.0 + 4.0 * math.pi + 7.0 - np.abs(x), way) * np.sign(a)
        k = math.sqrt(0.5)
        return {"pad_s": (way + t) * k + 190.0, "pad_t": (way - t) * k + 190.0, "pad_m": smooth(-14, -16.5, z) * smooth(-80, -78, z)}
    return field, values


# ------------------------------------------------------------------ steel
def cylinder_parts(chambers, ring, radius, fluted):
    y0, y1 = 19.6, 62.4
    drum = lathe("drum", [(y0, 0), (y0, radius - 0.9), (y0 + 0.9, radius), (y1 - 2.0, radius), (y1, radius - 1.8), (y1, 0)], AXIS_Z, 40)
    cuts, rounds, noses = [], [], []
    for i in range(chambers):
        t = math.pi / 2 + 2 * math.pi * i / chambers
        x, z = ring * math.cos(t), AXIS_Z + ring * math.sin(t)
        cuts.append(lathe("chamber", [(40.0, 0), (40.0, 4.7), (80, 4.7)], z, 10, x))
        rounds.append(lathe("round", [(y0 - 1.1, 0), (y0 - 1.1, 2.1), (y0 - 0.9, 2.3), (y0 - 1.1, 2.5), (y0 - 1.1, 5.2), (y0 - 0.8, 5.5), (y0 + 0.4, 5.5), (y0 + 0.4, 0)], z, 10, x))
        noses.append(lathe("nose", [(41.0, 4.6), (51.0, 4.5), (54.4, 3.6), (56.4, 2.4), (56.4, 0)], z, 8, x))
        between = t + math.pi / chambers
        c, s = math.cos(between), math.sin(between)
        if fluted:
            r = radius + 2.3
            cuts.append(lathe("flute", [(33.0, 0), (34.2, 2.6), (37.2, 4.6), (41.0, 5.3), (80, 5.3)], AXIS_Z + r * s, 12, r * c))
        # Where the stop holds the drum.
        notch = box("notch", radius - 1.0, radius + 4, 25.0, 30.0, -2.1, 2.1)
        for v in notch.data.vertices:
            px, pz = v.co.x, v.co.z
            v.co.x, v.co.z = px * math.cos(t) - pz * math.sin(t), AXIS_Z + px * math.sin(t) + pz * math.cos(t)
        cuts.append(notch)
    boolean(drum, cuts)
    bevel(drum, 0.3, 1, 40)
    rod = lathe("rod", [(63.0, 0), (63.0, 2.9), (96.0, 2.9), (96.4, 4.1), (105.0, 4.1), (105.8, 3.4), (105.8, 0)], AXIS_Z, 14)
    return {"drum": [drum], "round": rounds, "nose": noses, "rod": [rod]}


def crane_parts():
    side = [(1.0, 8.3), (1.0, 27.8)] + arc(0, AXIS_Z, 8.4, -80, 200, 16) + [(-8.5, 30), (-8.9, 16), (-8.0, 8.9), (-6.6, 8.3)]
    return {"crane": [bevel(prism("crane", side, 64.8, 72.8, "y"), 0.4, 1)]}


def barrel_parts(bore_z, muzzle, slab, collar):
    """slab: flat sides and a heavy muzzle, else a round barrel over a full lug with an open rib."""
    end = muzzle - (13.0 if collar else 0.0)
    if slab:
        side = [(6.0, 27.0), (9.2, 30.2), (10.4, 36.0), (10.4, bore_z + 3.0), (8.6, 60.6), (6.6, 63.2), (6.6, 65.0)]
    else:
        side = arc(0, 35.4, 7.9, -78, 0, 4) + [(7.9, 41.6)] + arc(0, bore_z, 10.4, -34, 58, 6) + [(4.7, 61.2), (4.7, 65.6), (4.0, 66.3)]
    barrel = prism("barrel", side + [(-x, z) for x, z in side[::-1]], FRONT - 0.2, end, "y")
    cut_plane(barrel, (0, end - 13.0, 27.0), (0, 5.0, -5.2))
    cuts = [box("way", -20, 0.4, 60, 111, 31.4, 40.6), lathe("way_end", [(60, 5.2), (111, 5.2)], AXIS_Z, 16)]
    if slab:
        # Long hollows along the sides, ports on both sides of the front sight.
        cuts += [prism("hollow", [(s * 9.2, 40.2), (s * 8.7, 43.4), (s * 9.2, 46.6), (s * 20, 52.0), (s * 20, 34.8)], 124, 214, "y") for s in (1, -1)]
        for y in (243.0, 249.0):
            for s in (1, -1):
                cuts.append(box("port", *sorted((s * 3.2, s * 20)), y - 1.6, y + 1.6, bore_z + 2.5, bore_z + 9.0))
    else:
        cuts += [box("vent", -20, 20, y, y + 17.0, 61.8, 64.3) for y in (140.0, 163.0, 186.0)]
    if not collar:
        cuts += [lathe("bore", [(180, BORE_R), (muzzle + 5, BORE_R)], bore_z, 20), lathe("crown", [(muzzle - 1.2, BORE_R + 0.6), (muzzle + 3, BORE_R + 5.5)], bore_z, 20)]
    boolean(barrel, cuts)
    bevel(barrel, 0.6, 1)
    parts = {"barrel": [barrel]}
    if collar:
        parts["muzzle"] = [lathe("muzzle", [(end - 4.0, 0), (end - 4.0, 7.6), (muzzle - 1.0, 7.6), (muzzle, 6.8), (muzzle, 5.4), (muzzle - 0.8, BORE_R), (muzzle - 34, BORE_R), (muzzle - 34, 0)], bore_z, 24)]
        parts["collar"] = [lathe("collar", [(end + 0.4, 7.4), (end + 0.4, 8.8), (end + 1.2, 9.5), (end + 5.6, 9.5), (end + 6.1, 9.0), (end + 6.6, 9.5), (muzzle - 2.4, 9.5), (muzzle - 1.6, 8.7), (muzzle - 1.6, 7.4)], bore_z, 24)]
    return parts


def small_parts(front_y, rails):
    line = curve([
        (-13, 32, 1), (0.6, 34, 1), (2.4, 46, 1), (1.6, 57.6, 1), (-1.8, 62.0), (-7.4, 62.6), (-13.6, 65.6), (-20.6, 67.8), (-24.0, 66.2), (-19.0, 61.6),
        (-13.4, 56.6), (-11.0, 49.0), (-13.4, 40)], 3)
    hammer = prism("hammer", [tuple(p) for p in line], -3.8, 3.8)
    pad = prism("pad", [(-24.6, 66.0), (-23.0, 68.6), (-13.4, 66.6), (-13.6, 63.4)], -5.6, 5.6)
    boolean(pad, [box("rib", -9, 9, -22.4 + 2.0 * i, -21.4 + 2.0 * i, 67.6 - 0.42 * i, 80) for i in range(4)])
    trigger = bevel(prism("trigger", [tuple(p) for p in curve([
        (32, 6.4, 1), (45.8, 6.4, 1), (47.8, 0.6), (47.4, -5.0), (45.6, -10.0), (43.2, -13.6), (40.6, -13.4), (41.4, -9.0), (41.0, -3.6), (37.0, 0.8), (32, 2.0, 1)], 3)], -4.0, 4.0), 1.1, 2, 50)
    latch = prism("latch", [tuple(p) for p in curve([(-15.0, 25.4), (-16.2, 30.0), (-13.6, 34.2), (-6.0, 34.8), (1.4, 33.0), (2.6, 29.0), (-2.0, 26.0)], 3)], -12.8, -7.6)
    boolean(latch, [box("rib", -20, -12.0, -13.6 + 2.2 * i, -12.5 + 2.2 * i, 20, 40) for i in range(5)])
    base = bevel(box("rear_base", -4.6, 4.6, -7.4, 16.0, 65.0, 68.6), 0.5, 1)
    blade = box("rear_blade", -7.4, 7.4, -8.2, -5.0, 66.2, 73.2)
    boolean(blade, [box("notch", -1.7, 1.7, -20, 0, 70.0, 80)])
    bevel(blade, 0.35, 1)
    ramp = bevel(prism("ramp", [(front_y - 15.0, 64.4), (front_y - 12.4, 73.0), (front_y - 10.6, 73.2), (front_y, 66.2), (front_y, 64.4)], -1.8, 1.8), 0.3, 1)
    insert = box("insert", -1.5, 1.5, front_y - 13.2, front_y - 10.0, 69.0, 72.4)
    screws = [lathe("pin", [(7.0, 0), (7.0, r), (8.9, r), (8.9, 0)], z, 14, y, "x") for y, z, r in ((58.0, 8.6, 2.2), (12.6, 9.4, 2.2), (-20.6, 21.0, 2.2))]
    screws.append(lathe("pin", [(-8.9, 0), (-8.9, 1.7), (-7.0, 1.7), (-7.0, 0)], 7.6, 12, 41.0, "x"))
    y0, y1, foot, below = rails
    return {"hammer": [bevel(hammer, 0.5, 1, 40), bevel(pad, 0.4, 1, 40)], "trigger": [trigger], "latch": [bevel(latch, 0.8, 1, 40)], "sight": [base, blade, ramp],
            "insert": [insert], "pin": screws, "rail": [rail("rail", y0, y1, foot, 1, 10.0), rail("rail_low", 75.0, 113.0, below, -1, 12.0)]}


def gun(ID, chambers, ring, radius, muzzle, fluted, slab, collar, flare, fingers, wood, rails, front_y, marks, materials):
    """Everything parts.py and bake.py ask of a gun."""
    bore_z = AXIS_Z + ring
    outline = grip_outline(flare)
    field, values = grips(outline, flare, fingers, wood)
    sockets = {"top": (0, 105.0, rails[2] + 7.8), "under": (0, 94.0, rails[3] - 7.8)}
    if collar:
        sockets["muzzle"] = (0, muzzle, bore_z)

    def solids():
        return {"drum": cylinder_parts(chambers, ring, radius, fluted), "crane": crane_parts(), "barrel": barrel_parts(bore_z, muzzle, slab, collar),
                "small": small_parts(front_y, rails)}

    def unseen(name, p):
        x, y, z = p
        if name == "frame":
            return z < 1 and y < 20 and line_distance(outline, np.float64(y), np.float64(z)) < -1.5
        if name == "grips":
            return abs(x) < 7.8 and line_distance(BODY, np.float64(y), np.float64(z)) < -0.6
        if name.startswith("drum_nose"):
            return y < 50
        return name == "small_hammer" and y > -9 and z < 50

    return dict(
        ID=ID, BORE=(bore_z, BORE_R, muzzle), SOCKETS=sockets, MARKS_CORNER=(60.0, -40.0), MARKS_BESIDE=7.0, MARKS=marks, materials=materials, solids=solids, unseen=unseen,
        SOFTS=[Soft("frame", "steel", frame_field, (-22.5, -30, -21.5), (22.5, 75, 68), 2900),
               Soft("grips", "grip", field, (-18.5, -53, -87.5), (18.5, 30.5, 22), 1200, values=values)],
        ONLY_BAKED={"frame": "pin"},
        SEES={"frame": ["small", "grips", "crane"], "grips": ["frame", "small"], "small": ["frame", "grips", "barrel"], "crane": ["frame"], "barrel": ["small"], "drum": ["drum"]},
        WEARS={"drum": "drum", "round": "brass", "nose": "copper", "rod": "drum", "crane": "steel", "barrel": "barrel", "muzzle": "barrel", "collar": "black", "hammer": "bright",
               "trigger": "bright", "latch": "black", "sight": "black", "insert": "insert", "pin": "bright", "rail": "black"},
    )


def finishes(material, steel, drum, bright, grip):
    """The materials: steel, drum and bright are (base, rough, metal, edge, more); grip a finished one."""
    def made(name, kind, **more):
        base, rough, metal, edge, extra = kind
        return material(name, base, rough, metal, edge, max(rough - 0.10, 0.20), 1.0, 0.62, 0.45, **{**extra, **more})
    shine = (0.42, 0.415, 0.40)
    return {
        "steel": made("steel", steel), "barrel": made("barrel", steel, marks=True, bore=True), "drum": made("drum", drum), "bright": made("bright", bright), "grip": grip,
        "black": material("black", (0.045, 0.046, 0.049), 0.46, 0.88, shine, 0.28, 1.0, 0.70, 0.4, dust=0.4),
        "brass": material("brass", (0.62, 0.42, 0.16), 0.32, 1.0, (0.75, 0.56, 0.26), 0.25, 1.0, 0.4, 0.3, dust=0.25),
        "copper": material("copper", (0.50, 0.23, 0.12), 0.36, 1.0, (0.62, 0.34, 0.20), 0.30, 1.0, 0.3, 0.3, dust=0.2),
        "insert": material("insert", (0.62, 0.035, 0.018), 0.45, 0.0, (0.62, 0.05, 0.03), 0.45, 0.0, 0.0, dust=0.0, smears=0.02),
    }
