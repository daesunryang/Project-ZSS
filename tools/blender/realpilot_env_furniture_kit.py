"""Modelling kit of the step 2 furniture pass (branch art-real-furniture).

Used by realpilot_env_furniture2.py (home), realpilot_env_furniture3.py (shops and public rooms)
and realpilot_env_furniture4.py (workshop, industry, vehicles, farm). Blender 5.3, background mode.
The rules of a pilot piece are in realpilot_env_common.py: same name, pivot and bounds as the
Style A piece, one opaque draw call, only the existing texture layers and vertex colour.

What this kit adds to the first furniture pass (realpilot_env_furniture.py):
  * a Piece is built from groups; each group gets its own real bevel (Blender's bevel modifier
    with hardened normals) or smooth shading, then the groups are joined into one mesh
  * rounded boxes with a displacement function (cushions with sag, mattresses, sacks),
    lathes (drums, pots, wheels), bent tubes (handles, tube frames), lofts (car bodies) and
    draped sheets (duvets, curtains)
  * fit(): the finished mesh is stretched by a few percent per axis onto the Style A bounds, so
    placement in game is unchanged without hand-tuning every extreme
  * bake_ao(): ambient occlusion is baked with Cycles into the vertex colour (contact shadows in
    panel gaps, under tops, between cushions). No texture, no cost in game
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
from realpilot_env_furniture import _hash, about, clamp3, grey, mix, mul, vnoise, worn  # noqa: E402,F401

TAU = math.tau
FIT_LIMIT = 0.13
AO_SAMPLES = 128
AO_DISTANCE_M = 0.45
AO_FLOOR = 0.30
SHADOW = (0.07, 0.065, 0.06)
BLACK = (0.045, 0.045, 0.045)
RUBBER = (0.06, 0.06, 0.06)

# Box faces: letter -> (fixed axis, sign, u axis, v axis) with u x v pointing outwards.
BOX_FACES = {"r": (0, 1, 1, 2), "l": (0, -1, 2, 1), "k": (1, 1, 2, 0), "f": (1, -1, 0, 2), "t": (2, 1, 0, 1), "b": (2, -1, 1, 0)}


def hsh(a, b=0, seed=0):
    return _hash(int(a), int(b), seed)


def pick(options, a, b=0, seed=0):
    return options[int(hsh(a, b, seed) * len(options)) % len(options)]


def rot(axis, degrees, pivot=(0, 0, 0)):
    return about(pivot, axis, degrees)


def shift(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation((x, y, z))


class G(Parts):
    """One group of a piece. Blender axes: X right, Y back (the wall side), Z up; the front is -Y."""

    def face(self, indices, key, color):
        self.faces.append(tuple(indices))
        self.keys.append(key)
        self.colors.append(color)
        self.uvs.append(None)

    def vert(self, point):
        self.vertices.append(tuple(point))
        return len(self.vertices) - 1

    def quad(self, points, key, color=WHITE, facing=None):
        points = [tuple(p) for p in points]
        if facing is not None:
            a, b, c = (Vector(p) for p in points[:3])
            if (b - a).cross(c - b).dot(Vector(facing)) < 0:
                points.reverse()
        self.add(points, [tuple(range(len(points)))], key, color)

    def box(self, center, size, key, color=WHITE, skip="", div=0.0, tones=None):
        """A box with shared corners (so the bevel modifier can round it). skip: faces left out,
        b(ottom) t(op) f(ront -Y) k(back +Y) l(-X) r(+X). div: faces are cut into a grid of about
        this many metres, which gives the vertex colours (wear, baked shadow) something to hold on to."""
        half = [value / 2 for value in size]

        def cuts(h):
            count = 1 if div <= 0 else max(1, min(10, round(2 * h / div)))
            return [-h + 2 * h * i / count for i in range(count + 1)]
        axes = [cuts(h) for h in half]
        index = {}

        def vid(p):
            name = (round(p[0], 5), round(p[1], 5), round(p[2], 5))
            if name not in index:
                index[name] = self.vert((center[0] + p[0], center[1] + p[1], center[2] + p[2]))
            return index[name]
        for letter, (fixed, sign, u, v) in BOX_FACES.items():
            if letter in skip:
                continue
            tone = mul(color, grey(tones[letter])) if tones and letter in tones else color
            for i in range(len(axes[u]) - 1):
                for j in range(len(axes[v]) - 1):
                    corners = []
                    for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                        p = [0.0, 0.0, 0.0]
                        p[fixed], p[u], p[v] = sign * half[fixed], axes[u][a], axes[v][b]
                        corners.append(vid(p))
                    self.face(corners, key, tone)

    def span(self, x0, x1, y0, y1, z0, z1, key, color=WHITE, **kwargs):
        """A box given by its two corners."""
        self.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)), key, color, **kwargs)

    def lathe(self, base, profile, key, color=WHITE, sides=10, axis=(0, 0, 1), caps="bt", colors=None, phase=0.0):
        """A surface of revolution: profile is [(radius, height)] from the base along the axis."""
        turn = Vector(axis).normalized().to_track_quat("Z", "Y")
        origin = Vector(base)
        rings = []
        for radius, height in profile:
            if radius < 1e-6:
                rings.append([self.vert(origin + turn @ Vector((0, 0, height)))])
            else:
                rings.append([self.vert(origin + turn @ Vector((radius * math.cos(TAU * (k + phase) / sides),
                                                                  radius * math.sin(TAU * (k + phase) / sides), height)))
                              for k in range(sides)])
        for index, (low, high) in enumerate(zip(rings, rings[1:])):
            tone = colors[index] if colors else color
            for k in range(sides):
                j = (k + 1) % sides
                if len(low) == 1 and len(high) == 1:
                    continue
                if len(low) == 1:
                    self.face((low[0], high[j], high[k]), key, tone)
                elif len(high) == 1:
                    self.face((low[k], low[j], high[0]), key, tone)
                else:
                    self.face((low[k], low[j], high[j], high[k]), key, tone)
        if "b" in caps and len(rings[0]) > 1:
            self.face(tuple(reversed(rings[0])), key, colors[0] if colors else color)
        if "t" in caps and len(rings[-1]) > 1:
            self.face(tuple(rings[-1]), key, colors[-1] if colors else color)

    def cyl(self, start, end, radius, key, color=WHITE, sides=8, caps="bt", end_radius=None):
        axis = Vector(end) - Vector(start)
        self.lathe(start, [(radius, 0.0), (radius if end_radius is None else end_radius, axis.length)], key, color, sides, axis, caps)

    def pipe(self, points, radius, key, color=WHITE, sides=6, caps=True, closed=False):
        """A bent tube through the points."""
        pts = [Vector(p) for p in points]
        count = len(pts)
        tangents = []
        for i in range(count):
            a = pts[(i - 1) % count] if closed else pts[max(i - 1, 0)]
            b = pts[(i + 1) % count] if closed else pts[min(i + 1, count - 1)]
            tangents.append((b - a).normalized())
        ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
        u = tangents[0].cross(ref).normalized()
        rings = []
        for i in range(count):
            t = tangents[i]
            u = (u - t * u.dot(t)).normalized()
            v = t.cross(u)
            # Widen the ring at a bend so the tube keeps its thickness there.
            widen = 1.0
            if 0 < i < count - 1 or closed:
                a = (pts[i] - pts[(i - 1) % count]).normalized()
                b = (pts[(i + 1) % count] - pts[i]).normalized()
                widen = 1.0 / max(0.5, math.sqrt(max(0.0, (1.0 + a.dot(b)) / 2.0)))
            rings.append([self.vert(pts[i] + (u * math.cos(TAU * k / sides) + v * math.sin(TAU * k / sides)) * radius * widen)
                          for k in range(sides)])
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
        for a, b in pairs:
            for k in range(sides):
                j = (k + 1) % sides
                self.face((a[k], a[j], b[j], b[k]), key, color)
        if caps and not closed:
            self.face(tuple(reversed(rings[0])), key, color)
            self.face(tuple(rings[-1]), key, color)

    def sheet(self, fn, nu, nv, key, color=WHITE, flip=False):
        """A surface fn(u, v) -> point for u, v in 0..1. color may be a function of (u, v)."""
        grid = [[self.vert(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
        for i in range(nu):
            for j in range(nv):
                corners = (grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1])
                tone = color((i + 0.5) / nu, (j + 0.5) / nv) if callable(color) else color
                self.face(tuple(reversed(corners)) if flip else corners, key, tone)

    def pillow(self, center, size, key, color=WHITE, r=0.04, seg=1, div=(0, 0, 0), skip="", fn=None):
        """A rounded box. seg: segments of the rounding (a number, or one per axis); div: extra cuts
        of the flat middle per axis; fn(n, p) -> p moves a point (n: its place in -1..1 per axis)."""
        half = [value / 2 for value in size]
        segs = (seg, seg, seg) if isinstance(seg, int) else seg
        r = min(r, min(half) * 0.98)
        axes = []
        for h, s, d in zip(half, segs, div):
            low = [-h + r * k / s for k in range(s + 1)]
            inner = [-(h - r) + 2 * (h - r) * k / (d + 1) for k in range(1, d + 1)]
            axes.append(low + inner + [-value for value in reversed(low)])
        index = {}
        c = Vector(center)

        def vid(p):
            name = (round(p[0], 5), round(p[1], 5), round(p[2], 5))
            if name in index:
                return index[name]
            inner = Vector([max(-(h - r), min(h - r, value)) for value, h in zip(p, half)])
            out = Vector(p) - inner
            point = inner + out.normalized() * r if out.length > 1e-9 else inner
            if fn is not None:
                point = Vector(fn(Vector([point[i] / half[i] for i in range(3)]), point))
            index[name] = self.vert(c + point)
            return index[name]
        for letter, (fixed, sign, u, v) in BOX_FACES.items():
            if letter in skip:
                continue
            for i in range(len(axes[u]) - 1):
                for j in range(len(axes[v]) - 1):
                    corners = []
                    for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                        p = [0.0, 0.0, 0.0]
                        p[fixed], p[u], p[v] = sign * half[fixed], axes[u][a], axes[v][b]
                        corners.append(vid(p))
                    if len(set(corners)) >= 3:
                        self.face(corners, key, color)

    def loft(self, sections, key, color=WHITE, caps="se", flip=False, colors=None):
        """Skin closed sections (lists of the same number of points). colors: one per point index
        (the strip from that point to the next), or a function (section, index) -> colour."""
        rings = [[self.vert(p) for p in section] for section in sections]
        count = len(rings[0])
        for s, (a, b) in enumerate(zip(rings, rings[1:])):
            for i in range(count):
                j = (i + 1) % count
                tone = colors(s, i) if callable(colors) else (colors[i] if colors else color)
                corners = (a[i], a[j], b[j], b[i])
                self.face(tuple(reversed(corners)) if flip else corners, key, tone)
        if "s" in caps:
            self.face(tuple(rings[0]) if flip else tuple(reversed(rings[0])), key, color)
        if "e" in caps:
            self.face(tuple(reversed(rings[-1])) if flip else tuple(rings[-1]), key, color)

    def mark(self):
        return len(self.vertices)

    def move(self, start, matrix):
        """Transform the vertices added since mark()."""
        for index in range(start, len(self.vertices)):
            self.vertices[index] = tuple(matrix @ Vector(self.vertices[index]))


class Piece:
    """Groups of one piece: hard (flat shaded), soft (bevelled), round (smooth shaded)."""

    def __init__(self, name):
        self.name = name
        self.groups = {}
        self.hard = self.group()
        self.soft = self.group(bevel=0.008)
        self.fine = self.group(bevel=0.004)
        self.round = self.group(smooth=50)

    def group(self, bevel=0.0, segments=1, smooth=None):
        name = (bevel, segments, smooth)
        if name not in self.groups:
            self.groups[name] = G()
        return self.groups[name]

    def build(self, asset, age=None, round_age=None, ao=0.75, fit_axes="xyz"):
        """Join the groups, stretch onto the Style A bounds and bake the contact shadows."""
        objects = []
        for (bevel, segments, smooth), parts in self.groups.items():
            if not parts.faces:
                continue
            fn = (round_age or age) if smooth is not None else age
            objects.append(common.make_object(self.name, parts, fn, bevel=bevel, bevel_segments=segments,
                                              smooth_angle=math.radians(smooth) if smooth is not None else None, merge=0.0))
        for other in bpy.context.scene.objects:
            other.select_set(False)
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        obj = objects[0]
        obj.name = self.name
        obj.data.name = self.name
        fit(obj, asset, fit_axes)
        if ao > 0.0:
            bake_ao(obj, ao)
        return obj


def fit(obj, asset, axes="xyz"):
    """Stretch the mesh onto the bounds of its Style A piece (a few percent at most)."""
    low, high = common.bounds(obj)
    wanted_low, wanted_high = common.style_a_bounds(asset)
    # Godot (x, y, z) is Blender (x, z, -y).
    mine = ((low.x, high.x), (-high.z, -low.z), (low.y, high.y))
    theirs = ((wanted_low.x, wanted_high.x), (-wanted_high.z, -wanted_low.z), (wanted_low.y, wanted_high.y))
    maps = []
    for label, (a0, a1), (b0, b1) in zip("xzy", mine, theirs):
        scale = (b1 - b0) / (a1 - a0)
        if abs(scale - 1.0) > FIT_LIMIT:
            raise ValueError(f"{asset}: built {a0:.3f}..{a1:.3f} on Blender axis {'xyz'['xzy'.index(label)]}, "
                             f"Style A is {b0:.3f}..{b1:.3f} (scale {scale:.3f}); model it closer")
        maps.append((scale, b0 - a0 * scale) if label in axes else (1.0, 0.0))
    for vertex in obj.data.vertices:
        vertex.co = Vector([vertex.co[i] * maps[i][0] + maps[i][1] for i in range(3)])
    obj.data.update()


def bake_ao(obj, strength=0.75):
    """Multiply Cycles ambient occlusion (with a floor under the piece) into the vertex colour."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = AO_SAMPLES
    scene.cycles.use_denoising = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("ao")
    scene.world.light_settings.distance = AO_DISTANCE_M
    mesh = obj.data
    target = mesh.color_attributes.new(name="AO", type="FLOAT_COLOR", domain="CORNER")
    mesh.color_attributes.active_color = target
    floor_z = min(vertex.co.z for vertex in mesh.vertices) - 0.002
    floor_mesh = bpy.data.meshes.new("ao_floor")
    floor_mesh.from_pydata([(-30, -30, floor_z), (30, -30, floor_z), (30, 30, floor_z), (-30, 30, floor_z)], [], [(0, 1, 2, 3)])
    floor = bpy.data.objects.new("ao_floor", floor_mesh)
    scene.collection.objects.link(floor)
    for other in scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    colors = mesh.color_attributes["Col"]
    baked = mesh.color_attributes["AO"]
    for index in range(len(colors.data)):
        light = max(AO_FLOOR, min(1.0, baked.data[index].color[0]))
        factor = 1.0 - strength * (1.0 - light)
        color = colors.data[index].color
        colors.data[index].color = (color[0] * factor, color[1] * factor, color[2] * factor, 1.0)
    mesh.color_attributes.remove(mesh.color_attributes["AO"])
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    bpy.data.objects.remove(floor, do_unlink=True)
    bpy.data.meshes.remove(floor_mesh)


# ------------------------------------------------------------ parts used by many pieces

def fronts(g, rects, y, key, color, thickness=0.018, gap=0.003, vary=0.05, seed=1, div=0.0):
    """Door and drawer fronts standing proud of a carcass: rects are (x0, x1, z0, z1). The gap
    around each one is what makes the panels readable."""
    for index, (x0, x1, z0, z1) in enumerate(rects):
        tone = mul(color, grey(1.0 - vary * hsh(index, 3, seed)))
        g.span(x0 + gap, x1 - gap, y - thickness, y, z0 + gap, z1 - gap, key, tone, skip="k", div=div)


def bar_handle(g, x, y, z, length=0.12, vertical=False, standoff=0.028, radius=0.006, key="steel", color=(0.80, 0.81, 0.83)):
    """A bow handle on a front at depth y (the front faces -Y)."""
    d = (0, 0, length / 2) if vertical else (length / 2, 0, 0)
    a = Vector((x, y, z)) - Vector(d)
    b = Vector((x, y, z)) + Vector(d)
    out = Vector((0, -standoff, 0))
    g.pipe([a, a + out, b + out, b], radius, key, color, sides=4, caps=False)


def glass_pane(g, corners, normal, strips=4, seed=1, key="enamel"):
    """Opaque stand-in for vehicle and showcase glass (round 2): the pane (bottom-left,
    bottom-right, top-right, top-left) is cut into strips that go from a dark blue-grey at the
    sill to a pale sky reflection at the top, with one brighter band, on the glossy plain layer.
    No transparency and no new material."""
    bl, br, tr, tl = [Vector(c) for c in corners]
    band = 1 + int(hsh(seed, 3, 7) * (strips - 2)) if strips > 2 else -1
    for index in range(strips):
        t0, t1 = index / strips, (index + 1) / strips
        tone = mix((0.05, 0.075, 0.10), (0.26, 0.33, 0.39), ((t0 + t1) / 2) ** 1.4)
        if index == band:
            tone = mix(tone, (0.50, 0.58, 0.64), 0.45)
        g.quad([tuple(bl.lerp(tl, t0)), tuple(br.lerp(tr, t0)), tuple(br.lerp(tr, t1)), tuple(bl.lerp(tl, t1))], key, tone, normal)


def knob(g, x, y, z, radius=0.014, key="steel", color=(0.80, 0.81, 0.83)):
    g.lathe((x, y, z), [(radius * 0.5, 0.0), (radius * 0.5, 0.012), (radius, 0.016), (radius, 0.026), (0.0, 0.030)], key, color,
            sides=6, axis=(0, -1, 0), caps="")


def tube_legs(g, xs, ys, z0, z1, radius, key, color, sides=6):
    for x in xs:
        for y in ys:
            g.cyl((x, y, z0), (x, y, z1), radius, key, color, sides=sides, caps="")


def carton(g, x, y, z, size, turn=0.0, tone=1.0, tape=True, color=(0.74, 0.78, 0.84), open_flaps=False, hard=None):
    """A cardboard box standing on z, with packing tape over the top seam."""
    start = g.mark()
    sx, sy, sz = size
    g.box((x, y, z + sz / 2), size, "cardboard", mul(color, grey(tone)), skip="b", div=0.22)
    g.move(start, rot("Z", turn, (x, y, z)))
    target = hard if hard is not None else g
    start = target.mark()
    if tape:
        tape_color = (0.72, 0.60, 0.40)
        target.quad([(x - sx / 2 + 0.004, y - 0.024, z + sz + 0.0015), (x + sx / 2 - 0.004, y - 0.024, z + sz + 0.0015),
                     (x + sx / 2 - 0.004, y + 0.024, z + sz + 0.0015), (x - sx / 2 + 0.004, y + 0.024, z + sz + 0.0015)],
                    "plastic", tape_color, (0, 0, 1))
        for side in (-1, 1):
            xx = x + side * (sx / 2 + 0.0015)
            target.quad([(xx, y - 0.024, z + sz - 0.07), (xx, y + 0.024, z + sz - 0.07), (xx, y + 0.024, z + sz - 0.004),
                         (xx, y - 0.024, z + sz - 0.004)], "plastic", tape_color, (side, 0, 0))
    if open_flaps:
        flap = mul(color, grey(tone * 0.92))
        for side in (-1, 1):
            hinge = y + side * sy / 2
            target.quad([(x - sx / 2, hinge, z + sz), (x + sx / 2, hinge, z + sz),
                         (x + sx / 2, hinge + side * sy * 0.07, z + sz + sy * 0.36), (x - sx / 2, hinge + side * sy * 0.07, z + sz + sy * 0.36)],
                        "cardboard", flap, (0, -side, 1))
            target.quad([(x - sx / 2, hinge, z + sz), (x + sx / 2, hinge, z + sz),
                         (x + sx / 2, hinge + side * sy * 0.07, z + sz + sy * 0.36), (x - sx / 2, hinge + side * sy * 0.07, z + sz + sy * 0.36)],
                        "cardboard", mul(flap, grey(0.8)), (0, side, -1))
    target.move(start, rot("Z", turn, (x, y, z)))


GOODS_COLORS = [(0.66, 0.24, 0.20), (0.78, 0.67, 0.28), (0.27, 0.40, 0.58), (0.80, 0.78, 0.72), (0.32, 0.50, 0.35),
                (0.78, 0.47, 0.22), (0.46, 0.33, 0.47), (0.74, 0.72, 0.36)]


def goods(soft, round_g, x0, x1, y, z, depth, kind, seed, fill=0.7, height=0.2):
    """A looted shelf row from x0 to x1 standing on z, front at y: boxes, tins, bottles or small
    medicine packs with gaps, a few knocked over."""
    x = x0
    slot = 0
    while x < x1 - 0.05:
        slot += 1
        r = hsh(slot, seed, 1)
        width = {"box": 0.13 + 0.10 * r, "tin": 0.085, "bottle": 0.075, "pack": 0.07 + 0.05 * r, "jar": 0.10}[kind]
        if x + width > x1:
            break
        if hsh(slot, seed, 2) > fill:
            x += width + 0.02
            continue
        color = mul(pick(GOODS_COLORS, slot // 3 if kind != "box" else slot, seed, 4), grey(0.80 + 0.2 * hsh(slot, seed, 5)))
        h = height * (0.75 + 0.25 * hsh(slot // 3, seed, 6))
        cx = x + width / 2
        cy = y + depth / 2 + 0.03 * (hsh(slot, seed, 7) - 0.3)
        if kind in ("box", "pack"):
            start = soft.mark()
            d = depth * (0.7 + 0.25 * hsh(slot, seed, 8))
            soft.box((cx, y + d / 2 + 0.01, z + h / 2), (width - 0.008, d, h), "plastic", color, skip="b")
            band = mul(color, grey(0.55)) if hsh(slot, seed, 9) > 0.4 else (0.9, 0.9, 0.86)
            soft.box((cx, y + 0.008, z + h * 0.62), (width - 0.004, 0.004, h * 0.3), "plastic", band, skip="k")
            if hsh(slot, seed, 10) > 0.86:
                soft.move(start, rot("Z", 25 * (hsh(slot, seed, 11) - 0.5), (cx, cy, z)))
        elif kind == "tin":
            lid = (0.62, 0.62, 0.60)
            if hsh(slot, seed, 10) > 0.88:
                round_g.lathe((cx - width * 0.2, cy, z + width * 0.42), [(width * 0.42, 0), (width * 0.42, h * 0.8)], "plastic", color,
                              sides=8, axis=(1, 0.3, 0), colors=[color])
            else:
                round_g.lathe((cx, cy, z), [(width * 0.42, 0), (width * 0.42, h * 0.8), (width * 0.38, h * 0.8)], "plastic", color,
                              sides=8, caps="t", colors=[color, lid])
        elif kind == "bottle":
            cap = mul(color, grey(0.5))
            body = mix(color, (0.85, 0.85, 0.8), 0.35)
            round_g.lathe((cx, cy, z), [(0.03, 0), (0.032, h * 0.62), (0.013, h * 0.86), (0.013, h), (0.0, h)], "plastic", body,
                          sides=6, caps="", colors=[body, body, cap, cap])
        else:
            lid = (0.80, 0.78, 0.70)
            round_g.lathe((cx, cy, z), [(0.042, 0), (0.042, h * 0.55), (0.036, h * 0.6), (0.036, h * 0.72), (0.0, h * 0.72)], "plastic",
                          color, sides=7, caps="", colors=[mix(color, (0.8, 0.75, 0.6), 0.5), lid, lid, lid])
        x += width + 0.012 + 0.03 * hsh(slot, seed, 12)


def run(models, tag):
    """Build and export the pieces named after "-- --only a,b" (all of them otherwise)."""
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = arguments[arguments.index("--only") + 1].split(",") if "--only" in arguments else list(models)
    common.reset_scene()
    total = 0
    failed = []
    for name in only:
        if name not in models:
            continue
        assets, builder, budget = models[name]
        for asset in assets:
            try:
                obj = builder(asset)
                total += common.triangles(obj)
                print(f"[{tag}]", common.export(obj, asset, budget))
                common.remove(obj)
            except Exception as error:  # report every broken piece, then fail the run
                import traceback
                failed.append(f"{asset}: {error} @ " + traceback.format_exc().strip().splitlines()[-3].strip())
                common.reset_scene()
    print(f"[{tag}] total triangles {total}")
    if failed:
        raise SystemExit(f"[{tag}] FAILED: " + " | ".join(failed))
