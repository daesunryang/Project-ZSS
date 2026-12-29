"""Step 1 of a gun: its shapes and UVs. Arguments: -- <gun module> <work folder>."""
import importlib
import math
from pathlib import Path
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
import kit  # noqa: E402

GUN, WORK = sys.argv[sys.argv.index("--") + 1:][:2]
T0 = time.time()
# The engraved words: pictures of 200 x 150 mm, 16 dots to the millimetre.
DOTS = 16


def say(*a):
    print("[%s %5.1f]" % (GUN, time.time() - T0), *a, flush=True)


def named(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def draw_marks(side, words, corner):
    """words: (text, y where it begins, z of its foot, height of its capitals)."""
    draw = []
    for text, y, z, height in words:
        x = (corner[0] + 200 - y) if side == "l" else (y - corner[0])
        draw += ["-pointsize", "%.1f" % (height * DOTS / 0.7), "-annotate", "+%d+%d" % (x * DOTS, (corner[1] + 150 - z) * DOTS), text]
    subprocess.run(["magick", "-size", "%dx%d" % (200 * DOTS, 150 * DOTS), "xc:black", "-fill", "white", "-font", "C:/Windows/Fonts/bahnschrift.ttf",
                    *draw, "-colorspace", "Gray", "%s/%s_marks_%s.png" % (WORK, GUN, side)], check=True)


def coarse(soft):
    low = kit.soft_object(soft, False)
    bm = bmesh.new()
    bm.from_mesh(low.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(low.data)
    bm.free()
    mod = low.modifiers.new("d", "DECIMATE")
    mod.ratio = soft.tris / len(low.data.polygons)
    kit.apply_modifiers(low)
    # Thin triangles that were folded over while the mesh got coarser are melted away.
    for _turn in range(6):
        bm = bmesh.new()
        bm.from_mesh(low.data)
        bm.normal_update()
        out = kit.field_normals(soft.field, np.array([f.calc_center_median() for f in bm.faces]))
        bad = [f for f, n in zip(bm.faces, out) if f.normal.dot(n) < 0.15 or f.calc_area() < 1e-4]
        if bad:
            short = {min(f.edges, key=lambda e: e.calc_length()) for f in bad}
            bmesh.ops.collapse(bm, edges=list(short), uvs=False)
            bmesh.ops.dissolve_degenerate(bm, dist=1e-3, edges=bm.edges)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        bm.to_mesh(low.data)
        bm.free()
        if not bad:
            break
    say(soft.name, "folded in the end:", len(bad))
    low.data.polygons.foreach_set("use_smooth", np.ones(len(low.data.polygons), bool))
    places = np.array([v.co for v in low.data.vertices])
    low.data.normals_split_custom_set_from_vertices([tuple(v) for v in kit.field_normals(soft.field, places)])
    low.data.materials.append(named(soft.material))
    return low


def fine(soft):
    high = kit.soft_object(soft, True)
    high.data.polygons.foreach_set("use_smooth", np.ones(len(high.data.polygons), bool))
    if soft.values:
        co = np.empty(len(high.data.vertices) * 3, np.float32)
        high.data.vertices.foreach_get("co", co)
        for name, v in soft.values(co.reshape(-1, 3).astype(float)).items():
            high.data.attributes.new(name, "FLOAT", "POINT").data.foreach_set("value", v.astype(np.float32))
    high.data.materials.append(named(soft.material))
    say(soft.name, len(high.data.polygons), "fine quads")


def join(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    one = bpy.context.view_layer.objects.active
    one.name = one.data.name = name
    return one


def triangles(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


bpy.ops.wm.read_factory_settings(use_empty=True)
gun = importlib.import_module(GUN)
for side, words in gun.MARKS.items():
    draw_marks(side, words, gun.MARKS_CORNER)

# ------------------------------------------------------------------ shapes
members = {}
for soft in gun.SOFTS:
    fine(soft)
    members[soft.name] = [coarse(soft)]
groups = gun.solids()
# What lies deeper than a coarse form shows is only baked onto it.
for soft_name, part in gun.ONLY_BAKED.items():
    obs = next(parts for parts in groups.values() if part in parts).pop(part)
    for ob in obs:
        ob.data.materials.clear()
        ob.data.materials.append(named(gun.WEARS[part]))
    join(obs, soft_name + "_extra")
for group, parts in groups.items():
    members[group] = []
    for part, obs in parts.items():
        for ob in obs:
            ob.name = group + "_" + part
            ob.data.materials.clear()
            ob.data.materials.append(named(gun.WEARS[part]))
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.dissolve_degenerate(bm, dist=2e-3, edges=bm.edges)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
            bm.to_mesh(ob.data)
            bm.free()
            ob.data.polygons.foreach_set("use_smooth", np.ones(len(ob.data.polygons), bool))
            ob.data.set_sharp_from_angle(angle=math.radians(26))
            w = ob.modifiers.new("n", "WEIGHTED_NORMAL")
            w.keep_sharp = True
            kit.apply_modifiers(ob)
            members[group].append(ob)
lows = [ob for obs in members.values() for ob in obs]
say("triangles", {g: sum(triangles(o) for o in obs) for g, obs in members.items()}, sum(triangles(o) for o in lows))

# ------------------------------------------------------------------ UVs: what is never seen gets little room
for ob in lows:
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    flags = np.array([gun.unseen(ob.name.split(".")[0], p.center) for p in ob.data.polygons], np.int32)
    ob.data.attributes.new("unseen", "INT", "FACE").data.foreach_set("value", flags)
lows = [join(obs, "low_" + group) for group, obs in members.items()]
bpy.ops.object.select_all(action="DESELECT")
for ob in lows:
    ob.select_set(True)
bpy.context.view_layer.objects.active = lows[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_mode(type="FACE")


def choose(value):
    for ob in lows:
        b = bmesh.from_edit_mesh(ob.data)
        flag = b.faces.layers.int["unseen"]
        for f in b.faces:
            f.select_set(value is None or f[flag] == value)
        bmesh.update_edit_mesh(ob.data)


for value in (0, 1):
    choose(value)
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.5, correct_aspect=False, scale_to_bounds=False)
choose(None)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
for ob in lows:
    b = bmesh.from_edit_mesh(ob.data)
    uv, flag = b.loops.layers.uv.active, b.faces.layers.int["unseen"]
    for f in b.faces:
        if f[flag]:
            for corner in f.loops:
                corner[uv].uv *= 0.25
    bmesh.update_edit_mesh(ob.data)
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=0.0022, shape_method="AABB")
bpy.ops.object.mode_set(mode="OBJECT")
area = 0.0
for ob in lows:
    uv = ob.data.uv_layers.active.data
    ob.data.calc_loop_triangles()
    for t in ob.data.loop_triangles:
        a, b, c = (uv[i].uv for i in t.loops)
        area += abs((b - a).cross(c - a)) / 2
say("uv filled %.0f%%" % (area * 100))
bpy.ops.wm.save_as_mainfile(filepath="%s/%s_parts.blend" % (WORK, GUN))
say("saved")
