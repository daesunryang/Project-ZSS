"""Step 2 environment pilot: roofs (branch art-real-env).

Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_roofs.py

Writes assets/models/realpilot/env/buildings/roof_*.glb and villa_parapet.glb.

A roof is a UNIT piece (1 x 1 footprint, origin at the eaves) which the game scales by
(width, rise, depth) metres, so every thickness here is a fraction: X of 4 to 20 m, Y (depth)
of 4 to 14 m, Z of 0.75 to 2.45 m on gables and exactly 1 m on flat roofs and the trailer.
The roof texture is projected in metres by the game after that scale; only the shape and the
vertex colours (moss, streaks, puddles, rust) are made here.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import realpilot_env_common as common
from mathutils import Vector
from realpilot_env_common import Parts, WHITE

ROOF_TRIANGLES = 2500
PARAPET_TRIANGLES = 600

MOSS = (0.60, 0.76, 0.42)
RUST = (0.74, 0.47, 0.30)
SOOT = (0.58, 0.57, 0.55)
GUTTER = (0.50, 0.52, 0.55)
SOFFIT = (0.62, 0.62, 0.62)
LOUVRE_DARK = (0.20, 0.20, 0.20)
LOUVRE_LIGHT = (0.55, 0.55, 0.55)


# ------------------------------------------------------------ small helpers

def _hash(ix, iy, seed):
    n = (ix * 374761393 + iy * 668265263 + seed * 362437) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise(x, y, seed=0):
    """Smooth value noise, 0 to 1."""
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _hash(ix, iy, seed), _hash(ix + 1, iy, seed)
    c, d = _hash(ix, iy + 1, seed), _hash(ix + 1, iy + 1, seed)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy


def clamp(value, low=0.0, high=1.0):
    return max(low, min(high, value))


def step(low, high, value):
    t = clamp((value - low) / (high - low))
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def mul(a, b):
    return tuple(x * y for x, y in zip(a, b))


def grey(value):
    return (value, value, value)


def face(parts, points, key, want, color=WHITE):
    """One polygon whose normal is turned towards `want`."""
    normal = Vector((0, 0, 0))
    for i, a in enumerate(points):
        b = points[(i + 1) % len(points)]
        normal += Vector(((a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])))
    if normal.dot(Vector(want)) < 0:
        points = list(reversed(points))
    parts.add(points, [tuple(range(len(points)))], key, color)


def sweep(parts, profile, key, color=WHITE, x0=-0.5, x1=0.5, steps=1, closed=True, caps=True, inside=None, colors=None):
    """Sweep a (y, z) profile along X. Faces look away from `inside` (default: the profile centre).

    colors: optional colour per profile segment.
    """
    if inside is None:
        inside = (sum(p[0] for p in profile) / len(profile), sum(p[1] for p in profile) / len(profile))
    count = len(profile) if closed else len(profile) - 1
    for i in range(count):
        a, b = profile[i], profile[(i + 1) % len(profile)]
        middle = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        edge = (b[0] - a[0], b[1] - a[1])
        out = (-edge[1], edge[0])
        if out[0] * (middle[0] - inside[0]) + out[1] * (middle[1] - inside[1]) < 0:
            out = (-out[0], -out[1])
        shade = colors[i] if colors else color
        for s in range(steps):
            left = x0 + (x1 - x0) * s / steps
            right = x0 + (x1 - x0) * (s + 1) / steps
            face(parts, [(left, *a), (right, *a), (right, *b), (left, *b)], key, (0, *out), shade)
    if caps:
        for x, way in ((x0, -1), (x1, 1)):
            face(parts, [(x, *p) for p in profile], key, (way, 0, 0), color)


def grid(parts, key, x0, x1, y0, y1, height, nx, ny, color=WHITE):
    """A flat (or `height(x, y)`) top surface split into nx * ny quads, looking up."""
    z = height if callable(height) else (lambda _x, _y: height)
    for i in range(nx):
        for j in range(ny):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            ya, yb = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
            face(parts, [(xa, ya, z(xa, ya)), (xb, ya, z(xb, ya)), (xb, yb, z(xb, yb)), (xa, yb, z(xa, yb))],
                 key, (0, 0, 1), color)


def ring(parts, a, b, key, want, color=WHITE):
    """Four trapezoids between two centred rectangles a and b: (inset from the unit edge, z)."""
    def corners(inset, z):
        h = 0.5 - inset
        return [(-h, -h, z), (h, -h, z), (h, h, z), (-h, h, z)]
    outer, inner = corners(*a), corners(*b)
    sides = [(0, -1, 0), (1, 0, 0), (0, 1, 0), (-1, 0, 0)]
    for i in range(4):
        j = (i + 1) % 4
        if want == "out":
            direction = sides[i]
        elif want == "in":
            direction = tuple(-v for v in sides[i])
        else:
            direction = (0, 0, 1 if want == "up" else -1)
        face(parts, [outer[i], outer[j], inner[j], inner[i]], key, direction, color)


def lidded_box(parts, x, y, base, top, size, key, lid_key, lid=0.035, lip=0.008, color=WHITE, lid_color=WHITE):
    """A curb with a slightly wider lid on top (roof hatch, vent box)."""
    sx, sy = size
    body = top - lid
    parts.box((x, y, (base + body) / 2), (sx, sy, body - base), key, color)
    parts.box((x, y, top - lid / 2), (sx + lip * 2, sy + lip * 2, lid), lid_key, lid_color)


# ------------------------------------------------------------ gable roofs

EAVE_Y = 0.501        # outer face of the gutter (the Style A bound)
FASCIA_Y = 0.487
FASCIA_IN_Y = 0.479
TILE_Y = 0.494        # lower edge of the covering, over the gutter
EAVE_Z = 0.050
RIDGE_Z = 0.985
TOP_Z = 1.015
LOW_Z = -0.022
BARGE = 0.070         # barge board height, a fraction of the rise
GABLE_X = 0.478       # the closed gable end sits a little inside the verge
SLOPE_NX = 16
SLOPE_NY = 6


def slope_z(y):
    return EAVE_Z + (TILE_Y - abs(y)) / TILE_Y * (RIDGE_Z - EAVE_Z)


def gable(key, cap_color, moss):
    p = Parts()
    for side in (-1, 1):
        # Covering: a grid so that moss and streaks can vary over the slope.
        for i in range(SLOPE_NX):
            for j in range(SLOPE_NY):
                xa, xb = -0.5 + i / SLOPE_NX, -0.5 + (i + 1) / SLOPE_NX
                ya, yb = side * TILE_Y * (1 - j / SLOPE_NY), side * TILE_Y * (1 - (j + 1) / SLOPE_NY)
                face(p, [(xa, ya, slope_z(ya)), (xb, ya, slope_z(ya)), (xb, yb, slope_z(yb)), (xa, yb, slope_z(yb))],
                     key, (0, 0, 1))
        # Lower edge of the covering, hanging over the gutter.
        face(p, [(-0.5, side * TILE_Y, EAVE_Z - 0.014), (0.5, side * TILE_Y, EAVE_Z - 0.014),
                 (0.5, side * TILE_Y, EAVE_Z), (-0.5, side * TILE_Y, EAVE_Z)], key, (0, side, 0), grey(0.7))
        # Gutter: outer face, bottom and a dark trough.
        y0, y1 = side * FASCIA_Y, side * EAVE_Y
        sweep(p, [(y0, 0.0), (y1, 0.0), (y1, 0.034), (y0, 0.034)], "trim", GUTTER, closed=False,
              inside=(side * 0.494, 0.017))
        face(p, [(-0.5, y0, 0.027), (0.5, y0, 0.027), (0.5, y1, 0.027), (-0.5, y1, 0.027)], "trim", (0, 0, 1), grey(0.22))
        # Fascia board below the gutter.
        yi = side * FASCIA_IN_Y
        sweep(p, [(y0, 0.0), (y0, LOW_Z), (yi, LOW_Z), (yi, 0.0)], "trim", closed=False, caps=True,
              inside=(side * 0.483, 0.0))
        # Verges: barge board (outer face and the soffit behind it) on both ends.
        for end in (-1, 1):
            x = end * 0.5
            face(p, [(x, side * TILE_Y, EAVE_Z - BARGE), (x, 0, RIDGE_Z - BARGE), (x, 0, RIDGE_Z), (x, side * TILE_Y, EAVE_Z)],
                 "trim", (end, 0, 0))
            face(p, [(x, side * TILE_Y, EAVE_Z - BARGE), (x, 0, RIDGE_Z - BARGE),
                     (end * GABLE_X, 0, RIDGE_Z - BARGE), (end * GABLE_X, side * TILE_Y, EAVE_Z - BARGE)],
                 "trim", (0, 0, -1), SOFFIT)
    # Underside, as the Style A piece has.
    face(p, [(-0.5, -FASCIA_IN_Y, 0), (0.5, -FASCIA_IN_Y, 0), (0.5, FASCIA_IN_Y, 0), (-0.5, FASCIA_IN_Y, 0)],
         "trim", (0, 0, -1), SOFFIT)
    # Closed gable ends with an attic vent.
    base = TILE_Y * (1 - (BARGE - EAVE_Z) / (RIDGE_Z - EAVE_Z))
    for end in (-1, 1):
        x = end * GABLE_X
        face(p, [(x, -base, 0), (x, base, 0), (x, 0, RIDGE_Z - BARGE)], "siding", (end, 0, 0))
        front = x + end * 0.004
        for y, z, sy, sz in ((0, 0.305, 0.10, 0.03), (0, 0.555, 0.10, 0.03), (-0.043, 0.43, 0.014, 0.22), (0.043, 0.43, 0.014, 0.22)):
            p.box((x + end * 0.002, y, z), (0.004, sy, sz), "trim")
        for slat in range(6):
            low, high = 0.32 + slat * 0.22 / 6, 0.32 + (slat + 1) * 0.22 / 6
            face(p, [(front - end * 0.003, -0.036, low), (front - end * 0.003, 0.036, low),
                     (front - end * 0.003, 0.036, high), (front - end * 0.003, -0.036, high)],
                 "trim", (end, 0, 0), LOUVRE_DARK if slat % 2 == 0 else LOUVRE_LIGHT)
    # Ridge cap.
    wide, near = 0.045, 0.020
    cap = [(-wide, slope_z(wide)), (-wide, slope_z(wide) + 0.012), (-near, slope_z(near) + 0.034), (0, TOP_Z),
           (near, slope_z(near) + 0.034), (wide, slope_z(wide) + 0.012), (wide, slope_z(wide))]
    sweep(p, cap, key, cap_color, steps=8, closed=False, caps=False, inside=(0, 0.9))
    for x, end in ((-0.5, -1), (0.5, 1)):
        for half in (-1, 1):
            face(p, [(x, half * wide, slope_z(wide)), (x, half * wide, slope_z(wide) + 0.012),
                     (x, half * near, slope_z(near) + 0.034), (x, 0, TOP_Z), (x, 0, RIDGE_Z)], key, (end, 0, 0), cap_color)

    def colour(point, normal, material, base_colour):
        x, y, z = point
        if material == key and normal.z > 0.2:
            t = clamp((z - EAVE_Z) / (RIDGE_Z - EAVE_Z))
            shade = 0.86 + 0.14 * noise(x * 5.0, y * 4.0 + 3.0, 1)
            # Dark run-off streaks below the ridge.
            streak = step(0.45, 1.0, t) * step(0.35, 0.8, noise(x * 9.0, t * 1.5, 2))
            shade *= 1.0 - 0.34 * streak
            # Moss in the lower courses, thicker on the north slope (+Y in Blender).
            north = 1.0 if y > 0 else 0.4
            low = step(0.62, 0.0, t) * (0.25 + 0.75 * noise(x * 7.0, t * 3.0 + (9.0 if y > 0 else 0.0), 3))
            patch = step(0.55, 0.85, noise(x * 4.0 + 5.0, t * 2.5, 4)) * (0.8 if y > 0 else 0.15)
            green = clamp((low + patch) * north * moss)
            return mul(mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade * 1.05)), green)), WHITE)
        if material == "siding":
            return mul(base_colour, grey(0.95 - 0.30 * step(0.2, 1.0, z)))
        if material == "trim" and abs(normal.x) > 0.9 and abs(x) > 0.49:
            # Barge boards: water marks towards the eaves.
            return mul(base_colour, grey(0.80 + 0.2 * noise(y * 9.0, z * 3.0, 5)))
        if material == "trim" and abs(normal.y) > 0.9:
            return mul(base_colour, grey(0.72 + 0.28 * noise(x * 11.0, z * 2.0, 6)))
        return base_colour

    return common.make_object("roof", p, colour)


# ------------------------------------------------------------ flat roofs

KERB = 0.026
FIELD_Z = 0.125
FLAT_TOP = 0.22


def tar_colour(field_z, moss=1.0):
    def colour(point, normal, material, base_colour):
        x, y, z = point
        if material == "roof_tar" and normal.z > 0.5:
            edge = min(0.5 - abs(x), 0.5 - abs(y))
            shade = 0.90 + 0.10 * noise(x * 3.0, y * 3.0, 11)
            # Standing-water patches and dirt washed against the kerb.
            shade *= 1.0 - 0.36 * step(0.60, 0.78, noise(x * 4.5 + 2.0, y * 4.5, 12))
            shade *= 1.0 - 0.22 * step(0.10, 0.03, edge)
            green = moss * step(0.12, 0.04, edge) * step(0.45, 0.75, noise(x * 8.0, y * 8.0, 13)) * (1.0 if y > 0 else 0.5)
            return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade)), clamp(green)))
        if material == "concrete" and abs(normal.z) < 0.5:
            # Run-off stains down the outside band.
            along = x if abs(normal.y) > 0.5 else y
            stain = step(0.45, 0.8, noise(along * 12.0, 0.0, 14)) * step(0.0, FLAT_TOP, z)
            return mul(base_colour, grey(0.95 - 0.30 * stain))
        return base_colour
    return colour


def flat_shell(p, top=FLAT_TOP, field=FIELD_Z, cells=12):
    """Tar field inside a low kerb with a coping; outer band in concrete."""
    under = top - 0.035
    ring(p, (0.004, 0.0), (0.004, under), "concrete", "out", grey(0.86))
    ring(p, (0.004, under), (0.0, under), "concrete", "down", grey(0.6))
    ring(p, (0.0, under), (0.0, top), "concrete", "out")
    ring(p, (0.0, top), (KERB, top), "concrete", "up")
    ring(p, (KERB, top), (KERB, field + 0.045), "concrete", "in", grey(0.8))
    ring(p, (KERB, field + 0.045), (KERB + 0.02, field), "roof_tar", "up", grey(0.8))
    half = 0.5 - KERB - 0.02
    grid(p, "roof_tar", -half, half, -half, half, field, cells, cells)
    face(p, [(-0.496, -0.496, 0), (0.496, -0.496, 0), (0.496, 0.496, 0), (-0.496, 0.496, 0)], "concrete", (0, 0, -1), grey(0.6))


def roof_flat():
    p = Parts()
    flat_shell(p)
    # Roof hatch and two low vents.
    lidded_box(p, 0.24, 0.20, FIELD_Z, FLAT_TOP, (0.085, 0.11), "concrete", "trim", lid=0.03, lid_color=GUTTER)
    for x, y in ((-0.28, -0.22), (-0.20, 0.27)):
        lidded_box(p, x, y, FIELD_Z, 0.205, (0.022, 0.03), "concrete", "trim", lid=0.025, lip=0.005, lid_color=mul(GUTTER, RUST))
    return common.make_object("roof", p, tar_colour(FIELD_Z))


def roof_apartment():
    p = Parts()
    flat_shell(p)
    for x, y in ((-0.27, -0.21), (0.23, 0.24)):
        lidded_box(p, x, y, FIELD_Z, 0.308, (0.10, 0.09), "concrete", "trim", lid=0.04, lip=0.011, lid_color=GUTTER)
    # Stair-head hatch and a pipe run.
    lidded_box(p, 0.03, 0.02, FIELD_Z, FLAT_TOP, (0.13, 0.095), "concrete", "trim", lid=0.03, lid_color=mul(GUTTER, RUST))
    p.box((-0.12, 0.30, FIELD_Z + 0.03), (0.42, 0.012, 0.035), "trim", GUTTER)
    return common.make_object("roof", p, tar_colour(FIELD_Z))


VILLA_TOP = 0.1505


def roof_villa():
    """A walkable terrace slab; the parapets are separate pieces on its edge."""
    p = Parts()
    tar = VILLA_TOP - 0.006
    ring(p, (0.0, 0.0), (0.0, VILLA_TOP), "concrete", "out", grey(0.86))
    ring(p, (0.0, VILLA_TOP), (0.06, VILLA_TOP), "concrete", "up")
    ring(p, (0.06, VILLA_TOP), (0.06, tar), "concrete", "in", grey(0.7))
    # Felt on both sides of a paver walkway down the middle.
    for x0, x1 in ((-0.44, -0.11), (0.11, 0.44)):
        grid(p, "roof_tar", x0, x1, -0.44, 0.44, tar, 5, 10)
    grid(p, "concrete", -0.11, 0.11, -0.44, 0.44, VILLA_TOP, 2, 10, grey(0.92))
    for x, way in ((-0.11, -1), (0.11, 1)):
        face(p, [(x, -0.44, tar), (x, 0.44, tar), (x, 0.44, VILLA_TOP), (x, -0.44, VILLA_TOP)], "concrete", (way, 0, 0), grey(0.7))
    face(p, [(-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0)], "concrete", (0, 0, -1), grey(0.6))
    tar_fn = tar_colour(tar, moss=0.8)

    def colour(point, normal, material, base_colour):
        if material == "concrete" and normal.z > 0.5:
            x, y, _z = point
            shade = 0.82 + 0.18 * noise(x * 6.0, y * 6.0, 15)
            shade *= 1.0 - 0.25 * step(0.6, 0.8, noise(x * 5.0 + 1.0, y * 5.0, 16))
            return mul(base_colour, grey(shade))
        return tar_fn(point, normal, material, base_colour)

    return common.make_object("roof", p, colour)


def villa_parapet():
    """A 1 m run of low brick parapet with a concrete coping, centred on the terrace edge.

    Blender -Y is the outside (Godot +Z), where the Style A piece has its brick band.
    """
    p = Parts()
    low, mid, top = 0.144, 0.327, 0.387
    sweep(p, [(-0.064, low), (0.064, low), (0.064, mid), (-0.064, mid)], "brick")
    # Projecting soldier course on the outside.
    sweep(p, [(-0.0785, 0.1775), (-0.064, 0.1775), (-0.064, 0.2265), (-0.0785, 0.2265)], "brick", grey(0.78))
    # Coping with chamfered top edges.
    sweep(p, [(-0.073, mid), (0.073, mid), (0.073, top - 0.014), (0.059, top), (-0.059, top), (-0.073, top - 0.014)],
          "concrete")

    def colour(point, normal, material, base_colour):
        x, y, z = point
        if material == "brick":
            shade = 0.9 + 0.1 * noise(x * 6.0, z * 20.0, 21)
            # Damp under the coping and green at the foot.
            shade *= 1.0 - 0.22 * step(mid - 0.07, mid, z)
            green = step(low + 0.08, low, z) * (0.3 + 0.7 * noise(x * 9.0, 1.0, 22))
            return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade)), clamp(green * 0.7)))
        if material == "concrete":
            shade = 0.86 + 0.14 * noise(x * 8.0, y * 30.0, 23)
            return mul(base_colour, grey(shade * (0.85 if abs(normal.z) < 0.3 else 1.0)))
        return base_colour

    return common.make_object("parapet", p, colour)


# ------------------------------------------------------------ trailer roof

TRAILER_LOW = 0.007
TRAILER_RAIL = 0.087
TRAILER_CROWN = 0.236
TRAILER_TOP = 0.285
ARCH_HALF = 0.490
ARCH_STEPS = 12
SEAMS = 8


def arch_z(y):
    u = min(1.0, abs(y) / ARCH_HALF)
    return TRAILER_RAIL + 0.012 + (TRAILER_CROWN - TRAILER_RAIL - 0.012) * (1.0 - u ** 2.4)


def roof_trailer():
    p = Parts()
    key = "metal_siding"
    ys = [-ARCH_HALF + 2 * ARCH_HALF * i / ARCH_STEPS for i in range(ARCH_STEPS + 1)]
    # Bowed sheet-metal skin.
    for i in range(SEAMS * 2):
        xa, xb = -0.5 + i / (SEAMS * 2), -0.5 + (i + 1) / (SEAMS * 2)
        for ya, yb in zip(ys, ys[1:]):
            face(p, [(xa, ya, arch_z(ya)), (xb, ya, arch_z(ya)), (xb, yb, arch_z(yb)), (xa, yb, arch_z(yb))], key, (0, 0, 1))
    # Drip rails along both long edges and the closed underside.
    for side in (-1, 1):
        a, b = side * 0.5, side * ARCH_HALF
        sweep(p, [(b, arch_z(b)), (b, TRAILER_RAIL), (a, TRAILER_RAIL), (a, TRAILER_LOW)], key, grey(0.82),
              closed=False, caps=False, inside=(side * 0.3, 0.05))
    face(p, [(-0.5, -0.5, TRAILER_LOW), (0.5, -0.5, TRAILER_LOW), (0.5, 0.5, TRAILER_LOW), (-0.5, 0.5, TRAILER_LOW)],
         key, (0, 0, -1), grey(0.6))
    # End walls of the bow.
    outline = [(-0.5, TRAILER_LOW), (-0.5, TRAILER_RAIL), (-ARCH_HALF, TRAILER_RAIL)]
    outline += [(y, arch_z(y)) for y in ys]
    outline += [(ARCH_HALF, TRAILER_RAIL), (0.5, TRAILER_RAIL), (0.5, TRAILER_LOW)]
    for x, way in ((-0.5, -1), (0.5, 1)):
        face(p, [(x, y, z) for y, z in outline], key, (way, 0, 0), grey(0.85))
    # Standing seams across the roof.
    seam_w, seam_h = 0.004, 0.03
    for seam in range(1, SEAMS):
        x = -0.5 + seam / SEAMS
        for ya, yb in zip(ys, ys[1:]):
            za, zb = arch_z(ya), arch_z(yb)
            face(p, [(x - seam_w, ya, za + seam_h), (x + seam_w, ya, za + seam_h),
                     (x + seam_w, yb, zb + seam_h), (x - seam_w, yb, zb + seam_h)], key, (0, 0, 1), grey(0.9))
            for way in (-1, 1):
                xs = x + way * seam_w
                face(p, [(xs, ya, za), (xs, yb, zb), (xs, yb, zb + seam_h), (xs, ya, za + seam_h)], key, (way, 0, 0), grey(0.7))
    # Roof vent and a flue stub.
    lidded_box(p, -0.17, 0.07, arch_z(0.07) - 0.01, TRAILER_TOP, (0.045, 0.13), key, key, lid=0.02, lip=0.004,
               color=grey(0.75), lid_color=grey(0.9))
    p.box((0.21, -0.12, 0.24), (0.014, 0.045, 0.07), key, grey(0.7))

    def colour(point, normal, material, base_colour):
        x, y, z = point
        if normal.z < 0.2:
            vertical = 0.78 + 0.22 * noise(x * 14.0, y * 5.0, 31)
            return mul(base_colour, mix(grey(vertical), RUST, 0.55 * step(0.5, 0.8, noise(x * 10.0, y * 6.0, 32))))
        edge = abs(y) / 0.5
        seam = abs(((x + 0.5) * SEAMS + 0.5) % 1.0 - 0.5)
        amount = step(0.58, 0.84, noise(x * 9.0, y * 4.0, 33))
        amount = max(amount, step(0.65, 1.0, edge) * (0.25 + 0.75 * noise(x * 13.0, 2.0, 34)))
        amount = max(amount, step(0.10, 0.02, seam) * step(0.35, 0.7, noise(x * 3.0, y * 7.0, 35)))
        shade = 0.90 + 0.10 * noise(x * 6.0, y * 3.0, 36)
        # Dirt drawn down towards the rails.
        shade *= 1.0 - 0.22 * step(0.3, 1.0, edge) * noise(x * 24.0, 0.0, 37)
        return mul(base_colour, mix(grey(shade), mul(RUST, grey(shade)), clamp(amount * 0.85)))

    return common.make_object("roof", p, colour, smooth_angle=math.radians(25))


# ------------------------------------------------------------ table

MODELS = [
    ("buildings/roof_gable", lambda: gable("roof_tile", grey(0.80), 1.0), ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_gable_slate", lambda: gable("roof_slate", (0.66, 0.68, 0.72), 0.75), ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_flat", roof_flat, ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_apartment", roof_apartment, ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_villa", roof_villa, ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_trailer", roof_trailer, ROOF_TRIANGLES, "xyz"),
    ("buildings/villa_parapet", villa_parapet, PARAPET_TRIANGLES, "xyz"),
]


def main():
    common.reset_scene()
    lines = []
    for asset, build, budget, exact in MODELS:
        obj = build()
        lines.append(common.export(obj, asset, budget, exact_axes=exact))
        common.remove(obj)
    print("\n".join("[realpilot_env_roofs] " + line for line in lines))


if __name__ == "__main__":
    main()
