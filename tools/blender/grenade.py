"""Build the hand grenade item (docs/09 14.32) with Blender 5.3.

  blender -b --factory-startup --python-exit-code 1 --python tools/blender/grenade.py

One surface with vertex colours, metres, standing on its origin.
"""
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a_items as style  # noqa: E402

OUT = Path("assets/models/style_a/items/grenade.glb")
RADIUS = .032
MIDDLE = .0305
SIDES = 28
style.SWATCHES.update(grenade_olive="4d5c33", grenade_dark="37422a", grenade_band="c79a2c",
                      grenade_steel="6f7468", grenade_iron="3c3f3a")


def ball(mesh, key, low, high, steps, swell=0.0):
    """The part of the round body between two heights."""
    rows = []
    for i in range(steps + 1):
        z = low + (high - low) * i / steps
        r = math.sqrt(max(RADIUS ** 2 - (z - MIDDLE) ** 2, .009 ** 2)) + swell
        rows.append((0, 0, z, r, r))
    mesh.rings(rows, key, SIDES)


def strip(mesh, path, width, thick, key):
    """A bent metal strip along `path` (points of the Y-Z plane)."""
    points, faces = [], []
    for i, (y, z) in enumerate(path):
        before, after = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, len(path) - 1)])
        along = (after - before).normalized()
        out = Vector((-along.y, along.x)) * thick
        w = width * (1.0 - .35 * i / len(path)) * .5
        for x, lift in ((-w, 0), (w, 0), (w, 1), (-w, 1)):
            points.append((x, y + out.x * lift, z + out.y * lift))
    for i in range(len(path) - 1):
        a = i * 4
        faces += [(a + k, a + (k + 1) % 4, a + 4 + (k + 1) % 4, a + 4 + k) for k in range(4)]
    last = (len(path) - 1) * 4
    faces += [(3, 2, 1, 0), (last, last + 1, last + 2, last + 3)]
    mesh.add(points, faces, key)


def build():
    mesh = style.MeshParts()
    # The body: a flat foot, the seam of its two halves and one yellow band.
    ball(mesh, "grenade_dark", .0, .0025, 1)
    ball(mesh, "grenade_olive", .0025, .0605, 14)
    ball(mesh, "grenade_dark", MIDDLE - .0009, MIDDLE + .0009, 1, .0004)
    ball(mesh, "grenade_band", .0465, .0505, 2, .0003)
    # The collar, the fuse head and its cap.
    mesh.rings([(0, 0, .058, .0125, .0125), (0, 0, .0625, .0125, .0125), (0, 0, .0645, .0105, .0105),
                (0, 0, .071, .0105, .0105)], "grenade_steel", 14)
    mesh.box((0, .001, .0765), (.0165, .024, .012), "grenade_iron")
    mesh.box((0, -.0035, .0835), (.0125, .014, .003), "grenade_steel")
    # The lever: over the head, out, and down along the body.
    path = [(-.009, .0862), (.010, .0862), (.0165, .0845), (.0215, .0795), (.0243, .0715), (.0250, .0635)]
    for i in range(9):
        turn = math.radians(50 + 9.5 * i)
        path.append((math.sin(turn) * (RADIUS + .0032), MIDDLE + math.cos(turn) * (RADIUS + .0032)))
    strip(mesh, path[::-1], .0125, -.0014, "grenade_steel")
    # The pin through the head and its ring.
    mesh.limb((-.0125, -.004, .078), (.0125, -.004, .078), .0011, .0011, "grenade_steel", sides=6)
    ring = [(-.0135 - .0105 * (1 - math.cos(t)), -.004 + .0105 * math.sin(t), .0775 - .0085 * (1 - math.cos(t)))
            for t in (math.tau * i / 16 for i in range(17))]
    for a, b in zip(ring, ring[1:]):
        mesh.limb(a, b, .0009, .0009, "grenade_steel", sides=6)
    palette = style.material("Painted steel", (1, 1, 1, 1), vertex_colors=True)
    obj = style.mesh_object("grenade", mesh, palette)
    style.polish_mesh(obj)
    return obj


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    grenade = build()
    low, high = style.bounds([v.co for v in grenade.data.vertices])
    middle = (low + high) * .5
    middle.z = low.z
    for vertex in grenade.data.vertices:
        vertex.co -= middle
    size = high - low
    grenade.data.calc_loop_triangles()
    triangles = len(grenade.data.loop_triangles)
    assert .08 < size.z < .1 and max(size.x, size.y) < .09 and triangles < 6000, (tuple(size), triangles)
    grenade.select_set(True)
    bpy.context.view_layer.objects.active = grenade
    assert bpy.ops.export_scene.gltf(filepath=str(OUT.resolve()), export_format="GLB", use_selection=True,
                                     export_texcoords=False, export_animations=False, export_yup=True) == {"FINISHED"}
    print("CHECK grenade", triangles, tuple(round(v, 4) for v in size))
