"""Step 2 environment pilot: roofs (branch art-real-env).

Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_roofs.py

Writes assets/models/realpilot/env/buildings/roof_*.glb and villa_parapet.glb.

A roof is a UNIT piece (1 x 1 footprint, origin at the eaves) which the game scales by
(width, rise, depth) metres: X of 4 to 20 m, Y (depth) of 4 to 14 m, Z of 0.75 to 2.45 m on
gables and exactly 1 m on flat roofs and the trailer. The slopes and the roof field are plain
scaled geometry. Everything with a real size (ridge cap, gutter, fascia, barge boards, the gable
wall, kerbs, copings, hatches, vents, seams) is made of ANCHORS that scale with the roof plus
OFFSETS in metres which the game adds after the scale (common.write_metric_offsets), so it has
the same size on a 4 m shed and on a 20 m house. Offsets never point out of the unit footprint
sideways: roof parts of a cut footprint touch each other there.

A piece is modelled at one house size (its DESIGN scale); the mesh normals are those of that
size, which is exact for upright and level faces and a few degrees off for tilted ones.
The roof texture is projected in metres by the game; only the shape and the vertex colours
(moss, streaks, puddles, rust) are made here.
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import realpilot_env_common as common
from mathutils import Vector
from realpilot_env_common import Parts, WHITE

ROOF_TRIANGLES = 400
PARAPET_TRIANGLES = 60

MOSS = (0.60, 0.76, 0.42)
RUST = (0.74, 0.47, 0.30)
GUTTER = (0.50, 0.52, 0.55)
SOFFIT = (0.62, 0.62, 0.62)
LOUVRE_DARK = (0.20, 0.20, 0.20)
LOUVRE_LIGHT = (0.62, 0.62, 0.62)

# EAVE_OVERHANG_M of scripts/presentation/building_decor_layout.gd: the roof of a house without
# cut-outs is this much wider than its walls on every side.
OVERHANG_M = 0.19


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


def sweep(parts, profile, key, color=WHITE, x0=-0.5, x1=0.5, closed=True, caps=True, inside=None):
    """Sweep a (y, z) profile along X. Faces look away from `inside` (default: the profile centre)."""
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
        face(parts, [(x0, *a), (x1, *a), (x1, *b), (x0, *b)], key, (0, *out), color)
    if caps:
        for x, way in ((x0, -1), (x1, 1)):
            face(parts, [(x, *p) for p in profile], key, (way, 0, 0), color)


def _point_key(point):
    return tuple(round(c, 6) for c in Vector(point))


class MetricParts(Parts):
    """Parts whose points may be `anchor + offset in metres`, modelled at one house size."""

    def __init__(self, design):
        super().__init__()
        self.design = design      # metres (X, Y, Z) of the roof this piece is modelled at
        self.metric = {}

    def m(self, anchor, offset):
        """The point at the design size; remembered so that finish() can split it again."""
        point = tuple(a + o / s for a, o, s in zip(anchor, offset, self.design))
        if any(abs(o) > 1e-9 for o in offset):
            key = _point_key(point)
            entry = (tuple(float(a) for a in anchor), tuple(float(o) for o in offset))
            known = self.metric.setdefault(key, entry)
            if any(abs(x - y) > 1e-6 for x, y in zip(known[0] + known[1], entry[0] + entry[1])):
                raise ValueError(f"two different metric points share {key}: {known} / {entry}")
        return point

    def prop(self, anchor, center, size, low, high, key, color=WHITE, top_color=None, limit=None, top=True):
        """An upright box of a real size around ONE anchor point (x, y): hatches, vents, pipes.

        center, size: metres from the anchor / metres across (x, y). low, high: heights. The
        anchors stay at or below `limit` (the Style A bound); the rest of the height is offset.
        """
        def corner(dx, dy, z):
            base = z if limit is None else min(z, limit)
            return self.m((anchor[0], anchor[1], base), (center[0] + dx * size[0] / 2, center[1] + dy * size[1] / 2, z - base))
        ring = ((-1, -1), (1, -1), (1, 1), (-1, 1))
        for i in range(4):
            a, b = ring[i], ring[(i + 1) % 4]
            want = (a[0] + b[0], a[1] + b[1], 0)
            face(self, [corner(*a, low), corner(*b, low), corner(*b, high), corner(*a, high)], key, want, color)
        if top:
            face(self, [corner(*c, high) for c in ring], key, (0, 0, 1), top_color or color)


def finish(obj, parts):
    """Split the metric points into anchor + offset and keep the normals of the design size."""
    mesh = obj.data
    normals = [tuple(n.vector) for n in mesh.corner_normals]
    used = set()

    def offset_of(point, _normal, _key):
        key = _point_key(point)
        if key in parts.metric:
            used.add(key)
        return parts.metric.get(key)

    common.write_metric_offsets(obj, offset_of)
    if len(used) != len(parts.metric):
        raise ValueError(f"{obj.name}: {len(parts.metric) - len(used)} metric points were lost")
    # Faces whose anchors fall on one line have no area any more, so the normals are stored as
    # free vectors (the encoded kind needs a face to lean on).
    old = mesh.attributes.get("custom_normal")
    if old is not None:
        mesh.attributes.remove(old)
    free = mesh.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER")
    free.data.foreach_set("vector", [c for n in normals for c in n])
    mesh.update()
    return obj


# ------------------------------------------------------------ gable roofs

GABLE_DESIGN = (8.38, 6.38, 1.34)   # a 8 x 6 m house with its overhang; rise = depth * 0.21
BOX_Y = 0.501         # the Style A bound in depth
EAVE_Z = 0.06         # lower edge of the covering, a fraction of the rise
RIDGE_Z = 1.015
LOW_Z = -0.022
PITCH = GABLE_DESIGN[2] * (RIDGE_Z - EAVE_Z) / (GABLE_DESIGN[1] * BOX_Y)   # 0.40; the game gives 0.34 to 0.42
SLOPE_NX = 10
SLOPE_NY = 4
TILE_IN_M = 0.07      # the covering stops this far inside the gutter's outer face
GUTTER_M = 0.11       # gutter width
GUTTER_LOW_M = -0.10
GUTTER_TOP_M = -0.01
FASCIA_M = 0.135      # inner face of the fascia board, from the roof edge
FASCIA_LOW_M = -0.17
BARGE_M = 0.16        # barge board height
BARGE_UP_M = 0.012
BARGE_THICK_M = 0.03
GABLE_DROP_M = 0.12   # top of the gable wall below the covering
CAP_PROFILE_M = [(-0.11, -0.055), (-0.11, -0.012), (-0.05, 0.032), (0.0, 0.046),
                 (0.05, 0.032), (0.11, -0.012), (0.11, -0.055)]


def slope_z(y):
    return EAVE_Z + (BOX_Y - abs(y)) / BOX_Y * (RIDGE_Z - EAVE_Z)


def gable(key, cap_color, moss):
    p = MetricParts(GABLE_DESIGN)
    m = p.m
    for side in (-1, 1):
        def eave(x, down=0.0):
            # On the slope plane, a little inside the roof edge so that the gutter shows from above.
            return m((x, side * BOX_Y, EAVE_Z), (0, -side * TILE_IN_M, TILE_IN_M * PITCH - down))

        def row(x, j):
            if j == 0:
                return eave(x)
            y = side * BOX_Y * (1 - j / SLOPE_NY)
            return (x, y, slope_z(y))

        # Covering: a coarse grid so that moss and streaks can vary over the slope.
        for i in range(SLOPE_NX):
            xa, xb = -0.5 + i / SLOPE_NX, -0.5 + (i + 1) / SLOPE_NX
            for j in range(SLOPE_NY):
                face(p, [row(xa, j), row(xb, j), row(xb, j + 1), row(xa, j + 1)], key, (0, 0, 1))
        face(p, [eave(-0.5, 0.035), eave(0.5, 0.035), eave(0.5), eave(-0.5)], key, (0, side, 0), grey(0.7))

        def gutter(x, inward, z):
            return m((x, side * BOX_Y, EAVE_Z), (0, -side * inward, z))

        def strip(a, b, want, color, k="trim"):
            face(p, [gutter(-0.5, *a), gutter(0.5, *a), gutter(0.5, *b), gutter(-0.5, *b)], k, want, color)

        strip((0, GUTTER_LOW_M), (0, GUTTER_TOP_M), (0, side, 0), GUTTER)
        strip((0, GUTTER_TOP_M), (0.012, GUTTER_TOP_M), (0, 0, 1), GUTTER)
        strip((0.012, GUTTER_TOP_M), (0.012, -0.07), (0, -side, 0), grey(0.30))
        strip((0.012, -0.07), (GUTTER_M, -0.07), (0, 0, 1), grey(0.22))
        strip((0, GUTTER_LOW_M), (GUTTER_M, GUTTER_LOW_M), (0, 0, -1), mul(GUTTER, grey(0.7)))
        # Fascia board behind and below the gutter.
        strip((GUTTER_M, GUTTER_LOW_M), (GUTTER_M, FASCIA_LOW_M), (0, side, 0), WHITE)
        strip((GUTTER_M, FASCIA_LOW_M), (FASCIA_M, FASCIA_LOW_M), (0, 0, -1), SOFFIT)

        # Verges: barge board, its top edge over the covering, and the soffit back to the gable wall.
        for end in (-1, 1):
            def verge(at_ridge, inward, z):
                anchor = (end * 0.5, 0, RIDGE_Z) if at_ridge else (end * 0.5, side * BOX_Y, EAVE_Z)
                return m(anchor, (-end * inward, 0, z))

            def board(a, b, want, color):
                face(p, [verge(False, *a), verge(True, *a), verge(True, *b), verge(False, *b)], "trim", want, color)

            board((0, -BARGE_M), (0, BARGE_UP_M), (end, 0, 0), WHITE)
            board((0, BARGE_UP_M), (BARGE_THICK_M, BARGE_UP_M), (0, 0, 1), WHITE)
            board((BARGE_THICK_M, BARGE_UP_M), (BARGE_THICK_M, -0.01), (-end, 0, 0), grey(0.8))
            board((0, -BARGE_M), (OVERHANG_M, -BARGE_M), (0, 0, -1), SOFFIT)
    # Underside between the fascia boards.
    face(p, [m((x, y * BOX_Y, LOW_Z), (0, -y * FASCIA_M, 0)) for x, y in ((-0.5, -1), (0.5, -1), (0.5, 1), (-0.5, 1))],
         "trim", (0, 0, -1), SOFFIT)
    # Closed gable ends, flush with the house wall below (the roof is OVERHANG_M wider), with an attic vent.
    for end in (-1, 1):
        def wall(side, anchor_z, z):
            return m((end * 0.5, side * BOX_Y, anchor_z), (-end * OVERHANG_M, -side * OVERHANG_M, z))

        knee = OVERHANG_M * PITCH - GABLE_DROP_M
        apex = m((end * 0.5, 0, RIDGE_Z), (-end * OVERHANG_M, 0, -GABLE_DROP_M))
        face(p, [wall(-1, 0, 0), wall(1, 0, 0), wall(1, EAVE_Z, knee), apex, wall(-1, EAVE_Z, knee)], "siding", (end, 0, 0))

        def vent(y, z, proud):
            return m((end * 0.5, 0, RIDGE_Z), (-end * (OVERHANG_M - proud), y, z))

        def pane(y0, y1, z0, z1, proud, color):
            face(p, [vent(y0, z0, proud), vent(y1, z0, proud), vent(y1, z1, proud), vent(y0, z1, proud)], "trim", (end, 0, 0), color)

        pane(-0.20, 0.20, -0.62, -0.30, 0.012, WHITE)
        pane(-0.16, 0.16, -0.585, -0.335, 0.018, LOUVRE_DARK)
        for z in (-0.50, -0.42):
            pane(-0.16, 0.16, z - 0.022, z + 0.022, 0.024, LOUVRE_LIGHT)
    # Ridge cap.
    for a, b in zip(CAP_PROFILE_M, CAP_PROFILE_M[1:]):
        face(p, [m((-0.5, 0, RIDGE_Z), (0, *a)), m((0.5, 0, RIDGE_Z), (0, *a)),
                 m((0.5, 0, RIDGE_Z), (0, *b)), m((-0.5, 0, RIDGE_Z), (0, *b))],
             key, (0, (a[0] + b[0]) * 4, 1), cap_color)
    for end in (-1, 1):
        face(p, [m((end * 0.5, 0, RIDGE_Z), (0, *a)) for a in CAP_PROFILE_M], key, (end, 0, 0), cap_color)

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
            return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade * 1.05)), green))
        if material == "siding":
            return mul(base_colour, grey(0.97 - 0.22 * step(0.2, 1.0, z)))
        if material == "trim" and abs(normal.x) > 0.9 and abs(x) > 0.49:
            # Barge boards: water marks towards the eaves.
            return mul(base_colour, grey(0.80 + 0.2 * noise(y * 9.0, z * 3.0, 5)))
        if material == "trim" and abs(normal.y) > 0.9:
            return mul(base_colour, grey(0.72 + 0.28 * noise(x * 11.0, z * 2.0, 6)))
        return base_colour

    return finish(common.make_object("roof", p, colour, merge=0.0), p)


# ------------------------------------------------------------ flat roofs

FLAT_DESIGN = (10.38, 8.38, 1.0)
FIELD_Z = 0.125
FLAT_TOP = 0.22
LIP_M = 0.02          # the coping stands this far out over the slab edge
KERB_M = 0.20         # kerb width
FIELD_IN_M = 0.28     # where the waterproofed floor starts, from the roof edge
FIELD_CELLS = 8


def tar_colour(moss=1.0):
    def colour(point, normal, material, base_colour):
        x, y, z = point
        if material == "roof_tar" and normal.z > 0.5:
            edge = min(0.5 - abs(x), 0.5 - abs(y))
            shade = 0.92 + 0.08 * noise(x * 3.0, y * 3.0, 11)
            # Standing-water patches and dirt washed against the kerb. Kept light: the Korean
            # variant shows green waterproofing on these faces and must still read as green.
            shade *= 1.0 - 0.22 * step(0.60, 0.78, noise(x * 4.5 + 2.0, y * 4.5, 12))
            shade *= 1.0 - 0.14 * step(0.10, 0.03, edge)
            green = moss * step(0.12, 0.04, edge) * step(0.45, 0.75, noise(x * 8.0, y * 8.0, 13)) * (1.0 if y > 0 else 0.5)
            return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade)), clamp(green * 0.7)))
        if material == "concrete" and abs(normal.z) < 0.5:
            # Run-off stains down the outside band.
            along = x if abs(normal.y) > 0.5 else y
            stain = step(0.45, 0.8, noise(along * 12.0, 0.0, 14)) * step(0.0, FLAT_TOP, z)
            return mul(base_colour, grey(0.95 - 0.25 * stain))
        return base_colour
    return colour


def ring(p, a, b, key, want, color=WHITE):
    """Four trapezoids between two rectangles a and b: (metres inside the roof edge, height)."""
    def corners(inset, z):
        return [p.m((sx * 0.5, sy * 0.5, z), (-sx * inset, -sy * inset, 0)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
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
        face(p, [outer[i], outer[j], inner[j], inner[i]], key, direction, color)


def field(p, key, z, inset, nx, ny, x0=-0.5, x1=0.5, color=WHITE):
    """The roof floor inside a border of `inset` metres: the grid shrinks evenly, so it never folds."""
    def at(gx, gy):
        return p.m((gx, gy, z), (-gx * 2 * inset, -gy * 2 * inset, 0))
    for i in range(nx):
        for j in range(ny):
            xa, xb = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            ya, yb = -0.5 + j / ny, -0.5 + (j + 1) / ny
            face(p, [at(xa, ya), at(xb, ya), at(xb, yb), at(xa, yb)], key, (0, 0, 1), color)


def flat_shell(p):
    """Waterproofed floor inside a low concrete kerb with a coping."""
    under = FLAT_TOP - 0.05
    ring(p, (LIP_M, 0.0), (LIP_M, under), "concrete", "out", grey(0.86))
    ring(p, (LIP_M, under), (0.0, under), "concrete", "down", grey(0.6))
    ring(p, (0.0, under), (0.0, FLAT_TOP), "concrete", "out")
    ring(p, (0.0, FLAT_TOP), (KERB_M, FLAT_TOP), "concrete", "up")
    ring(p, (KERB_M, FLAT_TOP), (KERB_M, FIELD_Z + 0.05), "concrete", "in", grey(0.8))
    # The upturn of the waterproofing against the kerb.
    ring(p, (KERB_M, FIELD_Z + 0.05), (FIELD_IN_M, FIELD_Z), "roof_tar", "up", grey(0.85))
    field(p, "roof_tar", FIELD_Z, FIELD_IN_M, FIELD_CELLS, FIELD_CELLS)
    face(p, [p.m((sx * 0.5, sy * 0.5, 0), (-sx * LIP_M, -sy * LIP_M, 0)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
         "concrete", (0, 0, -1), grey(0.6))


def hatch(p, anchor, size, height, limit, lid_color=GUTTER, center=(0.0, 0.0), lid=0.05, lip=0.03, body="concrete"):
    """A kerb with a slightly wider metal lid, `height` metres above the roof floor."""
    top = FIELD_Z + height
    p.prop(anchor, center, size, FIELD_Z, top - lid, body, grey(0.9), limit=limit, top=False)
    p.prop(anchor, center, (size[0] + lip * 2, size[1] + lip * 2), top - lid, top, "trim", mul(lid_color, grey(0.8)),
          top_color=lid_color, limit=limit)


def roof_flat():
    p = MetricParts(FLAT_DESIGN)
    flat_shell(p)
    # Roof hatch and two vents.
    hatch(p, (0.20, 0.17), (0.80, 0.90), 0.32, FLAT_TOP)
    for anchor in ((-0.22, -0.18), (-0.15, 0.21)):
        hatch(p, anchor, (0.30, 0.30), 0.38, FLAT_TOP, mul(GUTTER, RUST), lid=0.06, lip=0.04)
    return finish(common.make_object("roof", p, tar_colour(), merge=0.0), p)


APARTMENT_TOP = 0.308


def roof_apartment():
    p = MetricParts(FLAT_DESIGN)
    flat_shell(p)
    # Two machine-room heads, the stair hatch and a pipe run on blocks.
    for anchor in ((-0.27, -0.21), (0.23, 0.24)):
        hatch(p, anchor, (1.60, 1.40), 0.85, APARTMENT_TOP, lid=0.10, lip=0.06)
    hatch(p, (0.20, -0.22), (0.90, 0.70), 0.30, APARTMENT_TOP, mul(GUTTER, RUST))
    p.prop((-0.20, 0.27), (0.0, 0.0), (2.0, 0.14), FIELD_Z + 0.05, FIELD_Z + 0.19, "trim", mul(GUTTER, grey(0.8)),
          top_color=GUTTER, limit=APARTMENT_TOP)
    return finish(common.make_object("roof", p, tar_colour(), merge=0.0), p)


VILLA_TOP = 0.1505
VILLA_EDGE_M = 0.22   # concrete band under and inside the parapets
VILLA_WALK = 0.11     # half width of the paver walkway, a fraction of the roof


def roof_villa():
    """A walkable terrace slab; the parapets are separate pieces on its edge.

    Border, waterproofed floor and pavers lie in one plane: no slits between them.
    """
    p = MetricParts(FLAT_DESIGN)
    ring(p, (0.0, 0.0), (0.0, VILLA_TOP), "concrete", "out", grey(0.86))
    ring(p, (0.0, VILLA_TOP), (VILLA_EDGE_M, VILLA_TOP), "concrete", "up")
    field(p, "roof_tar", VILLA_TOP, VILLA_EDGE_M, 3, 6, -0.5, -VILLA_WALK)
    field(p, "roof_tar", VILLA_TOP, VILLA_EDGE_M, 3, 6, VILLA_WALK, 0.5)
    field(p, "concrete", VILLA_TOP, VILLA_EDGE_M, 1, 6, -VILLA_WALK, VILLA_WALK, grey(0.92))
    face(p, [(-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0)], "concrete", (0, 0, -1), grey(0.6))
    tar_fn = tar_colour(moss=0.8)

    def colour(point, normal, material, base_colour):
        if material == "concrete" and normal.z > 0.5:
            x, y, _z = point
            shade = 0.84 + 0.16 * noise(x * 6.0, y * 6.0, 15)
            shade *= 1.0 - 0.2 * step(0.6, 0.8, noise(x * 5.0 + 1.0, y * 5.0, 16))
            return mul(base_colour, grey(shade))
        return tar_fn(point, normal, material, base_colour)

    return finish(common.make_object("roof", p, colour, merge=0.0), p)


def villa_parapet():
    """A 1 m run of low brick parapet with a concrete coping, centred on the terrace edge.

    Only its length is stretched, so its section needs no offsets. Blender -Y is the outside
    (Godot +Z), where the Style A piece has its brick band. The Korean variant turns the
    "brick" faces into exterior tile.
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
            shade = 0.92 + 0.08 * noise(x * 6.0, z * 20.0, 21)
            # Damp under the coping and a little green at the foot.
            shade *= 1.0 - 0.18 * step(mid - 0.07, mid, z)
            green = step(low + 0.08, low, z) * (0.3 + 0.7 * noise(x * 9.0, 1.0, 22))
            return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade)), clamp(green * 0.45)))
        if material == "concrete":
            shade = 0.88 + 0.12 * noise(x * 8.0, y * 30.0, 23)
            return mul(base_colour, grey(shade * (0.88 if abs(normal.z) < 0.3 else 1.0)))
        return base_colour

    return common.make_object("parapet", p, colour)


# ------------------------------------------------------------ trailer roof

TRAILER_DESIGN = (10.38, 4.38, 1.0)
TRAILER_LOW = 0.007
TRAILER_RAIL = 0.087
TRAILER_CROWN = 0.236
TRAILER_TOP = 0.285
ARCH_HALF = 0.490
ARCH_STEPS = 6
SEAMS = 5             # sheet joints across the roof: soft stripes, no geometry
SEAM_DARK_M = 0.02    # half width of the dark middle of a joint
SEAM_SOFT_M = 0.08    # half width where the stripe has faded out


def arch_z(y):
    u = min(1.0, abs(y) / ARCH_HALF)
    return TRAILER_RAIL + 0.012 + (TRAILER_CROWN - TRAILER_RAIL - 0.012) * (1.0 - u ** 2.4)


def roof_trailer():
    p = MetricParts(TRAILER_DESIGN)
    key = "metal_siding"
    ys = [-ARCH_HALF + 2 * ARCH_HALF * i / ARCH_STEPS for i in range(ARCH_STEPS + 1)]
    # Columns of the bowed skin: (anchor x, offset in metres). A joint is four columns close together.
    columns = [(-0.5, 0.0)]
    for seam in range(1, SEAMS):
        x = -0.5 + seam / SEAMS
        columns.append((x - 0.5 / SEAMS, 0.0))
        columns += [(x, -SEAM_SOFT_M), (x, -SEAM_DARK_M), (x, SEAM_DARK_M), (x, SEAM_SOFT_M)]
    columns += [(0.5 - 0.5 / SEAMS, 0.0), (0.5, 0.0)]
    for (xa, oa), (xb, ob) in zip(columns, columns[1:]):
        for ya, yb in zip(ys, ys[1:]):
            face(p, [p.m((xa, ya, arch_z(ya)), (oa, 0, 0)), p.m((xb, ya, arch_z(ya)), (ob, 0, 0)),
                     p.m((xb, yb, arch_z(yb)), (ob, 0, 0)), p.m((xa, yb, arch_z(yb)), (oa, 0, 0))], key, (0, 0, 1))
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
    # Roof vent and a flue stub, real sizes.
    p.prop((-0.17, 0.07), (0, 0), (0.40, 0.40), 0.20, 0.265, key, grey(0.75), limit=TRAILER_TOP, top=False)
    p.prop((-0.17, 0.07), (0, 0), (0.46, 0.46), 0.265, TRAILER_TOP, key, grey(0.8), top_color=grey(0.95), limit=TRAILER_TOP)
    p.prop((0.21, -0.12), (0, 0), (0.12, 0.12), 0.20, 0.40, key, grey(0.7), limit=TRAILER_TOP)

    def colour(point, normal, material, base_colour):
        x, y, z = point
        if normal.z < 0.2:
            vertical = 0.80 + 0.20 * noise(x * 14.0, y * 5.0, 31)
            return mul(base_colour, mix(grey(vertical), RUST, 0.5 * step(0.5, 0.8, noise(x * 10.0, y * 6.0, 32))))
        edge = abs(y) / 0.5
        # Distance to the nearest sheet joint, in metres at the design size.
        joint = abs(((x + 0.5) * SEAMS + 0.5) % 1.0 - 0.5) / SEAMS * TRAILER_DESIGN[0]
        inside = abs(x) < 0.5 - 0.5 / SEAMS + 0.01
        stripe = 1.0 - 0.30 * (1.0 - step(SEAM_DARK_M, SEAM_SOFT_M, joint)) if inside and z < TRAILER_CROWN + 0.005 else 1.0
        amount = step(0.58, 0.84, noise(x * 9.0, y * 4.0, 33))
        amount = max(amount, step(0.65, 1.0, edge) * (0.25 + 0.75 * noise(x * 13.0, 2.0, 34)))
        shade = (0.92 + 0.08 * noise(x * 6.0, y * 3.0, 36)) * stripe
        # Dirt drawn down towards the rails.
        shade *= 1.0 - 0.20 * step(0.3, 1.0, edge) * noise(x * 24.0, 0.0, 37)
        return mul(base_colour, mix(grey(shade), mul(RUST, grey(shade)), clamp(amount * 0.5)))

    return finish(common.make_object("roof", p, colour, smooth_angle=math.radians(25)), p)


# ------------------------------------------------------------ table

MODELS = [
    ("buildings/roof_flat", roof_flat, ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_apartment", roof_apartment, ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_villa", roof_villa, ROOF_TRIANGLES, "xyz"),
    ("buildings/villa_parapet", villa_parapet, PARAPET_TRIANGLES, "xyz"),
    ("buildings/roof_gable", lambda: gable("roof_tile", grey(0.80), 1.0), ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_gable_slate", lambda: gable("roof_slate", (0.66, 0.68, 0.72), 0.75), ROOF_TRIANGLES, "xyz"),
    ("buildings/roof_trailer", roof_trailer, ROOF_TRIANGLES, "xyz"),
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
