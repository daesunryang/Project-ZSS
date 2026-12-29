"""What every gun of the gunsmith is made of, in millimetres (muzzle +Y, up +Z, right +X).

Moulded or forged forms (frames, grips, shells) are distance fields, a fine mesh
of which is baked onto a coarse one. Everything machined is cut from solids.
"""
import math
from typing import Callable, NamedTuple, Optional

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector


# ------------------------------------------------------------------ small maths
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def curve(points, steps=10):
    """Closed Catmull-Rom line; a third value 1 marks a corner."""
    n = len(points)
    out = []
    for i in range(n):
        p1, p2 = np.array(points[i][:2], float), np.array(points[(i + 1) % n][:2], float)
        c1, c2 = len(points[i]) > 2, len(points[(i + 1) % n]) > 2
        if c1 and c2:
            out.append(p1)
            continue
        p0 = p1 - (p2 - p1) if c1 else np.array(points[i - 1][:2], float)
        p3 = p2 + (p2 - p1) if c2 else np.array(points[(i + 2) % n][:2], float)
        length = np.linalg.norm(p2 - p1)
        m1 = (p2 - p0) / max(length + np.linalg.norm(p1 - p0), 1e-6) * length
        m2 = (p3 - p1) / max(np.linalg.norm(p3 - p2) + length, 1e-6) * length
        for s in range(steps):
            t = s / steps
            out.append((2 * t**3 - 3 * t**2 + 1) * p1 + (t**3 - 2 * t**2 + t) * m1
                       + (-2 * t**3 + 3 * t**2) * p2 + (t**3 - t**2) * m2)
    return np.array(out)


_known = {}


def line_distance(points, Y, Z, closed=True):
    """Distance to a line; negative inside a closed one. Kept for the grid in use."""
    if np.ndim(Y) != 2:
        return _line_distance(points, Y, Z, closed)
    key = (points.tobytes(), id(Y), id(Z))
    if key not in _known:
        _known[key] = _line_distance(points, Y, Z, closed)
    return _known[key]


def _line_distance(points, Y, Z, closed):
    a = points if closed else points[:-1]
    b = np.roll(points, -1, axis=0) if closed else points[1:]
    y, z = np.ravel(Y), np.ravel(Z)
    best = np.full(y.shape, 1e9)
    inside = np.zeros(y.shape, bool)
    for (ay, az), (by, bz) in zip(a, b):
        dy, dz = by - ay, bz - az
        t = np.clip(((y - ay) * dy + (z - az) * dz) / max(dy * dy + dz * dz, 1e-12), 0, 1)
        best = np.minimum(best, (y - ay - t * dy) ** 2 + (z - az - t * dz) ** 2)
        if closed and az != bz:
            inside ^= ((az > z) != (bz > z)) & (y < (by - ay) * (z - az) / (bz - az) + ay)
    d = np.sqrt(best)
    d[inside] *= -1
    return d.reshape(np.shape(Y))


def rect(Y, Z, y0, y1, z0, z1, r=0.0):
    qy = np.abs(Y - 0.5 * (y0 + y1)) - 0.5 * (y1 - y0) + r
    qz = np.abs(Z - 0.5 * (z0 + z1)) - 0.5 * (z1 - z0) + r
    return np.hypot(np.maximum(qy, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qy, qz), 0) - r


def rounded(p, q, r):
    """The solid inside both distances, its edge rounded by r."""
    a, b = p + r, q + r
    return np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - r


def engrave(d, region, depth):
    return np.maximum(d, np.minimum(-region, d + depth))


# ------------------------------------------------------------------ moulded forms
class Soft(NamedTuple):
    """A form given by its distance field(x, y, z, fine)."""
    name: str
    material: str
    field: Callable
    low: tuple
    high: tuple
    tris: int
    # The grids of the fine and the coarse mesh.
    steps: tuple = (0.35, 0.45)
    # (n, 3) points of the fine mesh -> {attribute: values}, for the materials.
    values: Optional[Callable] = None


def surface_net(field, origin, step):
    """Naive surface nets: vertices, quads."""
    s = field < 0
    nx, ny, nz = s.shape
    cube = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    count = sum(s[i:nx - 1 + i, j:ny - 1 + j, k:nz - 1 + k].astype(np.int8) for i, j, k in cube)
    active = np.argwhere((count > 0) & (count < 8))
    index = np.full((nx - 1, ny - 1, nz - 1), -1, np.int32)
    index[tuple(active.T)] = np.arange(len(active))
    total = np.zeros((len(active), 3))
    hits = np.zeros(len(active))
    for a in cube:
        for axis in range(3):
            if a[axis]:
                continue
            b = list(a)
            b[axis] = 1
            fa, fb = field[tuple((active + a).T)], field[tuple((active + b).T)]
            cut = (fa < 0) != (fb < 0)
            place = np.array(a, float)[None].repeat(cut.sum(), 0)
            place[:, axis] = fa[cut] / (fa[cut] - fb[cut])
            total[cut] += place
            hits[cut] += 1
    verts = (active + total / hits[:, None]) * step + origin
    quads = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        lo, hi = [slice(None)] * 3, [slice(None)] * 3
        lo[axis], hi[axis] = slice(0, -1), slice(1, None)
        cut = np.argwhere(s[tuple(lo)] != s[tuple(hi)])
        cut = cut[(cut[:, u] > 0) & (cut[:, v] > 0) & (cut[:, u] < s.shape[u] - 1) & (cut[:, v] < s.shape[v] - 1)]
        out = s[tuple(cut.T)]
        ring = []
        for du, dv in ((1, 1), (0, 1), (0, 0), (1, 0)):
            c = cut.copy()
            c[:, u] -= du
            c[:, v] -= dv
            ring.append(index[tuple(c.T)])
        q = np.stack(ring, 1)
        q[~out] = q[~out][:, ::-1]
        quads.append(q)
    return verts, np.concatenate(quads)


def link(name, me):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def soft_object(soft, fine):
    step = soft.steps[0 if fine else 1]
    xs, ys, zs = (np.arange(a, b + step, step) for a, b in zip(soft.low, soft.high))
    Y, Z = np.meshgrid(ys, zs, indexing="ij")
    field = np.empty((len(xs), len(ys), len(zs)), np.float32)
    for i, x in enumerate(xs):
        field[i] = soft.field(np.float64(x), Y, Z, fine)
    _known.clear()
    verts, quads = surface_net(field, np.array([xs[0], ys[0], zs[0]]), step)
    name = soft.name + ("_high" if fine else "")
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    me.loops.add(quads.size)
    me.loops.foreach_set("vertex_index", quads.astype(np.int32).ravel())
    me.polygons.add(len(quads))
    me.polygons.foreach_set("loop_start", np.arange(0, quads.size, 4, dtype=np.int32))
    me.update(calc_edges=True)
    me.validate()
    return link(name, me)


def field_normals(field, points, eps=0.15):
    """The way out of the coarse form at every point."""
    n = np.zeros_like(points)
    for axis in range(3):
        for sign in (1, -1):
            p = points.copy()
            p[:, axis] += sign * eps
            n[:, axis] += sign * field(p[:, 0], p[:, 1], p[:, 2], False)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


# ------------------------------------------------------------------ solids
def from_bmesh(name, bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(name, me)


def prism(name, points, lo, hi, axis="x"):
    """points: (y, z) pushed along x, or (x, z) pushed along y."""
    bm = bmesh.new()
    rings = [[bm.verts.new((at, a, b) if axis == "x" else (a, at, b)) for a, b in points] for at in (lo, hi)]
    n = len(points)
    bm.faces.new(rings[0])
    bm.faces.new(rings[1][::-1])
    for i in range(n):
        bm.faces.new((rings[0][i], rings[1][i], rings[1][(i + 1) % n], rings[0][(i + 1) % n]))
    return from_bmesh(name, bm)


def box(name, x0, x1, y0, y1, z0, z1):
    return prism(name, [(y0, z0), (y1, z0), (y1, z1), (y0, z1)], x0, x1)


def arc(cx, cz, r, start, end, steps):
    """Points on a circle, in degrees."""
    return [(cx + r * math.cos(math.radians(start + (end - start) * i / steps)),
             cz + r * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


def lathe(name, profile, z, segments=32, across=0.0, axis="y"):
    """profile: (along, radius); a radius 0 closes the end, else a flat face does."""
    bm = bmesh.new()
    rings = []
    for at, r in profile:
        turns = [2 * math.pi * (i + 0.5) / segments for i in range(segments)] if r > 0 else [0.0]
        ring = []
        for t in turns:
            c, s = across + r * math.cos(t), z + r * math.sin(t)
            ring.append(bm.verts.new((c, at, s) if axis == "y" else (at, c, s)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[i], b[0], a[j]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))
    for ring in (rings[0], rings[-1]):
        if len(ring) > 1:
            bm.faces.new(ring)
    return from_bmesh(name, bm)


def upright(name, profile, x, y, segments=16):
    """A lathed piece that stands on the gun: profile (height, radius)."""
    ob = lathe(name, profile, 0.0, segments)
    ob.data.transform(Matrix(((1, 0, 0, x), (0, 0, 1, y), (0, 1, 0, 0), (0, 0, 0, 1))))
    ob.data.flip_normals()
    return ob


def loft(name, rings):
    bm = bmesh.new()
    rows = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return from_bmesh(name, bm)


def rounded_rect(half_x, y0, y1, z, r_back, r_front, seg=4):
    out = []
    for sx, y, sy, r, start in ((1, y1, 1, r_front, 0), (-1, y1, 1, r_front, 90), (-1, y0, -1, r_back, 180), (1, y0, -1, r_back, 270)):
        for i in range(seg + 1):
            t = math.radians(start + 90 * i / seg)
            out.append((sx * (half_x - r) + r * math.cos(t), y - sy * r + r * math.sin(t), z))
    return out


def apply_modifiers(ob):
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(graph), depsgraph=graph)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    bpy.data.meshes.remove(old)


def boolean(ob, others, how="DIFFERENCE"):
    for other in others:
        mod = ob.modifiers.new("b", "BOOLEAN")
        mod.operation, mod.solver, mod.object = how, "EXACT", other
        apply_modifiers(ob)
        me = other.data
        bpy.data.objects.remove(other)
        bpy.data.meshes.remove(me)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.6), verts=bm.verts, edges=bm.edges)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def bevel(ob, width, segments=1, angle=24):
    mod = ob.modifiers.new("v", "BEVEL")
    mod.width, mod.segments, mod.limit_method, mod.angle_limit = width, segments, "ANGLE", math.radians(angle)
    mod.use_clamp_overlap = True
    apply_modifiers(ob)
    return ob


def cut_plane(ob, point, normal):
    """Throws away what is on the side the normal points to."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=point, plane_no=Vector(normal).normalized(), clear_outer=True)
    bmesh.ops.holes_fill(bm, edges=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)], sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def grooves(name, ys, z0, z1, tilt, depth, half=0.6, at=12.75, middle=34.0):
    """Cutters for the ribs a hand draws the slide by, wider at the outside."""
    bm = bmesh.new()
    for side in (1, -1):
        for y in ys:
            rows = []
            for x, h in ((at - depth, half), (at + 7.25, half + (7.25 + depth) * 0.45)):
                rows.append([bm.verts.new((side * x, y + dy + (z - middle) * math.tan(math.radians(tilt)), z))
                             for dy, z in ((-h, z0), (h, z0), (h, z1), (-h, z1))])
            a, b = rows
            bm.faces.new(a)
            bm.faces.new(b[::-1])
            for i in range(4):
                bm.faces.new((a[i], b[i], b[(i + 1) % 4], a[(i + 1) % 4]))
    return from_bmesh(name, bm)


def disc(name, x, y, z, r, seg=12):
    """A painted dot, seen from behind the gun."""
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new((x + r * math.cos(2 * math.pi * i / seg), y, z + r * math.sin(2 * math.pi * i / seg))) for i in range(seg)])
    face.normal_update()
    if face.normal.y > 0:
        face.normal_flip()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(name, me)


def rail(name, y0, y1, foot, up=1, base=15.6, slot_from=4.8):
    """A rail for sights or lamps (MIL-STD-1913: 21.2 mm wide, a slot every 10 mm).

    foot: the height it stands on; up: 1 above it, -1 below; base: how wide it is
    where it meets the gun."""
    side = [(0.5 * base, 0.0), (7.8, 2.2), (7.8, 3.0), (10.6, 5.4), (10.6, 6.2), (9.0, 7.8)]
    outline = [(x, foot + up * h) for x, h in side]
    ob = prism(name, outline + [(-x, z) for x, z in outline[::-1]], y0, y1, "y")
    slots = int((y1 - y0 - 6.0) // 10.0)
    first = 0.5 * (y0 + y1) - 5.0 * (slots - 1)
    boolean(ob, [box("slot", -20, 20, first + 10 * i - 2.65, first + 10 * i + 2.65, *sorted((foot + up * slot_from, foot + up * 12)))
                 for i in range(slots)])
    return bevel(ob, 0.3, 1)
