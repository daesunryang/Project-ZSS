"""Step 2 environment pilot: trees, bush and rock (branch art-real-env).

Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_nature.py

Writes assets/models/realpilot/env/tree_broadleaf.glb, tree_conifer.glb, tree_pine.glb, tree_zelkova.glb,
bush.glb and rock.glb.

Trees are drawn by the hundred, so the budgets are tight (tree 1,200 triangles, bush 400,
rock 200). Crowns are a FEW LARGE alpha-cut leaf cards (keys "leaves" / "needles", mesh UVs,
two sided), bent and spread evenly over clumps around the branch ends: the leaf texture is a
dense tiling leaf surface with holes, so one big card stands for many small ones. Their
normals point out of the crown as a whole, so a crown is lit as one volume instead of as
flickering flat cards; cards deep inside are darker. Wood is key "bark" (UVs wrap
around, V in metres along the limb), the rock is key "rock" (projected by the game).
"""

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bmesh
import realpilot_env_common as common
from mathutils import Vector, noise as mnoise
from realpilot_env_common import Parts, WHITE

TREE_TRIANGLES = 1200
BUSH_TRIANGLES = 400
ROCK_TRIANGLES = 200

LEAF_TEXTURE_M = 0.85     # metres covered by one repeat of the leaf texture on a card
BUSH_TEXTURE_M = 0.60
NEEDLE_TEXTURE_M = 0.90
BARK_TEXTURE_M = 1.0      # metres of limb per bark repeat
MOSS = (0.66, 0.84, 0.50)
DRY_LEAF = (1.0, 0.90, 0.62)
UP = Vector((0, 0, 1))


# ------------------------------------------------------------ helpers

def clamp(value, low=0.0, high=1.0):
    return max(low, min(high, value))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def mul(a, b):
    return tuple(x * y for x, y in zip(a, b))


def grey(value):
    return (value, value, value)


def tube(parts, path, key, sides=6, around=1.0, color=WHITE, lobes=None, close_tip=True):
    """A limb through path = [(point, radius), ...]. UVs: U around, V metres along.

    lobes: (count, amount, rings) swells the first rings into root buttresses.
    """
    points = [Vector(p) for p, _r in path]
    # One reference direction per limb keeps the rings from twisting against each other.
    overall = (points[-1] - points[0]).normalized()
    reference = Vector((1, 0, 0)) if abs(overall.x) < 0.8 else Vector((0, 1, 0))
    rings = []
    length = 0.0
    lengths = []
    for index, (point, (_p, radius)) in enumerate(zip(points, path)):
        before = points[max(index - 1, 0)]
        after = points[min(index + 1, len(points) - 1)]
        tangent = (after - before).normalized()
        across = (reference - tangent * reference.dot(tangent)).normalized()
        along = tangent.cross(across)
        if index > 0:
            length += (point - points[index - 1]).length
        lengths.append(length)
        ring = []
        for side in range(sides):
            angle = math.tau * side / sides
            swell = 1.0
            if lobes and index < lobes[2]:
                swell += lobes[1] * (1 - index / lobes[2]) * max(0.0, math.cos(lobes[0] * angle + 0.7))
            ring.append(tuple(point + (across * math.cos(angle) + along * math.sin(angle)) * radius * swell))
        rings.append(ring)
    vertices = [v for ring in rings for v in ring]
    faces, uvs = [], []
    for index in range(len(rings) - 1):
        a, b = index * sides, (index + 1) * sides
        va, vb = lengths[index] / BARK_TEXTURE_M, lengths[index + 1] / BARK_TEXTURE_M
        for side in range(sides):
            other = (side + 1) % sides
            faces.append((a + side, a + other, b + other, b + side))
            ua, ub = around * side / sides, around * (side + 1) / sides
            uvs.append([(ua, va), (ub, va), (ub, vb), (ua, vb)])
    if close_tip:
        last = (len(rings) - 1) * sides
        faces.append(tuple(range(last, last + sides)))
        uvs.append([(0.5, 0.5)] * sides)
    parts.add(vertices, faces, key, color, uvs)


def fit(points, low, high):
    """Stretch points so that their bounds become (low, high); None keeps an end where it is."""
    result = [list(p) for p in points]
    for axis in range(3):
        values = [p[axis] for p in points]
        a, b = min(values), max(values)
        wanted_a = a if low[axis] is None else low[axis]
        wanted_b = b if high[axis] is None else high[axis]
        scale = (wanted_b - wanted_a) / (b - a)
        for p in result:
            p[axis] = wanted_a + (p[axis] - a) * scale
    return [tuple(p) for p in result]


class Cards:
    """Leaf cards collected first, so the whole crown can be fitted to the Style A bounds."""

    def __init__(self, texture_m):
        self.points = []
        self.faces = []      # (indices, uvs, colour)
        self.texture_m = texture_m

    def fan(self, rng, center, normal, radius, color, corners=5, dome=0.30):
        """A ragged, slightly domed polygon of leaves facing `normal`."""
        normal = Vector(normal).normalized()
        side = normal.cross(UP if abs(normal.z) < 0.9 else Vector((1, 0, 0))).normalized()
        up = side.cross(normal)
        spin = rng.uniform(0, math.tau)
        base = (rng.random(), rng.random())
        turn = rng.uniform(0, math.tau)
        first = len(self.points)
        self.points.append(tuple(Vector(center) + normal * radius * dome))
        flat = [(0.0, 0.0)]
        for corner in range(corners):
            angle = spin + math.tau * (corner + rng.uniform(-0.25, 0.25)) / corners
            reach = radius * rng.uniform(0.72, 1.08)
            lift = radius * rng.uniform(-0.16, 0.10)
            a, b = reach * math.cos(angle), reach * math.sin(angle)
            self.points.append(tuple(Vector(center) + side * a + up * b + normal * lift))
            flat.append((a, b))
        uv = [(base[0] + (a * math.cos(turn) - b * math.sin(turn)) / self.texture_m,
               base[1] + (a * math.sin(turn) + b * math.cos(turn)) / self.texture_m) for a, b in flat]
        for corner in range(corners):
            other = (corner + 1) % corners
            # side x up = normal, so centre -> corner -> next corner looks along `normal`.
            self.faces.append(((first, first + 1 + corner, first + 1 + other),
                               [uv[0], uv[1 + corner], uv[1 + other]], color))

    def polygon(self, points, uvs, color, want):
        """A card whose front (the side lit with the volume normal) looks towards `want`."""
        points = [Vector(p) for p in points]
        normal = Vector((0, 0, 0))
        for i, a in enumerate(points):
            b = points[(i + 1) % len(points)]
            normal += a.cross(b)
        if normal.dot(Vector(want)) < 0:
            points, uvs = list(reversed(points)), list(reversed(uvs))
        first = len(self.points)
        self.points.extend(tuple(p) for p in points)
        self.faces.append((tuple(range(first, first + len(points))), uvs, color))

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def add_to(self, parts, key, low=None, high=None):
        points = fit(self.points, low, high) if low is not None else self.points
        for indices, uvs, color in self.faces:
            parts.add([points[i] for i in indices], [tuple(range(len(indices)))], key, color, [uvs])


def volume_normals(obj, keys, normal_at):
    """Replace the normals of the `keys` surfaces by normal_at(point): one lit volume."""
    mesh = obj.data
    current = [Vector(n.vector) for n in mesh.corner_normals]
    normals = []
    for polygon in mesh.polygons:
        key = mesh.materials[polygon.material_index].name[3:]
        for loop in polygon.loop_indices:
            if key in keys:
                normals.append(tuple(normal_at(mesh.vertices[mesh.loops[loop].vertex_index].co, polygon.normal)))
            else:
                normals.append(tuple(current[loop]))
    mesh.normals_split_custom_set(normals)


def random_direction(rng, lowest=-0.45):
    while True:
        v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.05 < v.length <= 1.0 and v.normalized().z >= lowest:
            return v.normalized()


def spread_directions(rng, count, lowest):
    """About `count` directions spread evenly over the sphere above z = lowest (a turned spiral)."""
    total = max(count, math.ceil(count * 2.0 / (1.0 - lowest)))
    turn = rng.uniform(0, math.tau)
    result = []
    for index in range(total):
        z = 1.0 - 2.0 * (index + 0.5) / total
        if z < lowest:
            continue
        angle = turn + index * 2.399963
        flat = math.sqrt(max(0.0, 1.0 - z * z))
        result.append(Vector((flat * math.cos(angle), flat * math.sin(angle), z)))
    return result


def clump(cards, rng, center, radii, count, card_radius, core=0, lowest=-0.45, shell=(0.72, 1.0), crown_center=None):
    """Large cards spread evenly on the shell of an ellipsoid, facing outwards, plus a few darker ones inside."""
    center = Vector(center)
    for direction in spread_directions(rng, count, lowest):
        place = center + Vector((direction.x * radii[0], direction.y * radii[1], direction.z * radii[2])) * rng.uniform(*shell)
        # Loosely outwards: cards on the outline must not all stand edge-on to the viewer.
        facing = direction * 0.9 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.55
        outward = direction + UP * 0.9
        if crown_center is not None:
            outward += (place - Vector(crown_center)).normalized()
        # The front of a two-sided card is the side that gets the volume normal: keep it up and out.
        if facing.dot(outward) < 0:
            facing = -facing
        shade = rng.uniform(0.86, 1.0)
        color = mul(DRY_LEAF, grey(shade)) if rng.random() < 0.07 else grey(shade)
        cards.fan(rng, place, facing, card_radius * rng.uniform(0.8, 1.2), color)
    for _ in range(core):
        direction = random_direction(rng, -1.0)
        place = center + Vector((direction.x * radii[0], direction.y * radii[1], direction.z * radii[2])) * rng.uniform(0.1, 0.4)
        cards.fan(rng, place, direction * 0.5 + UP, card_radius * 1.25, grey(0.66))


def bark_colour(height_m, moss=0.6):
    def colour(point, normal, base_colour):
        x, y, z = point
        shade = 0.74 + 0.26 * clamp(z / 0.9) + 0.08 * mnoise.noise(Vector((x * 3, y * 3, z * 2)))
        green = moss * clamp(1.0 - z / (height_m * 0.35)) * clamp(normal.y * 0.8 + 0.45) \
            * clamp(0.5 + mnoise.noise(Vector((x * 4, y * 4, z * 1.5 + 7))))
        return mul(base_colour, mix(grey(clamp(shade)), mul(MOSS, grey(clamp(shade))), clamp(green)))
    return colour


# ------------------------------------------------------------ broadleaf

BROADLEAF_LOW = (-1.7155, -1.3745, None)      # Blender axes; the Style A crown is wider in X
BROADLEAF_HIGH = (1.6555, 1.32, 5.30)
BROADLEAF_CROWN = Vector((0.0, 0.0, 3.85))
BROADLEAF_CLUMPS = [
    # centre, radii, cards, card radius, core cards
    ((-0.86, -0.10, 3.22), (0.80, 0.74, 0.66), 15, 0.60, 2),
    ((0.80, -0.26, 3.36), (0.80, 0.74, 0.66), 15, 0.60, 2),
    ((0.11, -0.70, 3.66), (0.78, 0.66, 0.64), 14, 0.60, 2),
    ((-0.42, 0.50, 3.84), (0.80, 0.72, 0.66), 14, 0.60, 2),
    ((0.58, 0.50, 3.98), (0.80, 0.72, 0.66), 14, 0.60, 2),
    ((-0.15, -0.08, 4.50), (0.84, 0.78, 0.68), 16, 0.62, 2),
    ((0.30, 0.86, 3.05), (0.52, 0.42, 0.40), 7, 0.46, 1),
    ((-0.42, -0.90, 2.92), (0.50, 0.40, 0.38), 6, 0.45, 1),
    ((1.05, 0.30, 2.95), (0.48, 0.44, 0.36), 6, 0.45, 1),
]


def broadleaf():
    rng = random.Random(41)
    p = Parts()
    trunk = [((0.0, 0.0, 0.0), 0.36), ((-0.01, 0.0, 0.16), 0.265), ((-0.04, 0.02, 0.95), 0.20),
             ((0.03, 0.06, 1.90), 0.165), ((0.10, 0.10, 3.00), 0.11), ((0.04, 0.05, 4.20), 0.035)]
    tube(p, trunk, "bark", sides=6, around=2.0, lobes=(3, 0.34, 2))
    # A limb to every large clump, bent upwards.
    for index, (center, radii, _count, _card, _core) in enumerate(BROADLEAF_CLUMPS[:6]):
        target = Vector(center)
        start_z = clamp(target.z - 1.55 + 0.12 * index, 1.55, 3.3)
        start = Vector((0.03 + 0.03 * (start_z - 1.9), 0.06, start_z))
        elbow = start.lerp(target, 0.55) + Vector((0, 0, -0.22))
        thick = 0.105 if radii[0] > 0.6 else 0.06
        tube(p, [(start, thick), (elbow, thick * 0.62), (target + Vector((0, 0, 0.12)), thick * 0.22)], "bark",
             sides=4, color=grey(0.92), close_tip=False)
    # Two dead limbs below the crown: the abandoned, half-dying look.
    for start, bend, tip in (((0.0, 0.03, 1.65), (-0.62, -0.38, 2.12), (-1.18, -0.62, 2.30)),
                             ((0.04, 0.06, 2.05), (0.55, 0.42, 2.38), (0.92, 0.88, 2.42))):
        tube(p, [(start, 0.075), (bend, 0.045), (tip, 0.012)], "bark", sides=3, color=grey(0.78), close_tip=False)
    cards = Cards(LEAF_TEXTURE_M)
    for center, radii, count, card, core in BROADLEAF_CLUMPS:
        clump(cards, rng, center, radii, count, card, core, crown_center=BROADLEAF_CROWN)
    cards.add_to(p, "leaves", BROADLEAF_LOW, BROADLEAF_HIGH)
    bark = bark_colour(5.3)
    crown_low, crown_high = 2.5, 5.3

    def colour(point, normal, key, base_colour):
        if key == "bark":
            return bark(point, normal, base_colour)
        away = Vector(((point.x - BROADLEAF_CROWN.x) / 1.65, (point.y - BROADLEAF_CROWN.y) / 1.33,
                       (point.z - BROADLEAF_CROWN.z) / 1.4)).length
        height = clamp((point.z - crown_low) / (crown_high - crown_low))
        shade = clamp(0.56 + 0.26 * clamp(away) + 0.30 * height)
        return mul(base_colour, mul(mix((0.90, 1.0, 0.86), (1.0, 1.0, 0.80), height), grey(shade)))

    obj = common.make_object("tree", p, colour, smooth_angle=math.radians(70))

    def normal_at(point, _face):
        out = Vector(((point.x - BROADLEAF_CROWN.x) / 1.65, (point.y - BROADLEAF_CROWN.y) / 1.33,
                      (point.z - BROADLEAF_CROWN.z) / 1.4))
        return (out + UP * 0.45).normalized()

    volume_normals(obj, ("leaves",), normal_at)
    return obj


# ------------------------------------------------------------ conifer

CONIFER_LOW = (-1.1881, -1.1885, None)
CONIFER_HIGH = (1.189, 1.1885, 5.35)
CONIFER_FIRST = 1.30      # height of the lowest whorl
CONIFER_TOP = 5.05
CONIFER_TIERS = 11


def conifer_radius(z):
    t = clamp((z - CONIFER_FIRST) / (5.35 - CONIFER_FIRST))
    return 1.19 * (1.0 - t) ** 0.8 + 0.05


def branch(cards, rng, root, angle, length, width, droop, color, skirt=True):
    """A drooping spruce bough: a tented, round-pointed card and curtains of twigs hanging under it."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    root = Vector(root)
    m = NEEDLE_TEXTURE_M
    u0, v0 = rng.random(), rng.random()
    # (fraction of the length, lift as a fraction of the length, half width)
    spine = [(0.0, 0.0, 0.06), (0.46, 0.04 - droop * 0.30, width * 0.5), (1.0, -droop, 0.0)]
    rows, uvs = [], []
    for along, lift, half in spine:
        center = root + out * length * along + UP * length * lift
        v = v0 + length * along / m
        if half == 0.0:
            rows.append([center])
            uvs.append([(u0, v)])
            continue
        sag = half * 0.40
        rows.append([center - side * half - UP * sag, center + UP * 0.04, center + side * half - UP * sag])
        # The fronds of the texture point "up" in the image (V up in Blender): the tip gets the larger V.
        uvs.append([(u0 - half / m, v), (u0, v), (u0 + half / m, v)])
    for a, b, ua, ub in zip(rows, rows[1:], uvs, uvs[1:]):
        for i in range(2):
            if len(b) == 1:
                cards.polygon([a[i], a[i + 1], b[0]], [ua[i], ua[i + 1], ub[0]], color, UP)
            else:
                cards.polygon([a[i], a[i + 1], b[i + 1], b[i]], [ua[i], ua[i + 1], ub[i + 1], ub[i]], color, UP)
    if not skirt:
        return
    # Hanging twigs: curtains across the bough, their front towards the outside of the tree.
    dark = mul(color, grey(0.88))
    for along, lift, half in spine[1:2]:
        center = root + out * length * (along + 0.06) + UP * (length * lift - half * 0.3)
        hang = min(0.42, 0.16 + half * 0.60)
        lean = out * hang * 0.25
        wide = half * 0.95
        u1, v1 = rng.random(), rng.random()
        top = [center - side * wide, center + side * wide]
        low = [center + side * wide * 0.8 - UP * hang + lean, center - side * wide * 0.8 - UP * hang + lean]
        cards.polygon(top + low, [(u1, v1), (u1 + 2 * wide / m, v1), (u1 + 1.8 * wide / m, v1 + hang / m),
                                  (u1 + 0.2 * wide / m, v1 + hang / m)], dark, out + UP * 0.3)


def conifer():
    rng = random.Random(57)
    p = Parts()
    trunk = [((0.0, 0.0, 0.0), 0.30), ((0.0, 0.0, 0.15), 0.21), ((0.02, 0.0, 1.50), 0.15),
             ((0.03, 0.0, 3.20), 0.09), ((0.05, 0.0, 5.05), 0.018)]
    tube(p, trunk, "bark", sides=6, around=2.0, lobes=(2, 0.30, 2))
    # Dead stubs on the bare lower trunk.
    for z, angle, reach in ((0.66, 0.6, 0.42), (0.92, 2.9, 0.55), (0.78, 4.9, 0.34)):
        out = Vector((math.cos(angle), math.sin(angle), 0))
        tube(p, [(Vector((0, 0, z)) + out * 0.12, 0.028), (Vector((0, 0, z - 0.04)) + out * reach, 0.007)], "bark",
             sides=3, color=grey(0.75), close_tip=False)
    cards = Cards(NEEDLE_TEXTURE_M)
    for tier in range(CONIFER_TIERS):
        t = tier / (CONIFER_TIERS - 1)
        z = CONIFER_FIRST + (CONIFER_TOP - CONIFER_FIRST) * t ** 0.92
        reach = conifer_radius(z)
        count = max(4, round(8 - 4 * t))
        turn = rng.uniform(0, math.tau)
        for index in range(count):
            angle = turn + math.tau * (index + rng.uniform(-0.2, 0.2)) / count
            length = reach * rng.uniform(0.86, 1.0)
            shade = rng.uniform(0.84, 1.0)
            branch(cards, rng, (0.03, 0.0, z + rng.uniform(-0.05, 0.05)), angle, length,
                   0.30 + length * 0.58, 0.18 + 0.14 * (1 - t) + rng.uniform(-0.04, 0.04), grey(shade))
        # A shorter, flatter set between the long boughs fills the crown near the trunk.
        if tier < CONIFER_TIERS - 2:
            inner = 3
            for index in range(inner):
                angle = turn + math.tau * (index + 0.5 + rng.uniform(-0.2, 0.2)) / inner
                length = reach * rng.uniform(0.50, 0.66)
                branch(cards, rng, (0.03, 0.0, z + 0.14 + rng.uniform(-0.04, 0.04)), angle, length,
                       0.30 + length * 0.7, 0.04 + rng.uniform(-0.03, 0.05), grey(0.80), skirt=False)
    # Leader: three crossed blades at the very top.
    for index in range(3):
        angle = math.tau * index / 6 + 0.3
        out = Vector((math.cos(angle), math.sin(angle), 0))
        base, top = Vector((0.05, 0, 4.72)), Vector((0.05, 0, 5.35))
        u0 = rng.random()
        cards.polygon([base - out * 0.20, base + out * 0.20, top],
                      [(u0, 0.1), (u0 + 0.4 / NEEDLE_TEXTURE_M, 0.1), (u0 + 0.2 / NEEDLE_TEXTURE_M, 0.1 + 0.63 / NEEDLE_TEXTURE_M)],
                      WHITE, out.cross(UP) + UP * 0.2)
    cards.add_to(p, "needles", CONIFER_LOW, CONIFER_HIGH)
    bark = bark_colour(5.35, moss=0.45)

    def colour(point, normal, key, base_colour):
        if key == "bark":
            return bark(point, normal, base_colour)
        radial = clamp(math.hypot(point.x, point.y) / conifer_radius(point.z))
        height = clamp((point.z - CONIFER_FIRST) / (5.35 - CONIFER_FIRST))
        shade = clamp(0.58 + 0.30 * radial + 0.20 * height)
        return mul(base_colour, mul(mix((0.92, 1.0, 0.92), (1.0, 1.0, 0.84), radial * 0.7), grey(shade)))

    obj = common.make_object("tree", p, colour, smooth_angle=math.radians(70))

    def normal_at(point, _face):
        flat = Vector((point.x, point.y, 0))
        if flat.length > 0.001:
            flat.normalize()
        return (flat * 0.75 + UP * 0.8).normalized()

    volume_normals(obj, ("needles",), normal_at)
    return obj


# ------------------------------------------------------------ the trees of the Busan map

def tall_tree(seed, trunk, clumps, key, texture_m, center, half, bark_tint, crown_tints, limb_from, limb_thick, lowest, stubs=()):
    """A bare trunk, a limb to every clump, the crown above the camera (Style A has no such tree: any size is right)."""
    rng = random.Random(seed)
    p = Parts()
    tube(p, trunk, "bark", sides=7, around=2.0, lobes=(3, 0.28, 2), color=bark_tint)
    points = [Vector(place) for place, _radius in trunk]

    def on_trunk(z):
        for a, b in zip(points, points[1:]):
            if a.z <= z <= b.z:
                return a.lerp(b, (z - a.z) / (b.z - a.z))
        return points[-1]

    for index, (place, _radii, _count, _card, _core) in enumerate(clumps):
        target = Vector(place)
        start = on_trunk(max(limb_from, target.z - 1.7 + 0.1 * (index % 3)))
        if (target - start).length < 0.9:
            continue
        elbow = start.lerp(target, 0.5) + Vector((0, 0, -0.12))
        tube(p, [(start, limb_thick), (elbow, limb_thick * 0.62), (target, limb_thick * 0.25)], "bark",
             sides=4, color=mul(bark_tint, grey(0.92)), close_tip=False)
    for start_z, tip in stubs:
        tube(p, [(on_trunk(start_z), 0.045), (tip, 0.010)], "bark", sides=3, color=mul(bark_tint, grey(0.8)), close_tip=False)
    cards = Cards(texture_m)
    middle = Vector(center)
    for place, radii, count, card, core in clumps:
        clump(cards, rng, place, radii, count, card, core, lowest=lowest, crown_center=middle)
    cards.add_to(p, key)
    crown_low = min(place[2] - radii[2] for place, radii, *_ in clumps)
    crown_high = max(place[2] + radii[2] for place, radii, *_ in clumps)

    def out(point):
        return Vector(((point.x - middle.x) / half[0], (point.y - middle.y) / half[1], (point.z - middle.z) / half[2]))

    def colour(point, _normal, part, base_colour):
        if part == "bark":
            shade = 0.72 + 0.28 * clamp(point.z / 1.2) + 0.09 * mnoise.noise(Vector((point.x * 3, point.y * 3, point.z * 2)))
            return mul(base_colour, grey(clamp(shade)))
        height = clamp((point.z - crown_low) / (crown_high - crown_low))
        shade = clamp(0.52 + 0.28 * clamp(out(point).length) + 0.30 * height)
        return mul(base_colour, mul(mix(crown_tints[0], crown_tints[1], height), grey(shade)))

    obj = common.make_object("tree", p, colour, smooth_angle=math.radians(70))
    volume_normals(obj, (key,), lambda point, _face: (out(point) + UP * 0.5).normalized())
    return obj


def pine():
    """Gomsol, the black pine of the coast: dark bark, a long bare bent trunk, flat pads of needles on top."""
    trunk = [((0, 0, 0), 0.34), ((0.02, 0, 0.18), 0.25), ((0.16, 0.04, 1.9), 0.205), ((0.10, 0.14, 3.7), 0.175),
             ((-0.12, 0.16, 5.4), 0.14), ((0.02, 0.05, 7.2), 0.095), ((0.16, 0.0, 8.9), 0.03)]
    pads = [
        # centre, radii, cards, card radius, core cards
        ((-1.25, 0.35, 5.75), (0.95, 0.85, 0.32), 14, 0.56, 1),
        ((1.20, -0.30, 6.25), (1.00, 0.88, 0.34), 15, 0.58, 1),
        ((0.10, 1.30, 6.75), (0.95, 0.85, 0.32), 14, 0.56, 1),
        ((-0.45, -1.15, 7.05), (0.95, 0.85, 0.34), 14, 0.56, 1),
        ((-0.95, 0.55, 7.75), (0.90, 0.82, 0.34), 14, 0.55, 1),
        ((0.95, 0.40, 8.05), (0.90, 0.80, 0.34), 14, 0.55, 1),
        ((0.10, -0.10, 8.85), (1.05, 0.95, 0.42), 17, 0.58, 2),
    ]
    return tall_tree(101, trunk, pads, "needles", NEEDLE_TEXTURE_M, (0.0, 0.1, 6.6), (2.1, 2.1, 2.4), (0.62, 0.58, 0.56),
                     ((0.80, 0.94, 0.84), (0.98, 1.0, 0.86)), 4.7, 0.075, -0.30,
                     [(2.7, (0.85, -0.30, 3.05)), (4.1, (-0.75, -0.25, 4.45))])


def zelkova():
    """Neutinamu, the village and street tree: a short thick trunk that forks into rising limbs, a wide round crown."""
    trunk = [((0, 0, 0), 0.42), ((0, 0, 0.20), 0.30), ((0.03, 0.02, 1.6), 0.245), ((0.0, 0.05, 3.3), 0.205),
             ((-0.04, 0.02, 5.2), 0.12), ((0.02, 0, 7.6), 0.04)]
    crown = [
        ((-1.45, -0.35, 6.10), (1.05, 0.98, 0.80), 17, 0.72, 2),
        ((1.40, -0.50, 6.25), (1.05, 0.98, 0.80), 17, 0.72, 2),
        ((0.30, 1.45, 6.20), (1.05, 0.95, 0.80), 17, 0.72, 2),
        ((-0.05, -1.35, 6.75), (1.02, 0.92, 0.78), 16, 0.72, 2),
        ((-1.00, 0.85, 7.35), (1.00, 0.95, 0.78), 15, 0.72, 1),
        ((1.05, 0.55, 7.50), (1.00, 0.95, 0.78), 15, 0.72, 1),
        ((0.0, -0.10, 8.20), (1.15, 1.10, 0.80), 18, 0.74, 2),
    ]
    return tall_tree(211, trunk, crown, "leaves", LEAF_TEXTURE_M, (0.0, 0.0, 6.5), (2.5, 2.4, 2.4), (0.84, 0.80, 0.76),
                     ((0.88, 1.0, 0.80), (1.0, 1.0, 0.72)), 2.5, 0.12, -0.55)


# ------------------------------------------------------------ bush

BUSH_LOW = (-0.7075, -0.5166, -0.07)
BUSH_HIGH = (0.7675, 0.64, 0.89)
BUSH_CENTER = Vector((0.03, 0.05, 0.12))
BUSH_CLUMPS = [
    ((-0.27, 0.0, 0.30), (0.40, 0.36, 0.38), 11, 0.31, 1),
    ((0.33, -0.06, 0.32), (0.40, 0.36, 0.40), 11, 0.31, 1),
    ((0.0, 0.14, 0.48), (0.40, 0.36, 0.38), 11, 0.32, 1),
    ((0.04, -0.24, 0.30), (0.40, 0.30, 0.38), 9, 0.30, 1),
    ((0.05, 0.36, 0.26), (0.36, 0.26, 0.32), 8, 0.28, 1),
]


def bush():
    rng = random.Random(73)
    p = Parts()
    cards = Cards(BUSH_TEXTURE_M)
    for center, radii, count, card, core in BUSH_CLUMPS:
        clump(cards, rng, center, radii, count, card, core, lowest=-0.75, crown_center=BUSH_CENTER)
    cards.add_to(p, "leaves", BUSH_LOW, BUSH_HIGH)

    def colour(point, _normal, _key, base_colour):
        away = Vector(((point.x - BUSH_CENTER.x) / 0.72, (point.y - BUSH_CENTER.y) / 0.58, (point.z - BUSH_CENTER.z) / 0.77)).length
        height = clamp(point.z / 0.89)
        shade = clamp(0.48 + 0.28 * clamp(away) + 0.34 * height)
        return mul(base_colour, mul(mix((0.90, 1.0, 0.86), (1.0, 1.0, 0.80), height), grey(shade)))

    obj = common.make_object("bush", p, colour, smooth_angle=math.radians(70))

    def normal_at(point, _face):
        out = Vector(((point.x - BUSH_CENTER.x) / 0.72, (point.y - BUSH_CENTER.y) / 0.58, (point.z - BUSH_CENTER.z) / 0.77))
        return (out + UP * 0.5).normalized()

    volume_normals(obj, ("leaves",), normal_at)
    return obj


# ------------------------------------------------------------ rock

ROCK_LOW = (-0.5389, -0.3288, -0.01)
ROCK_HIGH = (0.6357, 0.3548, 0.51)


def boulder(seed, subdivisions, center, radii, cuts):
    """A displaced icosphere with a few fracture planes and a flat, sunk bottom."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdivisions, radius=1.0)
    shift = Vector((seed * 3.1, seed * 1.7, seed * 0.9))
    for vertex in bm.verts:
        direction = vertex.co.normalized()
        bump = 0.20 * mnoise.noise(direction * 1.4 + shift) + 0.09 * mnoise.noise(direction * 3.1 + shift)
        vertex.co = direction * (1.0 + bump)
    for _ in range(cuts):
        normal = random_direction(rng, 0.05)
        normal = Vector((normal.x, normal.y, abs(normal.z) * 0.8 + 0.1)).normalized()
        result = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0001,
                                        plane_co=normal * rng.uniform(0.80, 0.93), plane_no=normal, clear_outer=True)
        edges = [e for e in result["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.contextual_create(bm, geom=edges)
    # Flat bottom, slightly sunk.
    result = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0001,
                                    plane_co=Vector((0, 0, -0.42)), plane_no=Vector((0, 0, -1)), clear_outer=True)
    edges = [e for e in result["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    if edges:
        bmesh.ops.contextual_create(bm, geom=edges)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.012)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    vertices = [(center[0] + v.co.x * radii[0], center[1] + v.co.y * radii[1], center[2] + (v.co.z + 0.42) * radii[2])
                for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces if len(f.verts) >= 3]
    bm.free()
    return vertices, faces


def rock():
    main_points, main_faces = boulder(3, 2, (0.0, 0.0, 0.0), (0.50, 0.34, 0.37), 3)
    small_points, small_faces = boulder(8, 1, (0.43, -0.16, 0.0), (0.21, 0.19, 0.19), 1)
    points = fit(main_points + small_points, ROCK_LOW, ROCK_HIGH)
    p = Parts()
    p.add(points[:len(main_points)], main_faces, "rock")
    p.add(points[len(main_points):], small_faces, "rock", grey(0.92))

    def colour(point, normal, _key, base_colour):
        x, y, z = point
        shade = clamp(0.70 + 0.30 * clamp(z / 0.22) + 0.06 * mnoise.noise(Vector((x * 5, y * 5, z * 5))))
        green = clamp(normal.z * 1.5 - 0.55) * clamp(0.55 + 0.9 * mnoise.noise(Vector((x * 4.5, y * 4.5, 2.0))))
        green = max(green, 0.5 * clamp(1.0 - z / 0.10) * clamp(normal.y + 0.3))
        return mul(base_colour, mix(grey(shade), mul(MOSS, grey(shade)), clamp(green)))

    return common.make_object("rock", p, colour, smooth_angle=math.radians(38), merge=0.0)


# ------------------------------------------------------------ table

MODELS = [
    ("tree_broadleaf", broadleaf, TREE_TRIANGLES),
    ("tree_conifer", conifer, TREE_TRIANGLES),
    ("tree_pine", pine, TREE_TRIANGLES),
    ("tree_zelkova", zelkova, TREE_TRIANGLES),
    ("bush", bush, BUSH_TRIANGLES),
    ("rock", rock, ROCK_TRIANGLES),
]
OWN_SIZE = ("tree_pine", "tree_zelkova")  # no Style A piece to be as large as


def main():
    common.reset_scene()
    lines = []
    for asset, build, budget in MODELS:
        obj = build()
        lines.append(common.export(obj, asset, budget, check=asset not in OWN_SIZE))
        common.remove(obj)
    print("\n".join("[realpilot_env_nature] " + line for line in lines))


if __name__ == "__main__":
    main()
