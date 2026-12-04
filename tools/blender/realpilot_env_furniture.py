"""Step 2 environment pilot: house furniture and loot containers (branch art-real-env).

SUPERSEDED 2026-12-04 (branch art-real-furniture): the eleven pieces are now built by
realpilot_env_furniture2.py; running this file overwrites them with the older, simpler
versions. It stays because the furniture kit imports its colour and noise helpers.

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_furniture.py
  (optional: -- --only bed,sofa   builds just those pieces)

Writes assets/models/realpilot/env/buildings/<name>.glb for the furniture and
assets/models/realpilot/env/dev_<name>.glb for the containers. Every piece keeps the pivot
and bounds of its Style A piece (tools/blender/assets_style_a_buildings.py, assets_style_a.py);
see realpilot_env_common.py for the rules.

How the game uses these (scripts/presentation/building_decor_layout.gd, container_markers.gd):
  * furniture is never stretched; it is placed by its bounds with its back (Blender +Y,
    Godot -Z) against a wall, so the front is Blender -Y
  * a piece is one draw call (one shared material); the budget is the triangle count of the
    Style A piece, and never more than 400. Faces nobody sees (undersides on the floor, faces
    buried in another part) are left out, and edges are chamfered by hand only where they
    catch light, because a bevel modifier would triple the count
  * a searched container is darkened through the instance colour, so containers stay mid-toned
Wood grain of the box-mapped wood keys runs along X on tops and horizontally on sides;
"planks_v" is used where a board stands upright.
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_common as common  # noqa: E402
from realpilot_env_common import Parts, WHITE  # noqa: E402

TAU = math.tau
MAX_TRIANGLES = 400
UP, DOWN = Vector((0, 0, 1)), Vector((0, 0, -1))
FRONT, BACK = Vector((0, -1, 0)), Vector((0, 1, 0))
LEFT, RIGHT = Vector((-1, 0, 0)), Vector((1, 0, 0))

WOOD = (0.82, 0.76, 0.68)
WOOD_DARK = (0.60, 0.54, 0.48)
STEEL = (0.92, 0.94, 0.96)
SHADOW = (0.10, 0.09, 0.08)
KRAFT = (0.92, 0.72, 0.48)


# ------------------------------------------------------------ small maths

def _hash(ix, iy, seed=0):
    n = (ix * 374761393 + iy * 668265263 + seed * 982451653) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def vnoise(x, y, seed=0):
    """Smooth value noise in 0..1."""
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _hash(ix, iy, seed), _hash(ix + 1, iy, seed)
    c, d = _hash(ix, iy + 1, seed), _hash(ix + 1, iy + 1, seed)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy


def mul(a, b):
    return tuple(x * y for x, y in zip(a, b))


def mix(a, b, t):
    t = min(1.0, max(0.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def clamp3(c):
    return tuple(min(1.0, max(0.0, v)) for v in c)


def grey(v):
    return (v, v, v)


def worn(floor=0.22, strength=0.5, grain=0.10, freq=7.0, dust=0.07, under=0.62, edge=1.12, seed=3, extra=None):
    """Colour function: grime towards the floor, dust on tops, dark undersides, pale worn chamfers."""
    def fn(point, normal, key, base):
        color = base
        low = max(0.0, 1.0 - point.z / floor) ** 1.5 * strength
        color = mix(color, mul(color, (0.60, 0.57, 0.52)), low)
        slanted = sum(1 for value in normal if abs(value) > 0.25) >= 2
        if slanted:
            color = mul(color, grey(edge))
        elif normal.z > 0.75:
            color = mul(color, (1.0 + dust, 1.0 + dust, 1.0 + dust * 0.6))
        elif normal.z < -0.5:
            color = mul(color, grey(under))
        n = 1.0 - grain * vnoise(point.x * freq + point.z * freq * 1.3, point.y * freq + point.z * 0.7, seed)
        color = mul(color, grey(n))
        if extra is not None:
            color = extra(point, normal, key, color)
        return clamp3(color)
    return fn


# ------------------------------------------------------------ geometry helpers

class P(Parts):
    def quad(self, points, key, color=WHITE, facing=None):
        """One polygon; turned so that it looks along `facing` when that is given."""
        points = [tuple(p) for p in points]
        if facing is not None:
            a, b, c = (Vector(p) for p in points[:3])
            if (b - a).cross(c - b).dot(facing) < 0:
                points.reverse()
        self.add(points, [tuple(range(len(points)))], key, color)

    def part(self, center, size, key, color=WHITE, skip="b", tones=None):
        """A box without the faces named in skip: b(ottom) t(op) f(ront -Y) k(back +Y) l(-X) r(+X)."""
        x, y, z = (value / 2 for value in size)
        corners = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                   (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        corners = [tuple(a + b for a, b in zip(center, c)) for c in corners]
        faces = {"b": (3, 2, 1, 0), "t": (4, 5, 6, 7), "f": (0, 1, 5, 4), "r": (1, 2, 6, 5), "k": (2, 3, 7, 6), "l": (3, 0, 4, 7)}
        for letter, face in faces.items():
            if letter in skip:
                continue
            tone = mul(color, grey(tones[letter])) if tones and letter in tones else color
            self.add([corners[i] for i in face], [(0, 1, 2, 3)], key, tone)

    def cbox(self, center, size, key, color=WHITE, r=0.02, skip="b", top_color=None, strips=1, sag=0.0):
        """A box whose four top edges are chamfered by r. strips splits the top into boards along X
        (alternating tone); sag lowers the middle of the top (a sat-on cushion)."""
        cx, cy, cz = center
        x, y, z = (value / 2 for value in size)
        low = [(cx - x, cy - y, cz - z), (cx + x, cy - y, cz - z), (cx + x, cy + y, cz - z), (cx - x, cy + y, cz - z)]
        mid = [(px, py, cz + z - r) for px, py, _ in low]
        top = [(cx - x + r, cy - y + r, cz + z), (cx + x - r, cy - y + r, cz + z),
               (cx + x - r, cy + y - r, cz + z), (cx - x + r, cy + y - r, cz + z)]
        top_color = top_color or color
        for index, letter in enumerate("frkl"):
            j = (index + 1) % 4
            if letter not in skip:
                self.add([low[index], low[j], mid[j], mid[index]], [(0, 1, 2, 3)], key, color)
            self.add([mid[index], mid[j], top[j], top[index]], [(0, 1, 2, 3)], key, color)
        if "b" not in skip:
            self.add([low[3], low[2], low[1], low[0]], [(0, 1, 2, 3)], key, color)
        if "t" in skip:
            return
        if sag:
            middle = (cx, cy, cz + z - sag)
            self.add(top + [middle], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], key, top_color)
            return
        y0, y1 = cy - y + r, cy + y - r
        for strip in range(strips):
            a, b = y0 + (y1 - y0) * strip / strips, y0 + (y1 - y0) * (strip + 1) / strips
            tone = top_color if strip % 2 == 0 else mul(top_color, grey(0.88))
            self.add([(cx - x + r, a, cz + z), (cx + x - r, a, cz + z), (cx + x - r, b, cz + z), (cx - x + r, b, cz + z)],
                     [(0, 1, 2, 3)], key, tone)

    def taper(self, x, y, z0, z1, w0, w1, key, color=WHITE, top=False):
        """A square leg from width w0 at z0 to w1 at z1."""
        a, b = w0 / 2, w1 / 2
        low = [(x - a, y - a, z0), (x + a, y - a, z0), (x + a, y + a, z0), (x - a, y + a, z0)]
        high = [(x - b, y - b, z1), (x + b, y - b, z1), (x + b, y + b, z1), (x - b, y + b, z1)]
        for i in range(4):
            j = (i + 1) % 4
            self.add([low[i], low[j], high[j], high[i]], [(0, 1, 2, 3)], key, color)
        if top:
            self.add(high, [(0, 1, 2, 3)], key, color)

    def rect(self, x0, x1, y0, y1, z, key, color=WHITE, down=False):
        points = [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
        self.add(points, [(3, 2, 1, 0) if down else (0, 1, 2, 3)], key, color)

    def can(self, x, y, z0, radius, height, key, color=WHITE, sides=8, top_color=None, top_radius=None, inset=0.0):
        """An upright tin / pot. inset > 0 sinks the lid below the rim (an open pot)."""
        r1 = radius if top_radius is None else top_radius
        ring0 = [(x + radius * math.cos(TAU * k / sides), y + radius * math.sin(TAU * k / sides), z0) for k in range(sides)]
        ring1 = [(x + r1 * math.cos(TAU * k / sides), y + r1 * math.sin(TAU * k / sides), z0 + height) for k in range(sides)]
        for k in range(sides):
            j = (k + 1) % sides
            self.add([ring0[k], ring0[j], ring1[j], ring1[k]], [(0, 1, 2, 3)], key, color)
        lid = [(px, py, pz - inset) for px, py, pz in ring1] if inset else ring1
        self.add(lid, [tuple(range(sides))], key, top_color or color)

    def pipe(self, points, radius, key, color=WHITE, sides=5):
        """A bent tube through points (no caps)."""
        pts = [Vector(p) for p in points]
        count = len(pts)
        tangents = [(pts[min(i + 1, count - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(count)]
        ref = Vector((1, 0, 0))
        u = tangents[0].cross(ref).normalized()
        rings = []
        for i in range(count):
            t = tangents[i]
            u = (u - t * u.dot(t)).normalized()
            v = t.cross(u)
            rings.append([tuple(pts[i] + (u * math.cos(TAU * k / sides) + v * math.sin(TAU * k / sides)) * radius)
                          for k in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                self.add([a[k], a[j], b[j], b[k]], [(0, 1, 2, 3)], key, color)

    def move(self, start, matrix):
        """Transform the vertices added since index start."""
        for index in range(start, len(self.vertices)):
            self.vertices[index] = tuple(matrix @ Vector(self.vertices[index]))


def about(pivot, axis, degrees):
    """Rotation matrix about an axis through pivot."""
    return (Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(degrees), 4, axis)
            @ Matrix.Translation(-Vector(pivot)))


def finish(name, hard, color_fn, round_parts=None, round_fn=None):
    """Flat-shaded parts plus optional smooth-shaded round parts, joined into one mesh."""
    objects = [common.make_object(name, hard, color_fn, merge=0.0)]
    if round_parts is not None and round_parts.faces:
        objects.append(common.make_object(name + "_round", round_parts, round_fn or color_fn,
                                          smooth_angle=math.radians(50), merge=0.0005))
    for other in bpy.context.scene.objects:
        other.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    result = objects[0]
    result.name = name
    result.data.name = name
    return result


# ------------------------------------------------------------ 1. furniture

def bed():
    """Single bed, head (+Y) at the wall: panel head and foot boards, stained mattress, a faded
    blanket dragged half off with one corner thrown back, a flattened pillow."""
    p = P()
    key = "wood_furniture"
    # Head board: two posts to the floor, a cap rail, a thinner panel between.
    for x in (-0.445, 0.445):
        p.part((x, 0.94, 0.43), (0.07, 0.08, 0.86), key, WOOD, skip="bt")
    p.cbox((0, 0.94, 0.885), (0.96, 0.08, 0.05), key, WOOD, r=0.012)
    p.part((0, 0.945, 0.52), (0.82, 0.035, 0.68), key, mul(WOOD, grey(0.90)), skip="btlr")
    # Foot board.
    for x in (-0.455, 0.455):
        p.part((x, -0.955, 0.25), (0.05, 0.04, 0.50), key, WOOD)
    p.part((0, -0.955, 0.30), (0.86, 0.03, 0.32), key, mul(WOOD, grey(0.92)), skip="lr")
    # Side rails and the dark slat bed under the mattress.
    for x, skip in ((-0.4625, "fkr"), (0.4625, "fkl")):
        p.part((x, -0.0175, 0.30), (0.035, 1.835, 0.20), key, mul(WOOD, grey(0.95)), skip=skip, tones={"b": 0.6})
    p.rect(-0.445, 0.445, -0.935, 0.90, 0.215, "plastic", SHADOW, down=True)

    cloth = P()
    cloth.cbox((0, -0.0175, 0.45), (0.88, 1.80, 0.20), "fabric", (0.86, 0.81, 0.70), r=0.035)
    # Blanket: a draped strip over the foot two thirds; the head edge runs diagonally.
    blanket = (0.50, 0.58, 0.60)
    lining = (0.74, 0.76, 0.72)
    section = [(-0.449, 0.41), (-0.447, 0.535), (-0.405, 0.567), (0.0, 0.572), (0.405, 0.567), (0.447, 0.535), (0.449, 0.41)]
    rows = [-0.925, -0.62, -0.30, 0.0, 0.27]

    def at(i, j):
        x, z = section[i]
        y = rows[j]
        if j == len(rows) - 1:
            y -= 0.20 * max(0.0, (x + 0.05) / 0.5)
            if 0 < i < 6:
                z = 0.552
        elif j > 0 and 0 < i < 6:
            z += 0.016 * (vnoise(i * 1.7, j * 2.3, 5) - 0.35)
        return (x, y, z)
    for j in range(len(rows) - 1):
        for i in range(6):
            tone = 0.90 + 0.10 * _hash(i, j, 2)
            cloth.quad([at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)], "fabric", mul(blanket, grey(tone)))
    cloth.quad([at(i, 0) for i in range(6, -1, -1)], "fabric", mul(blanket, grey(0.85)), facing=FRONT)
    # The thrown-back fold along the head edge shows the paler lining.
    last = len(rows) - 1
    for i in range(1, 5):
        h0, h1 = Vector(at(i, last)), Vector(at(i + 1, last))
        a0, a1 = h0 + Vector((0, 0, 0.024)), h1 + Vector((0, 0, 0.024))
        b0, b1 = a0 + Vector((0, -0.13, 0.004)), a1 + Vector((0, -0.13, 0.004))
        cloth.quad([b0, b1, a1, a0], "fabric", lining, facing=UP)
        cloth.quad([b0 - Vector((0, 0, 0.026)), b1 - Vector((0, 0, 0.026)), b1, b0], "fabric", mul(lining, grey(0.85)), facing=FRONT)
        cloth.quad([h0, h1, a1, a0], "fabric", mul(lining, grey(0.9)), facing=BACK)
    start = len(cloth.vertices)
    cloth.cbox((-0.04, 0.665, 0.60), (0.60, 0.38, 0.105), "fabric", (0.88, 0.84, 0.70), r=0.04, sag=0.012)
    cloth.move(start, about((-0.04, 0.665, 0.6), "Z", 7))

    def stains(point, normal, key, color):
        if key != "fabric":
            return color
        blot = vnoise(point.x * 5.0 + 3, point.y * 4.0, 11)
        return mix(color, mul(color, (0.74, 0.66, 0.52)), max(0.0, blot - 0.5) * 1.6)
    wood_obj = common.make_object("bed", p, worn(0.25, 0.5), merge=0.0)
    cloth_obj = common.make_object("bed_cloth", cloth, worn(0.0001, 0.0, grain=0.12, dust=0.0, edge=1.06, extra=stains), merge=0.0)
    return join([wood_obj, cloth_obj], "bed")


def join(objects, name):
    for other in bpy.context.scene.objects:
        other.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    result = objects[0]
    result.name = name
    result.data.name = name
    return result


def table():
    """Dining table: thin chamfered top with a mottled worn surface, apron, tapered legs,
    an old newspaper and a plate left on it."""
    p = P()
    key = "wood_furniture"
    for x in (-0.59, 0.59):
        for y in (-0.37, 0.37):
            p.taper(x, y, 0.0, 0.70, 0.045, 0.065, key, WOOD_DARK)
    apron = mul(WOOD, grey(0.82))
    for y, facing in ((-0.385, FRONT), (0.385, BACK)):
        p.quad([(-0.56, y, 0.665), (0.56, y, 0.665), (0.56, y, 0.762), (-0.56, y, 0.762)], key, apron, facing)
    for x, facing in ((-0.605, LEFT), (0.605, RIGHT)):
        p.quad([(x, -0.34, 0.665), (x, 0.34, 0.665), (x, 0.34, 0.762), (x, -0.34, 0.762)], key, apron, facing)
    p.cbox((0, 0, 0.782), (1.32, 0.88, 0.04), key, WOOD, r=0.010, skip="t")
    p.rect(-0.66, 0.66, -0.44, 0.44, 0.762, key, WOOD_DARK, down=True)
    nx, ny = 4, 3
    for i in range(nx):
        for j in range(ny):
            x0, x1 = -0.65 + 1.30 * i / nx, -0.65 + 1.30 * (i + 1) / nx
            y0, y1 = -0.43 + 0.86 * j / ny, -0.43 + 0.86 * (j + 1) / ny
            p.rect(x0, x1, y0, y1, 0.802, key, WOOD)
    start = len(p.vertices)
    p.rect(-0.16, 0.16, -0.11, 0.11, 0.8035, "trim", (0.95, 0.92, 0.80))
    p.move(start, Matrix.Translation((0.22, -0.12, 0)) @ Matrix.Rotation(math.radians(17), 4, "Z"))

    def top_wear(point, normal, key, color):
        if key != "wood_furniture" or normal.z < 0.9 or point.z < 0.80:
            return color
        patch = vnoise(point.x * 3.1 + 5, point.y * 3.7 + 1, 7)
        ring = max(0.0, 1.0 - math.hypot(point.x + 0.33, point.y - 0.14) / 0.3)
        return mul(color, grey(0.80 + 0.26 * patch - 0.22 * ring))
    round_parts = P()
    round_parts.can(-0.31, 0.12, 0.802, 0.075, 0.016, "plastic", (0.30, 0.28, 0.22), sides=8, top_radius=0.105,
                    top_color=(0.25, 0.23, 0.18), inset=0.008)
    return finish("table", p, worn(0.3, 0.45, extra=top_wear), round_parts, worn(0.0001, 0.0, grain=0.0, dust=0.0))


def chair():
    """Wooden dining chair with a cracked vinyl seat pad. Back is +Y."""
    p = P()
    key = "wood_furniture"
    for x in (-0.205, 0.205):
        p.part((x, 0.21, 0.43), (0.05, 0.05, 0.86), key, WOOD_DARK)
        p.taper(x, -0.205, 0.0, 0.425, 0.036, 0.05, key, WOOD_DARK)
        skip = "fkb"
        p.part((x, 0.0, 0.18), (0.022, 0.37, 0.035), key, mul(WOOD_DARK, grey(0.9)), skip=skip)
    apron = mul(WOOD_DARK, grey(0.85))
    p.quad([(-0.18, -0.20, 0.365), (0.18, -0.20, 0.365), (0.18, -0.20, 0.425), (-0.18, -0.20, 0.425)], key, apron, FRONT)
    p.quad([(-0.18, 0.20, 0.365), (0.18, 0.20, 0.365), (0.18, 0.20, 0.425), (-0.18, 0.20, 0.425)], key, apron, BACK)
    for x, facing in ((-0.215, LEFT), (0.215, RIGHT)):
        p.quad([(x, -0.18, 0.365), (x, 0.185, 0.365), (x, 0.185, 0.425), (x, -0.18, 0.425)], key, apron, facing)
    p.cbox((0, -0.01, 0.44), (0.46, 0.45, 0.03), key, WOOD, r=0.008, skip="")
    p.cbox((0, -0.02, 0.4725), (0.40, 0.38, 0.035), "fabric", (0.46, 0.33, 0.26), r=0.014, sag=0.006)
    p.part((0, 0.21, 0.80), (0.36, 0.03, 0.10), key, WOOD, skip="lr")
    p.part((0, 0.21, 0.61), (0.36, 0.022, 0.05), key, WOOD, skip="lr")
    return finish("chair", p, worn(0.2, 0.5, edge=1.18))


def sofa():
    """Three-seat fabric sofa gone saggy: rounded arms and back, two sat-in seat cushions (one
    pulled askew), two slumped back cushions, a cloth left over one arm."""
    p = P()
    body = (0.50, 0.62, 0.52)
    cushion = (0.60, 0.73, 0.60)
    p.part((0, -0.02, 0.04), (1.76, 0.70, 0.08), "plastic", SHADOW, skip="btk")
    for x, skip in ((-0.83, "bk"), (0.83, "bk")):
        p.cbox((x, -0.0875, 0.335), (0.18, 0.635, 0.51), "fabric", body, r=0.045, skip=skip)
    p.cbox((0, 0.32, 0.47), (1.84, 0.18, 0.78), "fabric", body, r=0.045)
    p.part((0, -0.08, 0.22), (1.48, 0.62, 0.28), "fabric", mul(body, grey(0.9)), skip="btklr")
    for x, turn, pull in ((-0.37, 0.0, 0.0), (0.372, -3.0, -0.012)):
        start = len(p.vertices)
        p.cbox((x, -0.075, 0.43), (0.725, 0.61, 0.15), "fabric", cushion, r=0.04, skip="bk", sag=0.028)
        p.move(start, Matrix.Translation((0, pull, 0)) @ about((x, -0.075, 0.43), "Z", turn))
    for x, lean, roll, drop in ((-0.37, -11.0, 0.0, 0.0), (0.37, -15.0, 5.0, -0.02)):
        start = len(p.vertices)
        p.cbox((x, 0.165, 0.665), (0.71, 0.15, 0.34), "fabric", cushion, r=0.045)
        p.move(start, Matrix.Translation((0, 0, drop)) @ about((x, 0.165, 0.50), "Y", roll) @ about((x, 0.165, 0.50), "X", lean))
    # A cloth over the left arm: inner side, top and outer side, a few millimetres off the arm.
    throw = (0.70, 0.40, 0.30)
    x0, x1, y0, y1 = -0.927, -0.733, -0.30, -0.02
    profile = [(x1, 0.40), (x1, 0.55), (x1 - 0.045, 0.597), (x0 + 0.045, 0.597), (x0, 0.55), (x0, 0.30)]
    for (xa, za), (xb, zb) in zip(profile, profile[1:]):
        outward = Vector(((xa + xb) / 2 + 0.83, 0, (za + zb) / 2 - 0.42))
        p.quad([(xa, y0, za), (xb, y0, zb), (xb, y1, zb), (xa, y1, za)], "fabric", throw, outward)

    def fade(point, normal, key, color):
        if key != "fabric":
            return color
        blot = vnoise(point.x * 3.0 + 1, point.y * 5.0 + point.z * 4.0, 13)
        color = mix(color, mul(color, (0.72, 0.66, 0.56)), max(0.0, blot - 0.52) * 1.5)
        return mul(color, grey(0.86)) if abs(normal.y) < 0.3 and abs(point.x) < 0.74 and normal.z < 0.3 else color
    obj = finish("sofa", p, worn(0.2, 0.45, grain=0.10, dust=0.05, edge=1.08, extra=fade))
    return obj


def kitchen():
    """Korean sink unit: laminate doors and drawers on a recessed plinth, a stainless top with a
    sunken basin and upstand, a swan-neck tap, a two-ring table gas range with a pot on it."""
    p = P()
    laminate = (0.92, 0.90, 0.80)
    p.part((0, 0.01, 0.48), (1.90, 0.60, 0.76), "trim", mul(laminate, grey(0.62)), skip="bt")
    p.part((0, 0.03, 0.05), (1.86, 0.52, 0.10), "plastic", SHADOW, skip="btk")
    for index, x in enumerate((-0.64, 0.0, 0.64)):
        start = len(p.vertices)
        p.part((x, -0.30, 0.395), (0.622, 0.02, 0.53), "trim", mul(laminate, grey(0.96 + 0.04 * (index % 2))), skip="bk")
        p.part((x + (0.22 if index != 2 else -0.22), -0.325, 0.56), (0.022, 0.03, 0.14), "plastic", (0.06, 0.06, 0.055), skip="k")
        if index == 0:
            p.move(start, about((x - 0.29, -0.30, 0.64), "Y", 2.2))
        p.part((x, -0.30, 0.76), (0.622, 0.02, 0.16), "trim", laminate, skip="bk")
        p.part((x, -0.325, 0.775), (0.15, 0.03, 0.02), "plastic", (0.06, 0.06, 0.055), skip="k")
    # Stainless top: edge band, top around the basin, basin, upstand at the wall.
    top = (0.19, 0.185, 0.175)
    p.part((0, 0, 0.88), (1.96, 0.66, 0.04), "plastic", mul(top, grey(0.9)), skip="bt")
    xs, ys = [-0.98, -0.78, -0.30, 0.98], [-0.33, -0.21, 0.17, 0.33]
    for i in range(3):
        for j in range(3):
            if (i, j) != (1, 1):
                p.rect(xs[i], xs[i + 1], ys[j], ys[j + 1], 0.90, "plastic", top)
    basin = mul(top, grey(0.62))
    p.quad([(-0.78, -0.21, 0.90), (-0.30, -0.21, 0.90), (-0.32, -0.19, 0.76), (-0.76, -0.19, 0.76)], "plastic", basin, BACK)
    p.quad([(-0.78, 0.17, 0.90), (-0.30, 0.17, 0.90), (-0.32, 0.15, 0.76), (-0.76, 0.15, 0.76)], "plastic", basin, FRONT)
    p.quad([(-0.78, -0.21, 0.90), (-0.78, 0.17, 0.90), (-0.76, 0.15, 0.76), (-0.76, -0.19, 0.76)], "plastic", basin, RIGHT)
    p.quad([(-0.30, -0.21, 0.90), (-0.30, 0.17, 0.90), (-0.32, 0.15, 0.76), (-0.32, -0.19, 0.76)], "plastic", basin, LEFT)
    p.rect(-0.76, -0.32, -0.19, 0.15, 0.76, "plastic", mul(top, grey(0.42)))
    p.part((0, 0.32, 0.94), (1.96, 0.02, 0.08), "plastic", mul(top, grey(0.92)), skip="bk")
    p.part((-0.53, 0.25, 0.9125), (0.07, 0.05, 0.025), "plastic", (0.06, 0.06, 0.055))
    p.part((-0.495, 0.25, 0.935), (0.07, 0.016, 0.014), "plastic", (0.06, 0.06, 0.055))
    # Gas range.
    p.cbox((0.55, -0.01, 0.94), (0.58, 0.44, 0.08), "trim", (0.86, 0.86, 0.80), r=0.012, skip="bt")
    p.rect(0.272, 0.828, -0.218, 0.198, 0.98, "plastic", (0.07, 0.07, 0.07))
    for x in (0.42, 0.68):
        p.part((x, -0.236, 0.94), (0.045, 0.014, 0.045), "plastic", (0.06, 0.06, 0.06), skip="k")

    round_parts = P()
    round_parts.pipe([(-0.53, 0.25, 0.92), (-0.53, 0.25, 1.07), (-0.53, 0.215, 1.113), (-0.53, 0.12, 1.113), (-0.53, 0.085, 1.075)],
                     0.018, "plastic", (0.06, 0.06, 0.055), sides=5)
    for x in (0.42, 0.68):
        round_parts.can(x, 0.0, 0.98, 0.085, 0.016, "plastic", (0.05, 0.05, 0.05), sides=6, top_radius=0.07)
    round_parts.can(0.42, 0.0, 0.996, 0.105, 0.11, "plastic", (0.17, 0.17, 0.165), sides=8,
                    top_color=(0.10, 0.09, 0.08), inset=0.03)
    for side in (-1, 1):
        round_parts.part((0.42 + side * 0.125, 0.0, 1.085), (0.05, 0.05, 0.012), "plastic", (0.06, 0.06, 0.06), skip="")

    def grime(point, normal, key, color):
        if key == "trim" and normal.y < -0.5:
            run = vnoise(point.x * 9.0, 0.4, 5)
            drip = max(0.0, run - 0.45) * max(0.0, point.z - 0.1)
            color = mix(color, mul(color, (0.66, 0.60, 0.50)), drip * 2.2)
        if key == "plastic" and normal.z > 0.9 and point.z > 0.89:
            patch = vnoise(point.x * 4.0, point.y * 6.0, 9)
            color = mix(color, mul(color, (0.80, 0.66, 0.52)), max(0.0, patch - 0.45) * 1.4)
        return color
    return finish("kitchen", p, worn(0.3, 0.5, grain=0.06, dust=0.03, extra=grime),
                  round_parts, worn(0.0001, 0.0, grain=0.05, dust=0.0))


def shelf():
    """Bolted steel angle rack with board decks: boxes, paint tins and a tool box left on it."""
    p = P()
    paint = (0.50, 0.57, 0.62)
    for x in (-0.83, 0.83):
        for y in (-0.23, 0.23):
            p.part((x, y, 0.885), (0.04, 0.04, 1.77), "rust_metal", paint)
    decks = [0.17, 0.68, 1.19, 1.70]
    for index, z in enumerate(decks):
        tone = 0.92 if index % 2 else 1.0
        p.part((0, 0, z), (1.62, 0.46, 0.028), "wood_furniture", mul(WOOD, grey(tone)), skip="lr", tones={"b": 0.6})
        p.quad([(-0.81, -0.251, z - 0.05), (0.81, -0.251, z - 0.05), (0.81, -0.251, z + 0.014), (-0.81, -0.251, z + 0.014)],
               "rust_metal", paint, FRONT)
        for x, facing in ((-0.851, LEFT), (0.851, RIGHT)):
            p.quad([(x, -0.23, z - 0.05), (x, 0.23, z - 0.05), (x, 0.23, z + 0.014), (x, -0.23, z + 0.014)],
                   "rust_metal", paint, facing)
    for a, b in (((-0.81, 0.2), (0.81, 1.66)), ((-0.81, 1.66), (0.81, 0.2))):
        for facing, y in ((FRONT, 0.238), (BACK, 0.249)):
            p.quad([(a[0], y, a[1] - 0.02), (b[0], y, b[1] - 0.02), (b[0], y, b[1] + 0.02), (a[0], y, a[1] + 0.02)],
                   "rust_metal", mul(paint, grey(0.85)), facing)

    def carton(x, y, z, size, turn=0.0, tone=1.0):
        start = len(p.vertices)
        p.part((x, y, z + size[2] / 2), size, "trim", mul(KRAFT, grey(tone)))
        p.rect(x - size[0] / 2, x + size[0] / 2, y - 0.025, y + 0.025, z + size[2] + 0.001, "trim", mul(KRAFT, grey(tone * 0.72)))
        p.move(start, about((x, y, z), "Z", turn))
    d0, d1, d2 = (z + 0.014 for z in decks[:3])
    carton(-0.50, 0.0, d0, (0.46, 0.36, 0.30), 4)
    carton(0.47, 0.02, d1, (0.40, 0.34, 0.24), -3)
    carton(0.43, 0.01, d1 + 0.24, (0.30, 0.26, 0.17), 11, 0.9)
    carton(-0.52, 0.03, d2, (0.36, 0.30, 0.22), -6, 0.95)
    # Tool box with a handle.
    p.cbox((0.30, -0.02, d2 + 0.075), (0.42, 0.20, 0.15), "rust_metal", (0.85, 0.42, 0.36), r=0.02)
    p.part((0.30, -0.02, d2 + 0.16), (0.16, 0.022, 0.02), "plastic", (0.07, 0.07, 0.07))
    # A folded tarpaulin.
    p.cbox((-0.05, 0.0, d0 + 0.045), (0.38, 0.30, 0.09), "fabric", (0.42, 0.52, 0.66), r=0.03)

    round_parts = P()
    round_parts.can(0.36, 0.0, d0, 0.15, 0.33, "plastic", (0.17, 0.17, 0.15), sides=8, top_radius=0.16,
                    top_color=(0.13, 0.13, 0.12))
    for x, y, color in ((-0.56, -0.03, (0.80, 0.80, 0.78)), (-0.33, 0.04, (0.62, 0.70, 0.62)), (-0.11, -0.02, (0.84, 0.74, 0.58))):
        round_parts.can(x, y, d1, 0.085, 0.19, "rust_metal", color, sides=7, top_color=mul(color, grey(0.7)), inset=0.008)

    def rust(point, normal, key, color):
        if key != "rust_metal":
            return color
        patch = vnoise(point.x * 5.0 + point.y * 7.0, point.z * 5.0, 6)
        return mix(color, mul(color, (0.80, 0.56, 0.42)), max(0.0, patch - 0.5) * 1.5 + max(0.0, 1.0 - point.z / 0.25) * 0.5)
    return finish("shelf", p, worn(0.2, 0.4, dust=0.09, extra=rust), round_parts, worn(0.0001, 0.0, dust=0.08, extra=rust))


def counter():
    """Shop counter: worn laminate top with an overhang, panelled front, recessed kick plinth."""
    p = P()
    key = "wood_furniture"
    p.part((0, 0, 0.455), (1.65, 0.63, 0.71), key, WOOD_DARK, skip="bt")
    p.part((0, 0, 0.05), (1.59, 0.57, 0.10), "plastic", SHADOW, skip="bt")
    p.cbox((0, 0, 0.85), (1.74, 0.70, 0.08), "trim", (0.90, 0.88, 0.80), r=0.012)
    p.part((0, -0.3225, 0.47), (1.50, 0.015, 0.46), key, mul(WOOD, grey(0.95)), skip="k")
    for x in (-0.25, 0.25):
        p.part((x, -0.334, 0.47), (0.05, 0.012, 0.46), key, WOOD_DARK, skip="ktb")

    def scuffs(point, normal, key, color):
        if normal.y < -0.5 and point.z < 0.45:
            return mul(color, grey(0.78 + 0.22 * vnoise(point.x * 6.0, point.z * 9.0, 4)))
        return color
    return finish("counter", p, worn(0.3, 0.5, extra=scuffs))


# ------------------------------------------------------------ 2. containers

def cabinet():
    """Tall two-door wooden cupboard: frame-and-panel doors (one hanging ajar), moulded top."""
    p = P()
    key = "wood_furniture"
    p.part((0, 0, 0.63), (0.77, 0.43, 1.12), key, WOOD, skip="btf")
    p.part((0, -0.2, 0.63), (0.77, 0.03, 1.12), "plastic", SHADOW, skip="btklr")
    p.part((0, 0.005, 0.035), (0.71, 0.38, 0.07), "plastic", SHADOW, skip="btk")
    p.cbox((0, 0, 1.2105), (0.81, 0.46, 0.065), key, WOOD, r=0.014, skip="")
    front = -0.237
    for side in (-1, 1):
        start = len(p.vertices)
        x0, x1 = (0.012, 0.385) if side > 0 else (-0.385, -0.012)
        tone = mul(WOOD, grey(0.95 if side > 0 else 1.0))
        for x, facing in ((x0, LEFT), (x1, RIGHT)):
            p.quad([(x, front, 0.09), (x, -0.215, 0.09), (x, -0.215, 1.17), (x, front, 1.17)], key, mul(tone, grey(0.8)), facing)
        p.quad([(x0, front, 1.17), (x1, front, 1.17), (x1, -0.215, 1.17), (x0, -0.215, 1.17)], key, tone, UP)
        # Stiles and rails as a frame around two sunk panels; the bevels are lit from above.
        for z0, z1 in ((0.09, 0.63), (0.63, 1.17)):
            def ring(d):
                return [(x0 + d, z0 + d), (x1 - d, z0 + d), (x1 - d, z1 - d), (x0 + d, z1 - d)]
            outer, inner, sunk = ring(0.0), ring(0.055), ring(0.073)
            for i in range(4):
                j = (i + 1) % 4
                p.quad([(outer[i][0], front, outer[i][1]), (outer[j][0], front, outer[j][1]),
                        (inner[j][0], front, inner[j][1]), (inner[i][0], front, inner[i][1])], key, tone, FRONT)
                p.quad([(inner[i][0], front, inner[i][1]), (inner[j][0], front, inner[j][1]),
                        (sunk[j][0], front + 0.009, sunk[j][1]), (sunk[i][0], front + 0.009, sunk[i][1])],
                       key, mul(tone, grey((1.12, 0.85, 0.68, 0.85)[i])), FRONT)
            p.quad([(x, front + 0.009, z) for x, z in sunk], key, mul(tone, grey(0.9)), FRONT)
        handle_x = x0 + 0.03 if side > 0 else x1 - 0.03
        p.part((handle_x, front - 0.011, 0.66), (0.02, 0.022, 0.12), "plastic", (0.26, 0.20, 0.09), skip="k")
        if side > 0:
            p.move(start, about((0.385, -0.215, 0), "Z", 4.0))
    return finish("dev_cabinet", p, worn(0.3, 0.5, edge=1.0))


def crate():
    """Slatted timber crate: gaps between the slats show the dark inside, battens and a diagonal
    brace in front, a board lid with one board slipped."""
    p = P()
    p.part((0, 0, 0.245), (0.70, 0.52, 0.47), "plastic", SHADOW)
    for row in range(4):
        z = 0.0645 + row * 0.125
        tone = 0.88 + 0.12 * _hash(row, 1, 7)
        for y, skip in ((-0.28, "bk"), (0.28, "bf")):
            p.part((0, y, z), (0.75, 0.02, 0.105), "planks", grey(tone + 0.1), skip=skip)
        for x, skip in ((-0.365, "bfkr"), (0.365, "bfkl")):
            p.part((x, 0, z), (0.02, 0.54, 0.105), "planks", grey(tone * 0.95), skip=skip)
    for x in (-0.32, 0.32):
        p.part((x, -0.305, 0.25), (0.095, 0.03, 0.50), "planks_v", grey(0.84), skip="bk")
        p.part((x, 0.299, 0.25), (0.095, 0.018, 0.50), "planks_v", grey(0.84), skip="bf")
    brace = [(-0.2725, 0.03), (-0.2725, 0.125), (0.2725, 0.47), (0.2725, 0.375)]
    p.quad([(x, -0.318, z) for x, z in brace], "planks", grey(0.9), FRONT)
    p.quad([(brace[1][0], -0.318, brace[1][1]), (brace[2][0], -0.318, brace[2][1]),
            (brace[2][0], -0.29, brace[2][1]), (brace[1][0], -0.29, brace[1][1])], "planks", grey(0.95), UP)
    for index in range(4):
        y = -0.2175 + index * 0.145
        start = len(p.vertices)
        p.part((0, y, 0.491), (0.75, 0.139, 0.018), "planks", grey(0.86 + 0.14 * _hash(index, 3, 2)))
        if index == 2:
            p.move(start, Matrix.Translation((0.0, 0.0, 0.0)) @ about((0.3, y, 0.49), "Z", 3.5))
    for x in (-0.32, 0.32):
        p.part((x, 0, 0.509), (0.095, 0.60, 0.018), "planks_v", grey(0.80))
    return finish("dev_crate", p, worn(0.12, 0.35, grain=0.10, edge=1.0))


def chest():
    """Low timber chest: three boards a side (the middle one set back), steel corner straps,
    a thick lid of four boards with two battens, a hasp in front and a handle each end."""
    p = P()
    for x in (-0.28, 0.28):
        p.part((x, 0, 0.02), (0.09, 0.50, 0.04), "planks_v", grey(0.7), skip="bt")
    heights = [0.04, 0.193, 0.347, 0.50]
    for index, (z0, z1) in enumerate(zip(heights, heights[1:])):
        inset = 0.007 if index == 1 else 0.0
        skip = "bt" if index == 1 else ("b" if index == 0 else "t")
        tone = (0.90, 1.0, 0.94)[index]
        p.part((0, 0, (z0 + z1) / 2), (0.74 - 2 * inset, 0.49 - 2 * inset, z1 - z0), "planks", grey(tone), skip=skip,
               tones={"t": 0.6, "b": 0.6})
    strap = (0.80, 0.82, 0.84)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.373, sy * 0.248
            p.quad([(x, y, 0.04), (x - sx * 0.05, y, 0.04), (x - sx * 0.05, y, 0.50), (x, y, 0.50)], "rust_metal", strap,
                   Vector((0, sy, 0)))
            p.quad([(x, y, 0.04), (x, y - sy * 0.05, 0.04), (x, y - sy * 0.05, 0.50), (x, y, 0.50)], "rust_metal", strap,
                   Vector((sx, 0, 0)))
    p.cbox((0, 0, 0.5575), (0.80, 0.55, 0.115), "planks", grey(1.0), r=0.018, strips=4)
    for x in (-0.27, 0.27):
        p.part((x, 0, 0.6325), (0.075, 0.50, 0.035), "planks_v", grey(0.78))
    p.part((0, -0.251, 0.43), (0.07, 0.012, 0.13), "rust_metal", strap, skip="k")
    p.part((0, -0.278, 0.535), (0.055, 0.006, 0.09), "rust_metal", strap, skip="kt")
    for x in (-0.378, 0.378):
        p.part((x, 0, 0.36), (0.016, 0.14, 0.03), "rust_metal", strap, skip="")

    def rust(point, normal, key, color):
        if key != "rust_metal":
            return color
        return mix(color, mul(color, (0.80, 0.55, 0.40)), 0.25 + 0.5 * vnoise(point.x * 9.0 + point.y * 9.0, point.z * 9.0, 8))
    return finish("dev_storage_box", p, worn(0.12, 0.35, grain=0.10, extra=rust))


# ------------------------------------------------------------ table

# name -> (asset keys written from one build, builder)
MODELS = {
    "bed": (("buildings/bed",), bed),
    "table": (("buildings/table",), table),
    "chair": (("buildings/chair",), chair),
    "shelf": (("buildings/shelf",), shelf),
    "sofa": (("buildings/sofa",), sofa),
    "kitchen": (("buildings/kitchen",), kitchen),
    "counter": (("buildings/counter",), counter),
    "cabinet": (("dev_cabinet",), cabinet),
    "crate": (("dev_crate",), crate),
    "chest": (("dev_storage_box", "dev_storage_box_container"), chest),
}


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = arguments[arguments.index("--only") + 1].split(",") if "--only" in arguments else list(MODELS)
    common.reset_scene()
    for name in only:
        assets, builder = MODELS[name]
        for asset in assets:
            obj = builder()
            print("[furniture]", common.export(obj, asset, MAX_TRIANGLES))
            common.remove(obj)


if __name__ == "__main__":
    main()
