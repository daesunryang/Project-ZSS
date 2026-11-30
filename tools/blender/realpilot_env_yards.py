"""Step 2 environment pilot: yard boundaries, ground patches and yard props (branch art-real-env).

Run from the repository root with Blender 5.3:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_yards.py
  (optional: -- --only wood_fence,lawn   builds just those pieces)

Writes assets/models/realpilot/env/yards/<name>.glb (and the few building props of
MODELS whose asset key is not under yards/). Every piece keeps the pivot and bounds of its
Style A piece (tools/blender/assets_style_a_yards.py); see realpilot_env_common.py for the rules.

How the game stretches these (scripts/presentation/yard_decor_layout.gd):
  * fences are 2 m run pieces along X, scaled 0.45 to 1.5 along X, with ONE post at the -X end
  * lawn / drives are 1 m x 1 m patches scaled to the plot (drives also 0.32 in height)
  * props are placed unscaled (small_tree at 0.78)
Blender axes: X right, Y back, Z up. The Godot front (+Z) is Blender -Y.
"""

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_common as common  # noqa: E402
from realpilot_env_common import Parts, WHITE  # noqa: E402

TAU = math.tau
MOSS = (0.58, 0.70, 0.50)
RUST = (0.80, 0.52, 0.36)
DARK = (0.16, 0.16, 0.16)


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


def aged(reach=0.3, strength=1.0, tone=MOSS, grain=0.10, freq=5.0, extra=None):
    """Colour function: darker and greener towards the ground, plus blotchy grain."""
    def fn(point, normal, key, base):
        t = max(0.0, 1.0 - point.z / reach) ** 1.4 * strength
        color = mix(base, mul(base, tone), t)
        n = 1.0 - grain * vnoise(point.x * freq + point.z * freq * 1.3, point.y * freq + point.z * 0.7, 3)
        color = tuple(v * n for v in color)
        if extra is not None:
            color = extra(point, normal, key, color)
        return clamp3(color)
    return fn


# ------------------------------------------------------------ geometry helpers

class P(Parts):
    def obox(self, center, size, key, color=WHITE, rot=(0.0, 0.0, 0.0)):
        """A box turned by Euler XYZ angles about its centre."""
        turn = Euler(rot).to_matrix()
        x, y, z = (value / 2 for value in size)
        corners = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                   (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        self.add([tuple(Vector(center) + turn @ Vector(c)) for c in corners],
                 [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], key, color)

    def frustum(self, low, high, key, color=WHITE, top=True, bottom=True):
        """low / high: (x0, x1, y0, y1, z) rectangles."""
        verts = []
        for x0, x1, y0, y1, z in (low, high):
            verts += [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]
        faces = [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        if bottom:
            faces.append((3, 2, 1, 0))
        if top:
            faces.append((4, 5, 6, 7))
        self.add(verts, faces, key, color)

    def prism(self, outline, y0, y1, key, color=WHITE, front_color=None, back_color=None):
        """outline: (x, z) points, counter-clockwise seen from -Y. Extruded from y0 (front) to y1."""
        n = len(outline)
        verts = [(x, y, z) for y in (y0, y1) for x, z in outline]
        self.add(verts, [tuple(range(n))], key, front_color or color)
        self.add(verts, [tuple(range(2 * n - 1, n - 1, -1))], key, back_color or color)
        self.add(verts, [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)], key, color)

    def pipe(self, points, radius, key, color=WHITE, sides=8, radii=None, caps=True, v_per_m=1.0, spin=0.0):
        """A bent tube through points with shared rings. UV: u once around, v along the length."""
        pts = [Vector(p) for p in points]
        count = len(pts)
        radii = radii or [radius] * count
        tangents = [(pts[min(i + 1, count - 1)] - pts[max(i - 1, 0)]).normalized() for i in range(count)]
        first = tangents[0]
        ref = Vector((0, 0, 1)) if abs(first.z) < 0.9 else Vector((1, 0, 0))
        u = first.cross(ref).normalized()
        verts, lengths = [], [0.0]
        for i in range(count):
            t = tangents[i]
            u = (u - t * u.dot(t)).normalized()
            v = t.cross(u)
            for k in range(sides):
                a = TAU * k / sides + spin
                verts.append(tuple(pts[i] + (u * math.cos(a) + v * math.sin(a)) * radii[i]))
            if i:
                lengths.append(lengths[-1] + (pts[i] - pts[i - 1]).length)
        faces, uvs = [], []
        for i in range(count - 1):
            for k in range(sides):
                j = (k + 1) % sides
                faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
                v0, v1 = lengths[i] * v_per_m, lengths[i + 1] * v_per_m
                uvs.append([(k / sides, v0), ((k + 1) / sides, v0), ((k + 1) / sides, v1), (k / sides, v1)])
        if caps:
            last = (count - 1) * sides
            faces += [tuple(reversed(range(sides))), tuple(range(last, last + sides))]
            uvs += [[(0.5, 0.5)] * sides, [(0.5, 0.5)] * sides]
        self.add(verts, faces, key, color, uvs)

    def lathe(self, profile, key, color=WHITE, sides=12, center=(0.0, 0.0)):
        """profile: (radius, z) going up the outside. A radius of 0 closes the surface."""
        verts = []
        for r, z in profile:
            r = max(r, 0.0001)
            for k in range(sides):
                a = TAU * k / sides
                verts.append((center[0] + r * math.cos(a), center[1] + r * math.sin(a), z))
        faces = []
        for i in range(len(profile) - 1):
            for k in range(sides):
                j = (k + 1) % sides
                faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
        self.add(verts, faces, key, color)

    def grid(self, nu, nv, fn, key, color=WHITE, uv_fn=None, both=False):
        """fn(i, j) -> point for i in 0..nu, j in 0..nv. Faces look along +u x +v."""
        verts = [tuple(fn(i, j)) for j in range(nv + 1) for i in range(nu + 1)]
        faces, uvs = [], []
        for j in range(nv):
            for i in range(nu):
                a = j * (nu + 1) + i
                corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                faces.append((a, a + 1, a + nu + 2, a + nu + 1))
                if uv_fn is not None:
                    uvs.append([uv_fn(*c) for c in corners])
        self.add(verts, faces, key, color, uvs or None)
        if both:
            self.add(verts, [tuple(reversed(f)) for f in faces], key, color,
                     [list(reversed(u)) for u in uvs] if uvs else None)

    def move(self, start, matrix):
        """Transform the vertices added since index start."""
        for index in range(start, len(self.vertices)):
            self.vertices[index] = tuple(matrix @ Vector(self.vertices[index]))

    def fit(self, start, x=None, y=None, z=None):
        """Stretch the vertices added since start so their extent becomes (low, high) per axis.

        A None end keeps that end where it is.
        """
        for axis, wanted in enumerate((x, y, z)):
            if wanted is None:
                continue
            values = [self.vertices[i][axis] for i in range(start, len(self.vertices))]
            low, high = min(values), max(values)
            new_low = low if wanted[0] is None else wanted[0]
            new_high = high if wanted[1] is None else wanted[1]
            scale = (new_high - new_low) / (high - low)
            for index in range(start, len(self.vertices)):
                vertex = list(self.vertices[index])
                vertex[axis] = new_low + (vertex[axis] - low) * scale
                self.vertices[index] = tuple(vertex)


def about(pivot, axis, angle):
    """Rotation matrix about an axis through pivot."""
    return Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(-Vector(pivot))


def build(name, parts, color_fn=None, bevel=0.0, smooth=None, merge=0.0, segments=1):
    return common.make_object(name, parts, color_fn, bevel=bevel, bevel_segments=segments,
                              smooth_angle=smooth, merge=merge)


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
    if len(result.data.materials) > common.MAX_SURFACES:
        raise ValueError(f"{name}: {len(result.data.materials)} materials")
    return result


# ------------------------------------------------------------ foliage

def leaf_card(p, rng, at, outward, size, repeats_per_m, color, cup=0.16, tilt=0.75):
    """One cupped six-sided leaf card facing roughly outward. UVs are a random window of the texture."""
    jitter = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
    normal = (outward + jitter * tilt).normalized()
    if normal.dot(outward) < 0:
        normal = -normal
    side = normal.cross(Vector((0, 0, 1)))
    side = side.normalized() if side.length > 0.01 else Vector((1, 0, 0))
    up = normal.cross(side)
    turn = rng.uniform(0, TAU)
    u0, v0 = rng.random(), rng.random()
    reach = size * 0.5 * repeats_per_m
    verts = [tuple(at + normal * cup * size)]
    uvs_ring = []
    for k in range(6):
        a = TAU * k / 6
        r = size * 0.5 * rng.uniform(0.82, 1.12)
        verts.append(tuple(at + (side * math.cos(a) + up * math.sin(a)) * r))
        uvs_ring.append((u0 + math.cos(a + turn) * reach, v0 + math.sin(a + turn) * reach))
    faces = [(0, 1 + k, 1 + (k + 1) % 6) for k in range(6)]
    uvs = [[(u0, v0), uvs_ring[k], uvs_ring[(k + 1) % 6]] for k in range(6)]
    p.add(verts, faces, "leaves", color, uvs)


def leaf_clump(p, rng, center, radii, count, card, repeats_per_m, low=-0.35, tint=WHITE, inner=0.55):
    """Cards spread through an ellipsoid shell, darker inside and below."""
    center = Vector(center)
    for _ in range(count):
        while True:
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            if d.z > low:
                break
        depth = rng.uniform(0.58, 1.0)
        at = center + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * depth
        shade = inner + (1.0 - inner) * ((depth - 0.58) / 0.42) ** 0.8
        shade *= 0.80 + 0.20 * (d.z * 0.5 + 0.5)
        hue = rng.uniform(-1, 1)
        color = mul(tint, (shade * (1.0 + 0.06 * hue), shade, shade * (1.0 - 0.10 * max(hue, 0.0))))
        leaf_card(p, rng, at, (at - center).normalized(), card * rng.uniform(0.8, 1.2), repeats_per_m, clamp3(color))


def round_leaf_normals(obj, centers, lift=0.3):
    """Light the leaf cards as a volume: normals point away from the nearest clump centre."""
    mesh = obj.data
    slots = [i for i, mat in enumerate(mesh.materials) if mat.name == "rp_leaves"]
    centers = [Vector(c) for c in centers]
    for polygon in mesh.polygons:
        if polygon.material_index in slots:
            polygon.use_smooth = True
    mesh.update()
    normals = [tuple(corner.vector) for corner in mesh.corner_normals]
    for polygon in mesh.polygons:
        if polygon.material_index not in slots:
            continue
        for loop in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[loop].vertex_index].co
            nearest = min(centers, key=lambda c: (point - c).length_squared)
            normal = (point - nearest).normalized() + Vector((0, 0, lift))
            normals[loop] = tuple(normal.normalized())
    mesh.normals_split_custom_set(normals)


# ------------------------------------------------------------ 1. boundaries and ground patches

def wood_fence():
    """Low picket fence: one post at -X, two rails behind, uneven pickets, one gone, one snapped."""
    rng = random.Random(11)
    post = P()
    post.box((-0.935, 0, 0.385), (0.13, 0.13, 0.77), "planks", grey(0.95))
    post.add([(-1.0, -0.065, 0.77), (-0.87, -0.065, 0.77), (-0.87, 0.065, 0.77), (-1.0, 0.065, 0.77),
              (-0.935, 0, 0.81)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "planks", grey(0.92))
    post_obj = build("post", post, aged(0.32), bevel=0.008, merge=0.0005)

    boards = P()
    for z, shade in ((0.27, 0.86), (0.58, 0.92)):
        boards.box((0.0625, -0.025, z), (1.875, 0.04, 0.075), "planks", grey(shade))
    pitch = 0.143
    for i in range(13):
        if i == 8:
            continue
        xc = -0.80 + i * pitch + rng.uniform(-0.006, 0.006)
        width = 0.094 + rng.uniform(-0.007, 0.006)
        z0 = 0.045 + rng.uniform(0.0, 0.03)
        z1 = 0.725 + rng.uniform(-0.02, 0.02)
        tip, lean, apex = 0.045, math.radians(rng.uniform(-1.2, 1.2)), 0.0
        if i == 4:
            lean = math.radians(6.5)
        if i == 10:
            z1, tip, apex = 0.47, 0.05, 0.03
        tone = rng.uniform(0.86, 1.0)
        warm = rng.uniform(-0.04, 0.04)
        color = (tone + warm, tone, tone - warm)
        half = width / 2
        outline = [(-half, z0), (half, z0), (half, 0.24), (half, z1), (apex, z1 + tip), (-half, z1 - (0.03 if i == 10 else 0)),
                   (-half, 0.24)]
        start = len(boards.vertices)
        verts = [(x, y, z) for y in (-0.068, -0.046) for x, z in outline]
        n = len(outline)
        faces = [(0, 1, 2, 6), (6, 2, 3, 4, 5), (n + 6, n + 2, n + 1, n), (n + 5, n + 4, n + 3, n + 2, n + 6)]
        faces += [(k, k + n, (k + 1) % n + n, (k + 1) % n) for k in range(n)]
        boards.add(verts, faces, "planks", color)
        boards.move(start, Matrix.Translation((xc, 0, 0)) @ about((0, 0, 0.58), "Y", lean))
    boards_obj = build("boards", boards, aged(0.34, 1.1))
    return join([post_obj, boards_obj], "wood_fence")


def block_wall():
    """Low concrete block wall: three courses with recessed joints and a precast coping."""
    rng = random.Random(5)
    wall = P()
    wall.box((0, 0, 0.26), (2.0, 0.206, 0.52), "concrete", grey(0.45))
    course = 0.52 / 3
    for row in range(3):
        joints = (-1, -0.5, 0, 0.5, 1) if row % 2 == 0 else (-1, -0.75, -0.25, 0.25, 0.75, 1)
        for low, high in zip(joints, joints[1:]):
            # Blocks stop flush at the piece ends so that a run has no double joint.
            x0 = low + (0.006 if low > -1 else 0.0)
            x1 = high - (0.006 if high < 1 else 0.0)
            tone = rng.uniform(0.88, 1.0)
            wall.box(((x0 + x1) / 2, 0, row * course + course / 2 + 0.003), (x1 - x0, 0.23, course - 0.012),
                     "concrete", (tone, tone, tone * rng.uniform(0.95, 1.0)))

    def stains(point, normal, key, color):
        # Water marks run down from the coping, strongest where the noise says so.
        wet = max(0.0, (point.z - 0.30) / 0.22) * (0.10 + 0.22 * vnoise(point.x * 2.3, 1.7, 9))
        return mix(color, mul(color, (0.62, 0.64, 0.60)), wet * 2.2)
    wall_obj = build("blocks", wall, aged(0.24, 0.7, extra=stains))

    cap = P()
    for x0, x1 in ((-1.0, -0.004), (0.004, 1.0)):
        cap.box(((x0 + x1) / 2, 0, 0.563), (x1 - x0, 0.36, 0.086), "concrete", grey(0.93))

    def lichen(point, normal, key, color):
        patch = vnoise(point.x * 3.0 + 2, point.y * 9.0, 4)
        color = mix(color, mul(color, (0.70, 0.76, 0.62)), max(0.0, patch - 0.45) * 2.0)
        return mul(color, grey(0.80)) if normal.z < -0.5 else color
    cap_obj = build("coping", cap, aged(0.0001, 0.0, extra=lichen), bevel=0.012)
    return join([wall_obj, cap_obj], "block_wall")


def chain_fence():
    """Chain link: see-through mesh sheet on a round post with a top rail and a bottom wire."""
    metal = P()
    metal.lathe([(0.05, 0.0), (0.05, 0.03), (0.032, 0.05), (0.032, 0.785), (0.037, 0.785), (0.037, 0.80),
                 (0.022, 0.82), (0.0, 0.82)], "rust_metal", WHITE, sides=10, center=(-0.94, 0.0))
    metal.pipe([(-1.0, 0, 0.775), (1.0, 0, 0.775)], 0.019, "rust_metal", WHITE, sides=8)
    metal.pipe([(-1.0, -0.03, 0.05), (-0.3, -0.03, 0.045), (0.4, -0.03, 0.04), (1.0, -0.03, 0.05)], 0.005,
               "rust_metal", grey(0.7), sides=4)

    def rusty(point, normal, key, color):
        streak = vnoise(point.x * 7.0, point.z * 2.0, 6)
        low = max(0.0, 1.0 - point.z / 0.25)
        return mix(color, mul(color, RUST), max(0.0, streak - 0.55) * 1.0 + low * 0.5)
    metal_obj = build("metal", metal, aged(0.2, 0.6, extra=rusty), smooth=math.radians(50), merge=0.0005)

    sheet = P()
    nu, nv = 10, 4
    z_low, z_high = 0.035, 0.775

    def bump(x, middle, width):
        t = (x - middle) / width
        return math.cos(t * math.pi / 2) ** 2 if abs(t) < 1 else 0.0

    def at(i, j):
        x = -1.0 + 2.0 * i / nu
        v = j / nv
        z = z_low + (z_high - z_low) * v
        sag = bump(x, 0.35, 0.5)
        curl = bump(x, -0.45, 0.32)
        y = -0.034 - 0.028 * sag * math.sin(math.pi * v) - 0.034 * curl * (1 - v) ** 3
        z += -0.075 * sag * v ** 3 + 0.075 * curl * (1 - v) ** 4
        return (x, y, z)

    def uv(i, j):
        return (2.0 * i / nu, (z_low + (z_high - z_low) * j / nv))
    sheet.grid(nu, nv, at, "chain_link", WHITE, uv)

    def wire(point, normal, key, color):
        low = max(0.0, 1.0 - point.z / 0.4)
        patch = vnoise(point.x * 2.5, point.z * 3.0, 2)
        return mix((0.95, 0.95, 0.95), (0.80, 0.62, 0.48), low * 0.7 + max(0.0, patch - 0.5) * 0.9)
    sheet_obj = build("sheet", sheet, wire, smooth=math.radians(60))
    return join([metal_obj, sheet_obj], "chain_fence")


def lawn():
    """Flat 1 m patch scaled to the plot. Edges are neutral so that neighbouring patches match."""
    p = P()
    n = 8
    p.grid(n, n, lambda i, j: (-0.5 + i / n, -0.5 + j / n, 0.0), "grass")

    def color(point, normal, key, base):
        if 0.5 - max(abs(point.x), abs(point.y)) < 0.0001:
            return (0.93, 0.95, 0.90)
        a = vnoise(point.x * 3.1 + 7, point.y * 3.1 + 3, 5)
        b = vnoise(point.x * 6.3 + 1, point.y * 6.3 + 9, 8)
        tone = mix((0.76, 0.84, 0.70), (1.0, 1.0, 0.97), a)
        return clamp3(mix(tone, (1.0, 0.90, 0.68), max(0.0, b - 0.6) * 2.0))
    return build("lawn", p, color)


def gravel_drive():
    """Gravel strip: scalloped, feathered long edges, darker wheel tracks, weeds in the middle."""
    p = P()
    nu, nv = 8, 14

    def at(i, j):
        x, y = -0.5 + i / nu, -0.5 + j / nv
        z = 0.008 + 0.001 * vnoise(i * 1.3, j * 1.3, 3)
        if i in (0, nu):
            pull = 0.0 if j in (0, 5, 10, nv) else 0.25 + 0.75 * _hash(i, j, 4)
            x *= 1.0 - 0.075 * pull
            z = 0.0005
        elif i in (1, nu - 1):
            x += (0.012 * (_hash(i, j, 7) - 0.5)) if 0 < j < nv else 0.0
            z = 0.006
        return (x, y, z)
    p.grid(nu, nv, at, "gravel")

    def color(point, normal, key, base):
        ax = abs(point.x)
        if point.z < 0.003:
            return (0.62, 0.62, 0.52)
        tone = grey(0.90 + 0.10 * vnoise(point.x * 5, point.y * 5, 2))
        if ax > 0.3:
            return mul(tone, (0.84, 0.84, 0.76))
        if 0.2 < ax < 0.3:
            return mul(tone, (0.80, 0.77, 0.72))
        if ax < 0.05:
            return mul(tone, (0.86, 0.94, 0.80))
        return tone
    return build("gravel_drive", p, color)


def concrete_drive():
    """Three cast slabs with dark joints, a crack, an oil stain, mossy edges and a chipped corner."""
    p = P()
    xs = [-0.5, -0.468, -0.22, 0.0, 0.22, 0.468, 0.5]
    ys = [-0.5, -0.39, -0.28, -0.171, -0.170, -0.164, -0.163, -0.06, 0.05, 0.163, 0.164, 0.170, 0.171,
          0.24, 0.2965, 0.2975, 0.3005, 0.3015, 0.40, 0.5]
    groove = {4, 5, 10, 11, 15, 16}
    top = 0.012

    def at(i, j):
        x, y = xs[i], ys[j]
        if 14 <= j <= 17 and 0 < i < 6:
            y += 0.05 * (_hash(i, 1, 9) - 0.5)
        if (i, j) == (6, 0):
            x, y = 0.474, -0.486
        return (x, y, 0.0095 if j in groove else top)
    p.grid(len(xs) - 1, len(ys) - 1, at, "concrete")
    border = [(i, 0) for i in range(len(xs))] + [(len(xs) - 1, j) for j in range(1, len(ys))]
    border += [(i, len(ys) - 1) for i in range(len(xs) - 2, -1, -1)] + [(0, j) for j in range(len(ys) - 2, 0, -1)]
    ring = [at(i, j) for i, j in border]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        p.add([a, b, (b[0], b[1], 0.0), (a[0], a[1], 0.0)], [(1, 0, 3, 2)], "concrete", grey(0.6))

    def color(point, normal, key, base):
        if point.z < 0.0105:
            return grey(0.42) if point.z > 0.005 else grey(0.6)
        tone = grey(0.86 + 0.14 * vnoise(point.x * 4 + 3, point.y * 4, 6))
        if abs(point.x) > 0.46:
            tone = mul(tone, (0.70, 0.78, 0.64))
        oil = math.hypot(point.x - 0.0, point.y + 0.335)
        if oil < 0.08:
            tone = mul(tone, (0.55, 0.53, 0.50))
        return tone
    return build("concrete_drive", p, color)


# ------------------------------------------------------------ 2. yard props

def mailbox():
    wood = P()
    wood.box((0, 0, 0.30), (0.09, 0.09, 0.60), "planks", (0.86, 0.83, 0.78))
    wood.box((0, 0, 0.612), (0.17, 0.42, 0.026), "planks", (0.80, 0.78, 0.74))
    wood.obox((0, 0.105, 0.50), (0.045, 0.03, 0.27), "planks", (0.78, 0.76, 0.72), rot=(math.radians(-42), 0, 0))
    wood_obj = build("wood", wood, aged(0.3), bevel=0.006)

    paint = (0.85, 1.0, 0.96)
    body = P()
    half, z0, spring, crown = 0.146, 0.625, 0.725, 0.842
    arch = [(-half, z0), (half, z0)] + [(half * math.cos(math.pi * k / 10), spring + (crown - spring) * math.sin(math.pi * k / 10))
                                        for k in range(11)]
    body.prism(arch, -0.235, 0.24, "rust_metal", paint, front_color=DARK)
    start = len(body.vertices)
    door = [((x * 0.97), z0 + (z - z0) * 0.97) for x, z in arch]
    body.prism(door, -0.245, -0.237, "rust_metal", mul(paint, grey(0.92)))
    body.box((0, -0.252, 0.80), (0.05, 0.014, 0.02), "rust_metal", grey(0.45))
    body.move(start, about((0, -0.237, z0), "X", math.radians(11)))
    body.box((half + 0.007, -0.085, 0.79), (0.012, 0.03, 0.17), "rust_metal", (0.70, 0.30, 0.26))
    body.box((half + 0.007, -0.135, 0.8565), (0.012, 0.12, 0.055), "rust_metal", (0.78, 0.32, 0.27))

    def rust(point, normal, key, color):
        low = max(0.0, 1.0 - (point.z - z0) / 0.07)
        patch = vnoise(point.y * 9, point.z * 9 + point.x * 5, 3)
        return mix(color, mul(color, RUST), low * 0.6 + max(0.0, patch - 0.62) * 1.2)
    body_obj = build("body", body, aged(0.0001, 0.0, extra=rust), smooth=math.radians(30))
    return join([wood_obj, body_obj], "mailbox")


def shrub():
    rng = random.Random(21)
    p = P()
    centers = [(-0.25, -0.01, 0.20), (0.19, 0.08, 0.22), (0.03, -0.16, 0.30)]
    radii = [(0.27, 0.26, 0.24), (0.31, 0.28, 0.27), (0.28, 0.26, 0.28)]
    start = len(p.vertices)
    for center, size in zip(centers, radii):
        leaf_clump(p, rng, center, size, 44, 0.25, 3.2, low=-0.45, inner=0.5)
    p.fit(start, x=(-0.511, 0.505), y=(-0.369, 0.426), z=(0.0, 0.58))
    for k in range(5):
        a = TAU * k / 5 + 0.4
        tip = (0.26 * math.cos(a), 0.22 * math.sin(a), 0.36)
        p.pipe([(0.05 * math.cos(a), 0.05 * math.sin(a), 0.0), (0.13 * math.cos(a), 0.11 * math.sin(a), 0.2), tip],
               0.016, "bark", grey(0.75), sides=4, radii=[0.018, 0.013, 0.007], v_per_m=4.0)
    obj = build("shrub", p)
    round_leaf_normals(obj, [(c[0], c[1], c[2] - 0.08) for c in centers], 0.25)
    return obj


def small_tree():
    rng = random.Random(33)
    p = P()
    trunk = [(0, 0, 0), (0.012, 0.008, 0.25), (0.02, 0.01, 0.6), (0.04, 0.02, 1.0), (0.05, 0.03, 1.45), (0.055, 0.03, 1.85)]
    p.pipe(trunk, 0.08, "bark", grey(0.9), sides=8, radii=[0.095, 0.078, 0.07, 0.06, 0.046, 0.026], v_per_m=2.2)
    for path, thick in (([(0.03, 0.015, 0.88), (-0.17, 0.0, 1.27), (-0.38, -0.01, 1.52)], 0.04),
                        ([(0.045, 0.025, 1.22), (0.2, -0.06, 1.52), (0.34, -0.09, 1.74)], 0.036),
                        ([(0.05, 0.03, 1.5), (0.03, 0.09, 1.8), (0.02, 0.13, 2.02)], 0.03)):
        p.pipe(path, thick, "bark", grey(0.85), sides=5, radii=[thick, thick * 0.7, thick * 0.4], v_per_m=3.0)
    centers = [(-0.36, -0.01, 1.54), (0.32, -0.09, 1.75), (0.02, 0.13, 2.03), (0.0, 0.0, 1.72)]
    radii = [(0.52, 0.48, 0.44), (0.50, 0.50, 0.46), (0.50, 0.46, 0.48), (0.36, 0.36, 0.34)]
    counts = [58, 58, 58, 22]
    start = len(p.vertices)
    for center, size, count in zip(centers, radii, counts):
        leaf_clump(p, rng, center, size, count, 0.40, 2.3, low=-0.6, inner=0.5)
    p.fit(start, x=(-0.919, 0.86), y=(-0.62, 0.626), z=(None, 2.56))

    def bark(point, normal, key, color):
        if key != "bark":
            return color
        return mix(mul(color, MOSS), color, min(1.0, point.z / 0.5))
    obj = build("small_tree", p, bark, smooth=None)
    for polygon in obj.data.polygons:
        if obj.data.materials[polygon.material_index].name == "rp_bark":
            polygon.use_smooth = True
    round_leaf_normals(obj, [(c[0], c[1], c[2] - 0.12) for c in centers], 0.2)
    return obj


def flowerbed():
    """Brick planter left to itself: dry stalks and weeds in cracked soil."""
    rng = random.Random(8)
    wall = P()
    for y in (-0.235, 0.235):
        wall.box((0, y, 0.099), (1.75, 0.09, 0.198), "brick", grey(0.95))
    for x in (-0.829, 0.829):
        wall.box((x, 0, 0.099), (0.092, 0.379, 0.198), "brick", grey(0.9))

    def top(point, normal, key, color):
        patch = vnoise(point.x * 4, point.y * 6, 12)
        return mix(color, mul(color, (0.62, 0.70, 0.55)), max(0.0, point.z - 0.15) * 6 * patch)
    wall_obj = build("wall", wall, aged(0.2, 0.9, extra=top), bevel=0.008)

    p = P()
    p.grid(8, 3, lambda i, j: (-0.79 + 1.58 * i / 8, -0.195 + 0.39 * j / 3,
                               0.150 + 0.035 * vnoise(i * 0.9, j * 0.9, 4) * (0 < j < 3)), "dirt", grey(0.9))
    start = len(p.vertices)
    for i in range(7):
        base = Vector((-0.66 + i * 0.22 + rng.uniform(-0.04, 0.04), rng.uniform(-0.09, 0.09), 0.155))
        dry = i % 3 != 1
        height = rng.uniform(0.20, 0.31)
        for _ in range(5 if dry else 7):
            a = rng.uniform(0, TAU)
            lean = rng.uniform(0.15, 0.55) if dry else rng.uniform(0.4, 0.9)
            up = Vector((math.cos(a) * lean, math.sin(a) * lean, 1.0)).normalized()
            side = up.cross(Vector((math.sin(a), -math.cos(a), 0.3))).normalized()
            tall = height * rng.uniform(0.7, 1.0) * (1.0 if dry else 0.6)
            wide = rng.uniform(0.13, 0.19)
            mid = base + up * tall * 0.5 + Vector((0, 0, 0.0))
            tip = base + up * tall + Vector((math.cos(a), math.sin(a), 0)) * tall * 0.25
            verts = [base - side * wide * 0.3, base + side * wide * 0.3, mid + side * wide * 0.5, mid - side * wide * 0.5,
                     tip + side * wide * 0.45, tip - side * wide * 0.45]
            u0, v0, s = rng.random(), rng.random(), 0.55
            w = wide * 3.0
            uvs = [[(u0, v0), (u0 + w, v0), (u0 + w, v0 + s / 2), (u0, v0 + s / 2)],
                   [(u0, v0 + s / 2), (u0 + w, v0 + s / 2), (u0 + w, v0 + s), (u0, v0 + s)]]
            shade = rng.uniform(0.75, 1.0)
            color = (shade * 0.85, shade * 0.68, shade * 0.44) if dry else (shade * 0.72, shade * 0.86, shade * 0.66)
            p.add([tuple(v) for v in verts], [(0, 1, 2, 3), (3, 2, 4, 5)], "leaves", color, uvs)
    p.fit(start, z=(None, 0.48))
    plants = build("plants", p, aged(0.0001, 0.0, grain=0.2, freq=9))
    obj = join([wall_obj, plants], "flowerbed")
    return obj


def trash_bin():
    """Wheelie bin: tapered body, lid ajar, two wheels and the pull bar at the back (+Y)."""
    paint = (0.60, 0.80, 0.66)
    body = P()
    body.frustum((-0.21, 0.21, -0.20, 0.17, 0.03), (-0.275, 0.275, -0.285, 0.265, 0.835), "rust_metal", paint)
    body.frustum((-0.268, 0.268, -0.268, 0.25, 0.60), (-0.283, 0.283, -0.285, 0.266, 0.665), "rust_metal",
                 mul(paint, grey(0.92)), top=False, bottom=False)
    body.box((0, -0.008, 0.846), (0.594, 0.585, 0.032), "rust_metal", mul(paint, grey(0.9)))

    def grime(point, normal, key, color):
        run = vnoise(point.x * 8 + point.y * 8, 0.5, 5)
        down = max(0.0, 1.0 - point.z / 0.84)
        color = mix(color, mul(color, RUST), max(0.0, run - 0.5) * 1.6 * (0.3 + down))
        return mix(color, mul(color, (0.6, 0.58, 0.52)), max(0.0, 1.0 - point.z / 0.3))
    body_obj = build("body", body, aged(0.2, 0.4, extra=grime), bevel=0.014)

    lid = P()
    start = len(lid.vertices)
    lid.box((0, 0.0, 0.882), (0.61, 0.61, 0.036), "plastic", (0.20, 0.27, 0.22))
    lid.box((0, -0.293, 0.872), (0.24, 0.03, 0.03), "plastic", (0.17, 0.22, 0.18))
    lid.move(start, about((0, 0.29, 0.864), "X", math.radians(-3.6)))

    def faded(point, normal, key, color):
        return mix(color, (0.34, 0.38, 0.34), 0.7) if normal.z > 0.5 else color
    lid_obj = build("lid", lid, aged(0.0001, 0.0, grain=0.25, freq=7, extra=faded), bevel=0.01)

    gear = P()
    for x in (-0.235, 0.235):
        gear.pipe([(x - 0.03, 0.215, 0.101), (x + 0.03, 0.215, 0.101)], 0.101, "rust_metal", grey(0.22), sides=12)
        gear.pipe([(x - 0.036, 0.215, 0.101), (x + 0.036, 0.215, 0.101)], 0.04, "rust_metal", grey(0.6), sides=6)
        gear.box((x * 0.9, 0.30, 0.79), (0.03, 0.07, 0.03), "rust_metal", mul(paint, grey(0.8)))
    gear.pipe([(-0.235, 0.215, 0.101), (0.235, 0.215, 0.101)], 0.014, "rust_metal", grey(0.5), sides=5, caps=False)
    gear.pipe([(-0.215, 0.335, 0.79), (0.215, 0.335, 0.79)], 0.016, "rust_metal", grey(0.55), sides=6)
    gear_obj = build("gear", gear, smooth=math.radians(40))
    return join([body_obj, lid_obj, gear_obj], "trash_bin")


def bike_rack():
    slab = P()
    slab.box((0, 0, 0.035), (1.65, 0.67, 0.07), "concrete", grey(0.95))
    slab_obj = build("slab", slab, aged(0.07, 0.8, grain=0.2), bevel=0.012)
    hoops = P()
    for index, x in enumerate((-0.57, 0.0, 0.57)):
        path = [(-0.24, 0.07), (-0.24, 0.50)]
        path += [(-0.09 + 0.15 * math.cos(a), 0.50 + 0.15 * math.sin(a)) for a in (math.radians(d) for d in (157.5, 135, 112.5, 90))]
        path += [(0.09 + 0.15 * math.cos(a), 0.50 + 0.15 * math.sin(a)) for a in (math.radians(d) for d in (90, 67.5, 45, 22.5))]
        path += [(0.24, 0.50), (0.24, 0.07)]
        bend = 0.19 if index == 1 else 0.0
        points = [(x + bend * max(0.0, z - 0.07) ** 1.3, y + (0.04 * (z - 0.07) if index == 1 else 0.0), z) for y, z in path]
        hoops.pipe(points, 0.028, "rust_metal", grey(0.9), sides=8, caps=False)
        for y in (-0.24, 0.24):
            hoops.lathe([(0.055, 0.07), (0.055, 0.082), (0.03, 0.082)], "rust_metal", grey(0.7), sides=8, center=(x, y))

    def rust(point, normal, key, color):
        patch = vnoise(point.x * 6 + point.z * 9, point.y * 6, 7)
        low = max(0.0, 1.0 - (point.z - 0.07) / 0.2)
        return mix(color, mul(color, RUST), max(0.0, patch - 0.4) * 1.3 + low * 0.7)
    hoops_obj = build("hoops", hoops, aged(0.0001, 0.0, extra=rust), smooth=math.radians(50))
    return join([slab_obj, hoops_obj], "bike_rack")


def clothesline():
    rng = random.Random(4)
    wood = P()
    for x in (-1.11, 1.11):
        wood.box((x, 0, 0.785), (0.073, 0.07, 1.57), "planks", grey(0.85))
        wood.box((x, 0, 1.571), (0.063, 0.51, 0.061), "planks", grey(0.9))
        for y in (-0.19, 0.19):
            wood.pipe([(x, y * 0.12, 1.28), (x, y, 1.545)], 0.022, "planks", grey(0.8), sides=4, caps=False, spin=TAU / 8)
    wood_obj = build("wood", wood, aged(0.4, 1.0), bevel=0.006)

    def wire_z(x):
        return 1.598 - 0.075 * (1.0 - (x / 1.11) ** 2)
    wires = P()
    for y in (-0.19, 0.19):
        wires.pipe([(x, y, wire_z(x)) for x in (-1.11, -0.8, -0.5, -0.2, 0.1, 0.4, 0.7, 0.95, 1.11)], 0.005,
                   "rust_metal", grey(0.55), sides=4, caps=False)
    wires_obj = build("wires", wires)

    cloth = P()
    for xc, y, width, length, color, slip in ((-0.60, -0.19, 0.46, 0.56, (0.36, 0.34, 0.28), 0.0),
                                              (0.23, -0.19, 0.39, 0.45, (0.13, 0.18, 0.25), 0.0),
                                              (0.45, 0.19, 0.48, 0.60, (0.27, 0.12, 0.10), 0.22)):
        phase = rng.uniform(0, 6)

        def at(i, j, xc=xc, y=y, width=width, length=length, slip=slip, phase=phase):
            u, v = i / 4, j / 4
            x = xc + (u - 0.5) * width * (1.0 - 0.10 * v)
            z = wire_z(x) - 0.006 - v * length * (1.0 + 0.05 * math.sin(u * 7 + phase)) - slip * u * u * (1 - v * 0.5)
            return (x, y + 0.115 * v ** 1.4 + 0.022 * math.sin(u * 9 + phase) * v, z)
        cloth.grid(4, 4, at, "plastic", color, both=True)
        for u in (0.12, 0.88) if slip == 0.0 else (0.12,):
            x = xc + (u - 0.5) * width
            cloth.box((x, y, wire_z(x) - 0.012), (0.014, 0.022, 0.06), "plastic", (0.22, 0.17, 0.10))
    cloth.fit(0, y=(None, 0.31))

    def folds(point, normal, key, color):
        shade = 0.82 + 0.18 * vnoise(point.x * 14, point.z * 5, 3)
        return mul(mix(color, mul(color, (0.7, 0.68, 0.6)), max(0.0, 1.25 - point.z) * 1.3), grey(shade))
    cloth_obj = build("cloth", cloth, folds, smooth=math.radians(60))
    return join([wood_obj, wires_obj, cloth_obj], "clothesline")


def plastic_chair():
    """Stacking garden chair, sun-bleached. Back is +Y."""
    white = (0.20, 0.20, 0.175)
    p = P()
    p.box((0, -0.02, 0.43), (0.47, 0.45, 0.034), "plastic", white)
    for sx in (-1, 1):
        p.pipe([(sx * 0.205, -0.215, 0.425), (sx * 0.262, -0.243, 0.0)], 0.03, "plastic", white, sides=4,
               radii=[0.036, 0.024], spin=TAU / 8)
        p.pipe([(sx * 0.205, 0.175, 0.425), (sx * 0.262, 0.248, 0.0)], 0.03, "plastic", white, sides=4,
               radii=[0.036, 0.024], spin=TAU / 8)
        p.box((sx * 0.266, 0.01, 0.64), (0.052, 0.42, 0.028), "plastic", white)
        p.pipe([(sx * 0.262, -0.19, 0.628), (sx * 0.225, -0.215, 0.44)], 0.02, "plastic", white, sides=4,
               radii=[0.024, 0.026], spin=TAU / 8, caps=False)
    lean = math.atan2(0.095, 0.39)
    for z, height, width in ((0.50, 0.07, 0.50), (0.805, 0.075, 0.52)):
        y = 0.19 + (z - 0.44) * 0.245
        p.obox((0, y, z), (width, 0.024, height), "plastic", white, rot=(-lean, 0, 0))
    for k in range(5):
        x = -0.19 + k * 0.095
        p.obox((x, 0.19 + (0.65 - 0.44) * 0.245, 0.65), (0.06, 0.018, 0.25), "plastic", mul(white, grey(0.96)),
               rot=(-lean, 0, 0))
    for sx in (-1, 1):
        p.obox((sx * 0.25, 0.19 + (0.63 - 0.44) * 0.245, 0.63), (0.04, 0.026, 0.40), "plastic", white, rot=(-lean, 0, 0))

    def dirt(point, normal, key, color):
        patch = vnoise(point.x * 10, point.y * 10 + point.z * 6, 2)
        color = mix(color, mul(color, (0.72, 0.74, 0.62)), max(0.0, patch - 0.5) * 1.4)
        return mul(color, grey(0.78)) if normal.z < -0.3 else color
    return build("plastic_chair", p, aged(0.3, 0.9, tone=(0.6, 0.66, 0.5), extra=dirt), bevel=0.008)


def gas_cylinder():
    """LPG bottle: foot ring, welded body, valve guard collar and valve."""
    paint = (1.0, 0.98, 0.94)
    p = P()
    sides = 14
    p.lathe([(0.118, 0.0), (0.126, 0.004), (0.126, 0.07)], "rust_metal", grey(0.8), sides)
    p.lathe([(0.11, 0.05), (0.148, 0.062), (0.163, 0.09), (0.166, 0.125), (0.166, 0.243), (0.169, 0.246),
             (0.169, 0.256), (0.166, 0.259), (0.166, 0.395), (0.158, 0.437), (0.136, 0.472), (0.10, 0.494),
             (0.05, 0.505), (0.0, 0.507)], "rust_metal", paint, sides)
    p.lathe([(0.104, 0.47), (0.104, 0.60), (0.094, 0.60), (0.094, 0.50)], "rust_metal", mul(paint, grey(0.9)), 12)
    p.lathe([(0.024, 0.50), (0.024, 0.575), (0.012, 0.58), (0.012, 0.612), (0.04, 0.612), (0.04, 0.637), (0.0, 0.637)],
            "rust_metal", (0.75, 0.62, 0.35), 8)
    p.pipe([(0.02, 0, 0.555), (0.07, 0, 0.555)], 0.012, "rust_metal", (0.75, 0.62, 0.35), sides=6)
    # A dent in the side.
    for index, vertex in enumerate(p.vertices):
        d = math.hypot(vertex[1] + 0.15, (vertex[2] - 0.30) * 0.6)
        if vertex[1] < -0.1 and d < 0.1:
            k = 1.0 - 0.10 * (1.0 - d / 0.1)
            p.vertices[index] = (vertex[0] * k, vertex[1] * k, vertex[2])

    def rust(point, normal, key, color):
        patch = vnoise(math.atan2(point.y, point.x) * 2.2, point.z * 9, 5)
        low = max(0.0, 1.0 - point.z / 0.14)
        seam = 1.0 if 0.24 < point.z < 0.262 else 0.0
        return mix(color, mul(color, RUST), max(0.0, patch - 0.6) * 1.2 + low * 0.6 + seam * 0.4)
    return build("gas_cylinder", p, aged(0.0001, 0.0, extra=rust), smooth=math.radians(40), merge=0.0005)


def cargo_container():
    """Small steel box: trapezoid-corrugated sides and back, framed, double doors at +X."""
    paint = (0.78, 0.86, 0.78)
    frame = P()
    for x in (-1.48, 1.48):
        for y in (-0.758, 0.758):
            frame.box((x, y, 0.745), (0.1, 0.1, 1.49), "rust_metal", grey(0.8))
    posts = build("posts", frame, bevel=0.008)

    rails = P()
    for y in (-0.768, 0.768):
        rails.box((0, y, 0.058), (2.86, 0.075, 0.114), "rust_metal", grey(0.72))
        rails.box((0, y, 1.447), (2.86, 0.075, 0.084), "rust_metal", grey(0.78))
    for x in (-1.49, 1.49):
        rails.box((x, 0, 0.058), (0.075, 1.416, 0.114), "rust_metal", grey(0.72))
        rails.box((x, 0, 1.447), (0.075, 1.416, 0.084), "rust_metal", grey(0.78))
    for y in (-0.52, -0.18, 0.18, 0.52):
        rails.pipe([(1.538, y, 0.07), (1.538, y, 1.45)], 0.014, "rust_metal", grey(0.6), sides=6)
        rails.box((1.546, y + 0.05, 0.66 + 0.1 * (abs(y) < 0.3)), (0.022, 0.13, 0.026), "rust_metal", grey(0.5))
    for y in (-0.705, 0.705):
        for z in (0.3, 0.76, 1.22):
            rails.box((1.525, y, z), (0.03, 0.03, 0.09), "rust_metal", grey(0.5))
    rails_obj = build("rails", rails)

    skin = P()
    zs = (0.112, 0.76, 1.408)

    def wave(length, periods):
        """(along, depth) points of a trapezoid corrugation, depth 0 = valley, 1 = crest."""
        pitch = length / periods
        points = []
        for k in range(periods):
            a = -length / 2 + k * pitch
            points += [(a, 0), (a + pitch * 0.30, 0), (a + pitch * 0.44, 1), (a + pitch * 0.86, 1)]
        return points + [(length / 2, 0)]
    side = wave(2.86, 13)
    for sign in (-1, 1):
        for (a0, d0), (a1, d1) in zip(side, side[1:]):
            for z0, z1 in zip(zs, zs[1:]):
                quad = [(a0, sign * (0.735 + 0.027 * d0), z0), (a1, sign * (0.735 + 0.027 * d1), z0),
                        (a1, sign * (0.735 + 0.027 * d1), z1), (a0, sign * (0.735 + 0.027 * d0), z1)]
                skin.add(quad, [(0, 1, 2, 3) if sign < 0 else (3, 2, 1, 0)], "corrugated", paint)
    back = wave(1.416, 6)
    for (a0, d0), (a1, d1) in zip(back, back[1:]):
        for z0, z1 in zip(zs, zs[1:]):
            quad = [(-1.46 - 0.027 * d0, a0, z0), (-1.46 - 0.027 * d1, a1, z0),
                    (-1.46 - 0.027 * d1, a1, z1), (-1.46 - 0.027 * d0, a0, z1)]
            skin.add(quad, [(3, 2, 1, 0)], "corrugated", paint)
    skin.grid(6, 2, lambda i, j: (-1.43 + 2.86 * i / 6, -0.73 + 1.46 * j / 2, 1.470 + 0.012 * (j == 1)), "corrugated",
              mul(paint, grey(0.85)))
    for y in (-0.352, 0.352):
        skin.box((1.505, y, 0.76), (0.03, 0.694, 1.296), "corrugated", mul(paint, grey(0.95)))

    def streaks(point, normal, key, color):
        run = vnoise(point.x * 5.0 + point.y * 5.0, 0.3, 11)
        high = max(0.0, (point.z - 0.5) / 0.9)
        color = mix(color, mul(color, RUST), max(0.0, run - 0.42) * 1.6 * (0.35 + high * 0.65))
        return mix(color, mul(color, (0.6, 0.58, 0.5)), max(0.0, 1.0 - point.z / 0.45) * 0.8)
    skin_obj = build("skin", skin, aged(0.0001, 0.0, extra=streaks))

    def frame_rust(point, normal, key, color):
        patch = vnoise(point.x * 4 + point.z * 3, point.y * 4 + point.z * 5, 13)
        return mix(color, mul(color, RUST), max(0.0, patch - 0.4) * 1.5)
    colors_of(posts, aged(0.3, 0.5, extra=frame_rust))
    colors_of(rails_obj, aged(0.3, 0.5, extra=frame_rust))
    return join([posts, rails_obj, skin_obj], "cargo_container")


def colors_of(obj, color_fn):
    """Re-run a colour function over a finished object."""
    mesh = obj.data
    colors = mesh.color_attributes["Col"]
    for polygon in mesh.polygons:
        key = mesh.materials[polygon.material_index].name[3:]
        for loop in polygon.loop_indices:
            point = mesh.vertices[mesh.loops[loop].vertex_index].co
            colors.data[loop].color = (*color_fn(point, polygon.normal, key, tuple(colors.data[loop].color)[:3]), 1.0)


def pallet_stack():
    """Three stacked pallets, each a little askew; the top one has a broken deck board."""
    rng = random.Random(17)
    p = P()
    tier_h = 0.388 / 3
    for tier in range(3):
        start = len(p.vertices)
        z = tier * tier_h
        tone = rng.uniform(0.92, 1.1)
        for y in (-0.36, 0.0, 0.36):
            p.box((0, y, z + 0.010), (1.18, 0.095, 0.019), "planks", grey(tone * 0.9))
            for x in (-0.54, 0.0, 0.54):
                p.box((x, y, z + 0.054), (0.10 if x else 0.14, 0.095, 0.069), "planks", grey(tone * rng.uniform(0.7, 0.9)))
            p.box((0, y, z + 0.098), (1.18, 0.095, 0.019), "planks", grey(tone * 0.9))
        for i, x in enumerate((-0.52, -0.26, 0.0, 0.26, 0.52)):
            width = 0.14 if i % 2 == 0 else 0.10
            shade = tone * rng.uniform(0.85, 1.0)
            if tier == 2 and i == 3:
                p.box((x, 0.19, z + 0.1185), (width, 0.47, 0.021), "planks", grey(shade))
                continue
            p.box((x, 0, z + 0.1185), (width, 0.85, 0.021), "planks", grey(shade))
        p.move(start, Matrix.Translation((0.02 * tier - 0.01, rng.uniform(-0.012, 0.012), 0))
               @ Matrix.Rotation(math.radians((-2.0, 1.5, -1.0)[tier]), 4, "Z"))
    p.fit(0, x=(-0.595, 0.639), y=(-0.435, 0.435), z=(0.0, 0.388))
    return build("pallet_stack", p, aged(0.12, 0.7, grain=0.2))


# ------------------------------------------------------------ 3. building props

def trailer_step():
    """Door steps of a mobile home: concrete pad, three plank treads on steel stringers."""
    pad = P()
    pad.box((0, -0.42, 0.035), (0.82, 0.62, 0.07), "concrete", grey(0.95))
    pad_obj = build("pad", pad, aged(0.07, 0.8, grain=0.2), bevel=0.01)
    steps = P()
    for y, z, depth, tone in ((-0.585, 0.058, 0.25, 0.95), (-0.40, 0.108, 0.25, 1.0), (-0.235, 0.159, 0.21, 0.9)):
        steps.box((0, y, z), (0.77, depth, 0.03), "planks", grey(tone))
    slope = math.atan2(0.10, 0.40)
    for x in (-0.36, 0.36):
        steps.obox((x, -0.43, 0.085), (0.03, 0.46, 0.05), "rust_metal", grey(0.8), rot=(slope, 0, 0))
        steps.box((x, -0.13, 0.08), (0.03, 0.03, 0.14), "rust_metal", grey(0.8))

    def worn(point, normal, key, color):
        if key == "planks" and normal.z > 0.5:
            return mul(color, grey(0.82 + 0.18 * min(1.0, abs(point.x) / 0.3)))
        return mix(color, mul(color, RUST), 0.4 * vnoise(point.y * 9, point.z * 30, 4)) if key == "rust_metal" else color
    steps_obj = build("steps", steps, aged(0.0001, 0.0, extra=worn), bevel=0.004)
    return join([pad_obj, steps_obj], "trailer_step")


def trailer_running_gear():
    """Under a mobile home: two tyres gone soft on an axle beam, block piers at both ends."""
    p = P()
    for x in (-0.43, 0.43):
        start = len(p.vertices)
        p.lathe([(0.15, 0.0), (0.25, 0.0), (0.268, 0.03), (0.268, 0.27), (0.25, 0.303), (0.165, 0.303)],
                "plastic", grey(0.018), sides=14)
        p.lathe([(0.165, 0.303), (0.15, 0.283), (0.07, 0.283), (0.06, 0.30), (0.06, 0.345), (0.0, 0.349)],
                "rust_metal", grey(0.85), sides=14)
        for index in range(start, len(p.vertices)):
            vx, vy, vz = p.vertices[index]
            if vy < 0:  # soft at the bottom
                vy *= 0.88
                vx *= 1.0 + 0.05 * min(1.0, -vy / 0.2)
            p.vertices[index] = (vx, vy, vz)
        p.move(start, Matrix.Translation((x, 0.07, 0.274)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    wheels = build("wheels", p, smooth=math.radians(40), merge=0.0005)

    frame = P()
    frame.box((0, -0.086, 0.471), (1.65, 0.29, 0.143), "rust_metal", grey(0.55))
    for x in (-1.84, 1.84):
        frame.obox((x, -0.023, 0.08), (0.355, 0.325, 0.16), "concrete", grey(0.9))
        frame.obox((x, -0.032, 0.232), (0.28, 0.26, 0.144), "concrete", grey(1.0), rot=(0, 0, math.radians(4 if x > 0 else -3)))
        frame.obox((x, -0.02, 0.36), (0.24, 0.20, 0.112), "concrete", grey(0.85), rot=(0, 0, math.radians(-5 if x > 0 else 2)))
    frame.fit(0, x=(-2.02, 2.02))
    frame_obj = build("frame", frame, aged(0.2, 0.9, grain=0.15), bevel=0.008)
    return join([wheels, frame_obj], "trailer_running_gear")


def repair_roller_door():
    """1 m of a roller shutter (the game stretches it to 3 m): slatted curtain, guides, hood."""
    frame = P()
    frame.box((0, -0.123, 1.195), (1.0, 0.05, 2.39), "rust_metal", grey(0.5))
    for x in (-0.485, 0.485):
        frame.box((x, -0.175, 1.07), (0.03, 0.07, 2.14), "rust_metal", grey(0.75))
    frame.box((0, -0.257, 2.2525), (1.0, 0.18, 0.225), "rust_metal", grey(0.8))
    frame.box((0, -0.212, 0.035), (0.94, 0.05, 0.07), "rust_metal", grey(0.6))
    for x in (-0.12, 0.12):
        frame.box((x, -0.245, 0.09), (0.05, 0.03, 0.025), "rust_metal", grey(0.4))

    def rust(point, normal, key, color):
        patch = vnoise(point.x * 3 + point.z * 4, point.z * 2, 8)
        return mix(color, mul(color, RUST), max(0.0, patch - 0.45) * 1.4)
    frame_obj = build("frame", frame, aged(0.25, 0.6, extra=rust), bevel=0.006)

    curtain = P()
    slats, columns = 22, 3
    z_low, z_high = 0.07, 2.14

    def at(i, j):
        x = -0.47 + 0.94 * i / columns
        z = z_low + (z_high - z_low) * (j // 2 + (j % 2) * 0.5) / slats
        y = -0.198 - (0.016 if j % 2 else 0.0)
        dent = math.exp(-((x - 0.1) / 0.22) ** 2 - ((z - 0.75) / 0.3) ** 2)
        return (x, y + 0.035 * dent, z)
    curtain.grid(columns, slats * 2, at, "corrugated", (0.86, 0.92, 0.95))
    # grid faces look along +u x +v = +X x +Z = -Y: towards the viewer already.

    def streaks(point, normal, key, color):
        low = max(0.0, 1.0 - point.z / 0.5)
        run = vnoise(point.x * 7, point.z * 1.5, 5)
        return mix(color, mul(color, RUST), low * 0.6 + max(0.0, run - 0.5) * 1.2)
    curtain_obj = build("curtain", curtain, aged(0.0001, 0.0, extra=streaks))
    return join([frame_obj, curtain_obj], "repair_roller_door")


def bricks():
    """Brick packs on a pallet: banded layers, a broken top course and a few loose bricks."""
    rng = random.Random(9)
    wood = P()
    for y in (-0.33, 0.0, 0.33):
        wood.box((0, y, 0.011), (1.05, 0.11, 0.022), "planks", grey(0.85))
        for x in (-0.46, 0.0, 0.46):
            wood.box((x, y, 0.066), (0.12, 0.11, 0.088), "planks", grey(rng.uniform(0.7, 0.9)))
    for x in (-0.46, -0.23, 0.0, 0.23, 0.46):
        wood.box((x, 0, 0.135), (0.125 if x in (-0.46, 0.0, 0.46) else 0.09, 0.78, 0.05), "planks", grey(rng.uniform(0.85, 1.0)))
    wood_obj = build("pallet", wood, aged(0.12, 0.8, grain=0.2))

    stack = P()
    for row in range(5):
        shift = 0.08 * (row % 2)
        tone = rng.uniform(0.88, 1.0)
        x0, x1 = -0.461 + shift, 0.461 + shift
        if row == 4:
            x1 = 0.159 + shift
        for y in (-0.22, 0.0, 0.22):
            stack.box(((x0 + x1) / 2, y, 0.21 + row * 0.101), (x1 - x0, 0.214, 0.097), "brick",
                      grey(tone * rng.uniform(0.92, 1.0)))
    for x, y, turn in ((0.36, -0.2, 20), (0.42, 0.12, -35), (0.31, 0.24, 80)):
        stack.obox((x, y, 0.5995 + 0.0325), (0.19, 0.09, 0.057), "brick", grey(rng.uniform(0.85, 1.0)), rot=(0, 0, math.radians(turn)))
    stack.fit(0, x=(None, 0.541))
    stack_obj = build("stack", stack, aged(0.0001, 0.0, grain=0.15, freq=3))
    return join([wood_obj, stack_obj], "bricks")


def bridge_rail():
    """1 m of a timber bridge railing: two posts, a hand rail, a mid rail and a kick board."""
    p = P()
    for x, top in ((-0.46, 0.90), (0.46, 0.885)):
        p.box((x, 0.005, top / 2), (0.08, 0.09, top), "planks", grey(0.9))
    p.box((0, -0.008, 0.845), (1.0, 0.084, 0.05), "planks", grey(1.0))
    p.box((0, -0.035, 0.45), (1.0, 0.03, 0.10), "planks", grey(0.92))
    p.box((0, -0.035, 0.13), (1.0, 0.03, 0.12), "planks", grey(0.85))
    return build("bridge_rail", p, aged(0.3, 0.9, grain=0.15), bevel=0.006)


# ------------------------------------------------------------ table

# name -> (asset key, builder, triangle budget, axes the game stretches)
MODELS = {
    "wood_fence": ("yards/wood_fence", wood_fence, 800, "x"),
    "block_wall": ("yards/block_wall", block_wall, 800, "x"),
    "chain_fence": ("yards/chain_fence", chain_fence, 800, "x"),
    "lawn": ("yards/lawn", lawn, 600, "xz"),
    "gravel_drive": ("yards/gravel_drive", gravel_drive, 600, "xz"),
    "concrete_drive": ("yards/concrete_drive", concrete_drive, 600, "xz"),
    "mailbox": ("yards/mailbox", mailbox, 1500, ""),
    "shrub": ("yards/shrub", shrub, 1200, ""),
    "small_tree": ("yards/small_tree", small_tree, 3500, ""),
    "flowerbed": ("yards/flowerbed", flowerbed, 1500, ""),
    "trash_bin": ("yards/trash_bin", trash_bin, 1500, ""),
    "bike_rack": ("yards/bike_rack", bike_rack, 1500, ""),
    "clothesline": ("yards/clothesline", clothesline, 1500, ""),
    "plastic_chair": ("yards/plastic_chair", plastic_chair, 1500, ""),
    "gas_cylinder": ("yards/gas_cylinder", gas_cylinder, 1500, ""),
    "cargo_container": ("yards/cargo_container", cargo_container, 1500, ""),
    "pallet_stack": ("yards/pallet_stack", pallet_stack, 1500, ""),
    "trailer_step": ("buildings/trailer_step", trailer_step, 1500, ""),
    "trailer_running_gear": ("buildings/trailer_running_gear", trailer_running_gear, 1500, ""),
    "repair_roller_door": ("buildings/repair_roller_door", repair_roller_door, 600, "x"),
    "bricks": ("buildings/bricks", bricks, 1500, ""),
    "bridge_rail": ("bridge_rail", bridge_rail, 800, "x"),
}


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = arguments[arguments.index("--only") + 1].split(",") if "--only" in arguments else list(MODELS)
    common.reset_scene()
    for name in only:
        asset, builder, budget, exact = MODELS[name]
        obj = builder()
        print("[yards]", common.export(obj, asset, budget, exact))
        common.remove(obj)


if __name__ == "__main__":
    main()
