"""Generate the LAST HAVEN Style A actor GLBs and 1600 x 900 lineups.

Run Blender in background from the repository root with
  --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a_actors.py
Use -- --verify-only to reimport existing models and check the PNGs.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from assets_style_a import ROUGHNESS, aged_color, polish_mesh  # noqa: E402

# Palette, mesh helpers, base clips and lighting adapted from assets_style_a.py.
WIDTH, HEIGHT = 1600, 900
FPS = 24
KEY_DIRECTION = Vector((-0.55, -0.68, 0.86)).normalized()

BASE_PALETTE = {
    "backdrop": "b2bdb6",
    "stone": "999589",
    "boot": "554437",
    "sole": "343635",
    "pants": "525d65",
    "jacket": "b77a43",
    "jacket_light": "d19a56",
    "strap": "474f47",
    "skin": "ca9273",
    "skin_light": "daaa88",
    "hair": "44392e",
    "eye": "352e31",
    "eye_light": "e9d7ba",
}
SWATCHES = BASE_PALETTE.copy()


class MeshParts:
    """Collect flat faces and their palette keys."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.material_keys = []

    def add(self, vertices, faces, material):
        offset = len(self.vertices)
        self.vertices.extend(Vector(vertex) for vertex in vertices)
        self.faces.extend(tuple(offset + index for index in face) for face in faces)
        self.material_keys.extend([material] * len(faces))

    def box(self, center, dimensions, material, rotation=None):
        x, y, z = (extent / 2 for extent in dimensions)
        points = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                  (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        if rotation is not None:
            points = [rotation @ Vector(point) for point in points]
        vertices = [Vector(center) + Vector(point) for point in points]
        self.add(vertices, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4),
                            (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], material)

    def rings(self, profiles, material, sides=8, rotation=None, origin=(0, 0, 0)):
        """Join ordered elliptical cross-sections with capped ends."""
        points = []
        for x, y, z, rx, ry in profiles:
            for side in range(sides):
                angle = (side + 0.5) * math.tau / sides
                point = Vector((x + rx * math.cos(angle), y + ry * math.sin(angle), z))
                if rotation is not None:
                    point = rotation @ point
                points.append(Vector(origin) + point)
        top = (len(profiles) - 1) * sides
        faces = [tuple(reversed(range(sides))), tuple(range(top, top + sides))]
        for base in range(0, top, sides):
            for side in range(sides):
                a, b = base + side, base + (side + 1) % sides
                faces.append((a, b, b + sides, a + sides))
        self.add(points, faces, material)

    def limb(self, start, end, width_start, width_end, material, depth=0.90, sides=8):
        offset = Vector(end) - Vector(start)
        self.rings([(0, 0, 0, width_start, width_start * depth),
                    (0, 0, offset.length, width_end, width_end * depth)], material,
                   sides, offset.to_track_quat("Z", "Y"), start)

    def oval(self, center, radii, material, sides=9):
        """Add a faceted ellipsoid with vertices at the vertical extrema."""
        x, y, z = radii
        latitudes = 5
        vertices = [(0, 0, -z)]
        for row in range(1, latitudes):
            latitude = math.pi * row / latitudes
            for side in range(sides):
                longitude = math.tau * (side + 0.5 * (row % 2)) / sides
                vertices.append((x * math.sin(latitude) * math.cos(longitude),
                                 y * math.sin(latitude) * math.sin(longitude),
                                 -z * math.cos(latitude)))
        top = len(vertices)
        vertices.append((0, 0, z))
        faces = [(0, 1 + (i + 1) % sides, i + 1) for i in range(sides)]
        for row in range(latitudes - 2):
            for side in range(sides):
                a = 1 + row * sides + side
                b = 1 + row * sides + (side + 1) % sides
                faces.extend(((a, b, a + sides), (b, b + sides, a + sides)))
        faces.extend((top - sides + i, top - sides + (i + 1) % sides, top) for i in range(sides))
        self.add([Vector(center) + Vector(vertex) for vertex in vertices], faces, material)


def point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def area_light(collection, name, position, power, size, color, target):
    light = bpy.data.lights.new(name, "AREA")
    light.energy, light.shape, light.size, light.color = power, "DISK", size, color
    obj = bpy.data.objects.new(name, light)
    collection.objects.link(obj)
    obj.location = position
    point_at(obj, target)


def color(key):
    return hex_color(SWATCHES[key])


def hex_color(value):
    return aged_color(value, saturation=.78, brightness=.93)


def material(name, base, vertex_colors=False):
    result = bpy.data.materials.new(name)
    result.diffuse_color = base
    nodes = result.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = base
    shader.inputs["Roughness"].default_value = ROUGHNESS
    if vertex_colors:
        attribute = nodes.new("ShaderNodeVertexColor")
        attribute.layer_name = "Palette"
        result.node_tree.links.new(attribute.outputs["Color"], shader.inputs["Base Color"])
    return result


def mesh_object(name, parts, materials, palette=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()
    if palette is not None:
        # One surface lets every static model draw in a single MultiMesh pass.
        mesh.materials.append(palette)
        corners = mesh.color_attributes.new(name="Palette", type="BYTE_COLOR", domain="CORNER")
        for polygon, key in zip(mesh.polygons, parts.material_keys):
            swatch = color(key)
            for index in polygon.loop_indices:
                corners.data[index].color = swatch
    else:
        keys = list(dict.fromkeys(parts.material_keys))
        index_of = {key: index for index, key in enumerate(keys)}
        for key in keys:
            mesh.materials.append(materials[key])
        for polygon, key in zip(mesh.polygons, parts.material_keys):
            polygon.material_index = index_of[key]
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def poly_oval(mesh, center, radii, key, subdivision=1):
    """Use an icosphere crown for a faceted silhouette with few triangles."""
    import bmesh
    geometry = bmesh.new()
    bmesh.ops.create_icosphere(geometry, subdivisions=subdivision, radius=1.0)
    geometry.verts.index_update()
    points = [Vector(center) + Vector(tuple(v.co[i] * radii[i] for i in range(3))) for v in geometry.verts]
    faces = [tuple(v.index for v in face.verts) for face in geometry.faces]
    mesh.add(points, faces, key)
    geometry.free()


HAIR_STYLES = ("short", "buzz", "bob", "medium", "long", "ponytail", "bun", "curly")


def hair(mesh, style):
    if style == "buzz":
        mesh.rings([(0, -0.004, 1.638, 0.095, 0.089), (0, 0.002, 1.683, 0.087, 0.081),
                    (0, 0.008, 1.738, 0.052, 0.053)], "hair", 10)
        return
    mesh.oval((0, 0.013, 1.66), (0.105, 0.102, 0.099), "hair", 9)
    if style in ("short", "bob", "medium"):
        mesh.oval((-0.036, -0.058, 1.692), (0.068, 0.050, 0.051), "hair", 8)
    if style in ("bob", "medium", "long"):
        endpoint = {"bob": 1.522, "medium": 1.444, "long": 1.315}[style]
        for sign in (-1, 1):
            mesh.limb((sign * 0.065, 0.03, 1.675), (sign * 0.094, 0.068, endpoint),
                      0.063, 0.042, "hair", sides=6)
        mesh.limb((0, 0.056, 1.675), (0, 0.103, endpoint - 0.015), 0.083, 0.070, "hair", sides=7)
    elif style == "ponytail":
        mesh.oval((0, 0.102, 1.627), (0.048, 0.043, 0.048), "strap", 7)
        mesh.limb((0, 0.111, 1.626), (0.025, 0.156, 1.431), 0.055, 0.029, "hair", sides=7)
    elif style == "bun":
        poly_oval(mesh, (0, 0.092, 1.72), (0.071, 0.064, 0.065), "hair", 2)
    elif style == "curly":
        for i in range(7):
            angle = i * math.tau / 7
            poly_oval(mesh, (0.073 * math.cos(angle), 0.073 * math.sin(angle), 1.684 + 0.016 * (i % 2)),
                      (0.048, 0.048, 0.057), "hair")


def add_bone(armature, name, head, tail, parent=None):
    bone = armature.edit_bones.new("b_" + name)
    bone.head, bone.tail = head, tail
    if parent is not None:
        bone.parent = armature.edit_bones["b_" + parent]


# Human meshes share the same rig and can be turned on independently.
TOPS = ("jacket", "tee", "hoodie", "vest", "scrubs", "coveralls", "security", "apron")
BOTTOMS = ("pants", "shorts", "skirt")
SHOES = ("boots", "sneakers", "work_shoes")
HATS = ("cap", "beanie")
ZOMBIES = {
    # Top, bottom, shoes, hat, hair, width, height, skin, top colour, bottom colour, scar, lean.
    "workwear": ("workwear", "pants", "boots", "hard_hat", "", 1.13, 1.03,
                 "8b9178", "647681", "585e56", "forearm", -5),
    "suit": ("suit", "pants", "work_shoes", "", "short", 0.91, 1.04,
             "a19883", "474851", "4c4e58", "cheek", 4),
    "patient": ("gown", "gown", "slippers", "", "", 0.86, 0.96,
                "b3b295", "a3bbad", "a3bbad", "shin", -8),
    "police": ("police", "pants", "boots", "patrol", "", 1.05, 1.06,
               "87948a", "3e5265", "495866", "neck", 4),
    "firefighter": ("firefighter", "pants", "boots", "fire_helmet", "", 1.19, 1.04,
                    "8a7a68", "947455", "756149", "sleeve", -6),
    "student": ("uniform", "skirt", "sneakers", "", "bob", 0.87, 0.92,
                "9baa91", "8f9f9b", "626981", "knee", 7),
    "delivery": ("delivery", "shorts", "sneakers", "cap", "", 0.99, 1.01,
                 "9a8b82", "925a4a", "656755", "ribs", 5),
}
RENDERS = ("zombie_lineup.png", "survivor_lineup.png", "weapon_grips.png")
NEUTRALS = {
    "rubber": "383e43", "canvas": "c3b6a3", "paper": "ded8b7", "badge": "bda269",
    "reflector": "e0ca65", "wound": "6b4646", "clotted": "503a39", "glove": "434341",
    "lining": "c9c2ad", "rust": "8b4941", "white": "e5e2d5",
}

# Actor faces -Y in Blender and +Z after glTF conversion. Right is -X.
SIDES = ((1, "l"), (-1, "r"))
LIMBS = {
    side: ((sign * 0.189, 0, 1.32), (sign * 0.252, 0, 1.078), (sign * 0.271, -0.04, 0.853),
           (sign * 0.103, 0.015, 0.88), (sign * 0.111, -0.037, 0.48), (sign * 0.113, 0.025, 0.12))
    for sign, side in SIDES
}
GRIP_UP = Vector((0, -1, 0.26)).normalized()
GRIP_X = Vector((1, 0, 0))
# Blender representation of the item's Godot X/Y/Z axes.
GRIP_AXES = Matrix((GRIP_X, GRIP_UP, GRIP_X.cross(GRIP_UP))).transposed()
GRIP_INSET = 0.085


class SkinnedParts:
    def __init__(self):
        self.mesh = MeshParts()
        self.weights = {}

    def add(self, bone, piece, weight=1.0):
        offset = len(self.mesh.vertices)
        self.mesh.vertices.extend(piece.vertices)
        self.mesh.faces.extend(tuple(offset + index for index in face) for face in piece.faces)
        self.mesh.material_keys.extend(piece.material_keys)
        self.weights.setdefault(bone, []).extend((offset + i, weight) for i in range(len(piece.vertices)))


def waistcloth(part, lower, flare, material):
    """Blend the skirt/gown hem between both legs."""
    cloth = MeshParts()
    cloth.rings([(0, 0.005, lower, flare, 0.132),
                 (0, 0.01, 0.73, 0.197, 0.117),
                 (0, 0.015, 0.90, 0.164, 0.103)], material, 12)
    offset = len(part.mesh.vertices)
    part.add("root", cloth, 0.0)
    for index, vertex in enumerate(cloth.vertices, offset):
        influence = 1.0 if vertex.z < 0.73 else 0.52 if vertex.z < 0.85 else 0.0
        blend = min(1.0, abs(vertex.x) / 0.16)
        side = "l" if vertex.x > 0.0 else "r"
        other = "r" if side == "l" else "l"
        part.weights.setdefault("leg_" + side, []).append((index, influence * (0.5 + blend * 0.5)))
        part.weights.setdefault("leg_" + other, []).append((index, influence * (0.5 - blend * 0.5)))
        part.weights["root"][index - offset] = (index, 1.0 - influence)


def jacket_lapels(mesh):
    for sign in (-1, 1):
        mesh.add([(sign * x, y, z) for x, y, z in
                  ((0.031, -0.089, 1.412), (0.118, -0.105, 1.333), (0.095, -0.132, 1.269),
                   (0.108, -0.136, 1.236), (0.024, -0.137, 1.073))],
                 [(0, 1, 2, 3, 4) if sign > 0 else (4, 3, 2, 1, 0)], "jacket_light")


def stitched_cross(mesh, center):
    x, y, z = center
    mesh.box((x, y, z), (0.046, 0.012, 0.015), "white")
    mesh.box((x, y, z), (0.015, 0.012, 0.046), "white")


def tear(mesh, center, span):
    """Angular cloth damage with a dark, inset-looking centre."""
    x, y, z = center
    w, h = span
    mesh.add([(x + w * u, y, z + h * v) for u, v in
              ((-0.5, 0.46), (0.3, 0.22), (0.5, -0.45), (-0.16, -0.17), (-0.43, -0.5))],
             [(4, 3, 2, 1, 0)], "wound")
    mesh.add([(x + w * u, y - 0.002, z + h * v) for u, v in
              ((-0.35, 0.21), (0.19, 0.08), (0.36, -0.32), (-0.12, -0.05))],
             [(3, 2, 1, 0)], "clotted")


def make_top(style, scar=""):
    part = SkinnedParts()
    body = MeshParts()
    bulky = style in ("hoodie", "vest", "firefighter", "workwear", "police", "security")
    short = style in ("tee", "scrubs", "gown", "delivery", "vest", "apron")
    hem = 0.795 if style in ("gown", "firefighter", "coveralls", "apron") else 0.844
    shoulder_w = 0.23 if bulky else 0.207
    body.rings([(0, 0.012, hem, 0.170, 0.106), (0, 0.014, 0.969, 0.174, 0.112),
                (0, 0.002, 1.165, 0.194, 0.128), (0, 0, 1.323, shoulder_w, 0.124),
                (0, -0.015, 1.414, 0.111, 0.083)], "jacket", 12)
    neck_size = 0.072 if style == "hoodie" else 0.060
    body.rings([(0, -0.01, 1.371, neck_size, 0.063), (0, -0.013, 1.505, 0.052, 0.056)], "skin", 8)
    if style in ("jacket", "suit", "uniform", "security", "coveralls"):
        jacket_lapels(body)
    if style in ("suit", "uniform"):
        body.add([(-0.071, -0.091, 1.405), (0.071, -0.091, 1.405), (0.020, -0.134, 1.124),
                  (-0.020, -0.134, 1.124)], [(3, 2, 1, 0)], "white")
        body.add([(-0.022, -0.102, 1.383), (0.022, -0.102, 1.383), (0.012, -0.130, 1.317),
                  (0.022, -0.135, 1.191), (0, -0.138, 1.156), (-0.022, -0.135, 1.191),
                  (-0.011, -0.130, 1.317)], [(6, 5, 4, 3, 2, 1, 0)], "rust")
    if style in ("jacket", "hoodie", "vest", "coveralls", "firefighter", "delivery"):
        body.box((0, -0.121, 1.10), (0.017, 0.036, 0.45), "strap")
    if style == "hoodie":
        body.oval((0, 0.066, 1.388), (0.155, 0.142, 0.087), "jacket_light", 8)
        for sign in (-1, 1):
            x = sign * 0.053
            body.limb((x, -0.102, 1.386), (x * 1.4, -0.139, 1.222), 0.006, 0.006, "canvas", sides=5)
        body.box((0, -0.119, 0.996), (0.258, 0.058, 0.105), "jacket_light")
    if style in ("vest", "police", "security"):
        body.rings([(0, 0.007, 0.927, 0.181, 0.122), (0, 0.003, 1.267, 0.200, 0.146),
                    (0, 0, 1.330, 0.164, 0.134)], "jacket_light", 8)
        body.box((0, -0.145, 1.092), (0.265, 0.031, 0.032), "strap")
    if style in ("jacket", "workwear", "vest", "police", "security", "firefighter", "coveralls"):
        for sign in (-1, 1):
            x = sign * 0.106
            z = 1.065 if style in ("jacket", "firefighter", "vest") else 1.235
            body.box((x, -0.119, z), (0.109, 0.049, 0.092), "jacket_light")
            body.box((x, -0.147, z + 0.036), (0.113, 0.025, 0.029), "jacket")
    if style in ("workwear", "firefighter", "delivery"):
        body.rings([(0, 0.006, 0.875, 0.179, 0.117), (0, 0.006, 0.909, 0.181, 0.117)],
                   "reflector", 10)
        for sign in (-1, 1):
            x = sign * 0.149
            body.limb((x, -0.090, 0.932), (x, -0.105, 1.342), 0.014, 0.014, "reflector", sides=4)
    if style in ("police", "security", "scrubs", "delivery"):
        body.box((0.109, -0.139, 1.279), (0.067, 0.023, 0.05), "paper" if style == "scrubs" else "badge")
    if style == "scrubs":
        body.add([(-0.085, -0.075, 1.415), (0.085, -0.075, 1.415), (0, -0.135, 1.237)],
                 [(2, 1, 0)], "skin")
        body.box((-0.092, -0.126, 1.135), (0.105, 0.027, 0.102), "jacket_light")
        stitched_cross(body, (-0.092, -0.148, 1.146))
    if style == "coveralls":
        body.box((-0.087, -0.144, 1.279), (0.117, 0.024, 0.041), "canvas")
        body.box((0, -0.113, 0.932), (0.304, 0.038, 0.041), "strap")
    if style == "gown":
        for z in (1.31, 1.245, 1.18, 1.115, 1.05, 0.985, 0.92):
            body.box((0.070 if round(z * 1000) % 2 else -0.070, -0.127, z),
                     (0.019, 0.018, 0.019), "jacket_light")
        body.box((-0.059, 0.116, 1.20), (0.199, 0.038, 0.017), "lining")
    if style == "apron":
        body.box((0, -0.124, 1.12), (0.224, 0.048, 0.40), "jacket_light")
        body.box((0, -0.116, 0.914), (0.312, 0.045, 0.188), "jacket_light")
        body.box((0, -0.151, 0.956), (0.196, 0.034, 0.105), "jacket")
    if scar == "neck":
        tear(body, (-0.018, -0.074, 1.446), (0.065, 0.048))
    if scar == "ribs":
        tear(body, (0.063, -0.135, 1.049), (0.160, 0.18))
    part.add("torso", body)

    for _, side in SIDES:
        shoulder, elbow, wrist = map(Vector, LIMBS[side][:3])
        upper, lower = MeshParts(), MeshParts()
        ragged = (scar, side) in (("forearm", "r"), ("sleeve", "l"))
        short_sleeve = shoulder.lerp(elbow, 0.42 if style == "vest" else 0.52)
        if short:
            upper.limb(shoulder, short_sleeve, 0.076, 0.070, "jacket", sides=9)
            upper.limb(short_sleeve, elbow, 0.062, 0.054, "skin", sides=9)
        else:
            upper.limb(shoulder, elbow, 0.083 if bulky else 0.074, 0.064, "jacket", sides=9)
        end = elbow.lerp(wrist, 0.43 if ragged else 0.90)
        if short:
            lower.limb(elbow, wrist, 0.056, 0.035, "skin", sides=9)
        else:
            lower.limb(elbow, end, 0.065, 0.052 if ragged else 0.046, "jacket", sides=9)
            lower.limb(end, wrist, 0.046, 0.034, "skin" if ragged else "jacket_light", sides=9)
        if style == "firefighter" and not ragged:
            lower.limb(wrist.lerp(elbow, 0.16), wrist.lerp(elbow, 0.34), 0.052, 0.055, "reflector", sides=9)
        if style in ("security", "police"):
            upper.box((elbow.lerp(shoulder, 0.74).x, -0.062, 1.257), (0.057, 0.021, 0.069), "badge")
        if ragged:
            tear(lower, (end.x, end.y - 0.052, end.z - 0.027), (0.094, 0.13))
        part.add("arm_" + side, upper)
        part.add("forearm_" + side, lower)
    return part


def make_head(zombie=False, scar=""):
    head = MeshParts()
    head.rings([(0, -0.045, 1.467, 0.046, 0.053), (0, -0.030, 1.522, 0.077, 0.079),
                (0, -0.013, 1.602, 0.093, 0.087), (0, 0.003, 1.676, 0.084, 0.080),
                (0, 0.008, 1.735, 0.049, 0.050)], "skin", 10)
    for sign in (-1, 1):
        poly_oval(head, (sign * 0.086, -0.018, 1.568), (0.019, 0.024, 0.028), "skin")
        brow = (sign * 0.039, -0.093, 1.606 + (sign * 0.004 if zombie else 0))
        poly_oval(head, brow, (0.025, 0.015, 0.019), "skin_dark" if zombie else "skin")
        poly_oval(head, (brow[0], -0.103, brow[2]), (0.014, 0.007, 0.008), "eye_light" if zombie else "eye")
    poly_oval(head, (0, -0.105, 1.565), (0.021, 0.022, 0.027), "skin_light")
    poly_oval(head, (0.004 if zombie else 0, -0.104, 1.525), (0.029, 0.009, 0.012 if zombie else 0.005), "eye")
    if scar == "cheek":
        tear(head, (0.054, -0.105, 1.556), (0.060, 0.075))
    return head


def make_hands(zombie=False):
    part = SkinnedParts()
    for sign, side in SIDES:
        wrist = Vector(LIMBS[side][2])
        palm = wrist + Vector((0, -0.010, -0.035))
        mesh = MeshParts()
        poly_oval(mesh, palm, (0.040, 0.041, 0.055), "skin")
        poly_oval(mesh, palm + Vector((-sign * 0.037, -0.013, 0.008)), (0.016, 0.029, 0.023),
                  "skin" if zombie else "skin_light")
        part.add("hand_r" if side == "r" and not zombie else "forearm_" + side, mesh)
    return part


def make_bottom(style, scar=""):
    part = SkinnedParts()
    for _, side in SIDES:
        _, _, _, hip, knee, ankle = map(Vector, LIMBS[side])
        thigh, leg = MeshParts(), MeshParts()
        shin_top = knee.lerp(hip, 0.036)
        ankle_end = ankle - Vector((0, 0.012, 0.052 if style == "gown" else 0.024))
        if style == "pants":
            thigh.limb(hip, knee, 0.099, 0.075, "pants", sides=10)
            leg.limb(shin_top, ankle_end, 0.077, 0.053, "pants", sides=10)
        elif style == "shorts":
            end = hip.lerp(knee, 0.73)
            thigh.limb(hip, end, 0.1, 0.084, "pants", sides=10)
            thigh.limb(end, knee, 0.067, 0.058, "skin", sides=9)
        else:
            thigh.limb(hip.lerp(knee, 0.40), knee, 0.074, 0.058, "skin", sides=9)
        if style != "pants":
            leg.limb(shin_top, ankle_end, 0.060, 0.037, "skin", sides=9)
        if (scar, side) in (("knee", "r"), ("shin", "l")):
            tear(leg, (ankle.x, -0.088 if scar == "knee" else -0.063, 0.437 if scar == "knee" else 0.293),
                 (0.085, 0.105))
        part.add("leg_" + side, thigh)
        part.add("shin_" + side, leg)
    if style in ("skirt", "gown"):
        waistcloth(part, 0.545 if style == "skirt" else 0.610, 0.224 if style == "skirt" else 0.234,
                   "pants" if style == "skirt" else "jacket")
    return part


def make_shoes(style):
    part = SkinnedParts()
    for _, side in SIDES:
        x = LIMBS[side][-1][0]
        shoe = MeshParts()
        upper, sole = {
            "boots": ("boot", "sole"), "sneakers": ("canvas", "white"),
            "work_shoes": ("rubber", "sole"), "slippers": ("lining", "canvas"),
        }[style]
        shoe.rings([(x, -0.057, 0.0, 0.074, 0.122), (x, -0.057, 0.042, 0.074, 0.122)], sole, 8)
        top = {"boots": 0.213, "sneakers": 0.134, "work_shoes": 0.121, "slippers": 0.073}[style]
        shoe.rings([(x, -0.057, 0.042, 0.074, 0.119), (x, -0.042, 0.075, 0.072, 0.110),
                    (x, -0.002, top, 0.060, 0.065)], upper, 8)
        if style == "sneakers":
            for i in range(3):
                shoe.box((x, -0.102 + i * 0.019, 0.101 + i * 0.010), (0.064, 0.012, 0.009), "white")
        if style == "slippers":
            shoe.box((x, -0.087, 0.076), (0.122, 0.059, 0.022), "jacket_light")
        part.add("shin_" + side, shoe)
    return part


def make_hat(style):
    crown, brim = {
        "cap": ("jacket_light", "strap"), "beanie": ("jacket_light", "strap"),
        "hard_hat": ("reflector", "badge"), "patrol": ("jacket", "rubber"),
        "fire_helmet": ("rust", "rubber"),
    }[style]
    hat = MeshParts()
    hat.rings([(0, 0.005, 1.660, 0.112, 0.114), (0, 0.011, 1.705, 0.114, 0.105),
               (0, 0.012, 1.762, 0.075, 0.079), (0, 0.015, 1.774, 0.041, 0.052)], crown, 10)
    if style == "beanie":
        hat.rings([(0, 0.004, 1.636, 0.110, 0.109), (0, 0.007, 1.674, 0.115, 0.116)], brim, 10)
    elif style == "fire_helmet":
        hat.rings([(0, 0.006, 1.650, 0.153, 0.169), (0, 0.006, 1.670, 0.152, 0.170)], brim, 10)
        hat.box((0, -0.112, 1.715), (0.071, 0.020, 0.062), "badge")
    elif style == "hard_hat":
        hat.rings([(0, -0.015, 1.654, 0.132, 0.153), (0, -0.015, 1.676, 0.133, 0.153)], brim, 10)
        hat.box((0, 0.008, 1.766), (0.042, 0.144, 0.034), crown)
    else:
        hat.rings([(0, -0.090, 1.648, 0.106, 0.107), (0, -0.090, 1.667, 0.105, 0.108)], brim, 10)
        hat.box((0, -0.108, 1.704), (0.054, 0.02, 0.033), "badge" if style == "patrol" else "paper")
    return hat


def make_rig(name, resize, zombie):
    skeleton = bpy.data.armatures.new(name + "_skeleton")
    rig = bpy.data.objects.new(name + "_rig", skeleton)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(label, head, tail, parent=None):
        add_bone(skeleton, label, resize(head), resize(tail), parent)

    bone("root", (0, 0, 0), (0, 0, 0.33))
    bone("torso", (0, 0, 0.81), (0, 0, 1.40), "root")
    bone("head", (0, 0, 1.40), (0, 0, 1.71), "torso")
    for _, side in SIDES:
        shoulder, elbow, wrist, hip, knee, ankle = LIMBS[side]
        bone("arm_" + side, shoulder, elbow, "torso")
        bone("forearm_" + side, elbow, wrist, "arm_" + side)
        bone("leg_" + side, hip, knee, "root")
        bone("shin_" + side, knee, ankle, "leg_" + side)
    if not zombie:
        palm = Vector(LIMBS["r"][2]) + Vector((0, -0.01, -0.035))
        bone("hand_r", palm, palm + GRIP_UP * 0.088, "forearm_r")
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def make_actor(name):
    zombie = name != "person"
    scar, lean, width, height = "", 0, 1.0, 1.0
    SWATCHES.clear()
    SWATCHES.update(BASE_PALETTE)
    SWATCHES.update(NEUTRALS)
    if zombie:
        top, bottom, footwear, headwear, hairstyle, width, height, skin, shirt, pants, scar, lean = ZOMBIES[name]
        SWATCHES.update(skin=skin, jacket=shirt, pants=pants)
        SWATCHES["skin_light"] = lighten(skin, 1.08)
        SWATCHES["skin_dark"] = lighten(skin, 0.75)
        SWATCHES["jacket_light"] = lighten(shirt, 1.17)

    def resize(vertex):
        x, y, z = vertex
        return (x * width, y * width, z * height)

    rig = make_rig(name, resize, zombie)
    objects = [rig]
    materials = {} if zombie else {key: material(key, color(key)) for key in SWATCHES}
    palette = material("zombie_palette", (1, 1, 1, 1), True) if zombie else None
    combined = SkinnedParts()

    def add_mesh(label, part):
        part.mesh.vertices = [resize(vertex) for vertex in part.mesh.vertices]
        obj = mesh_object(label, part.mesh, materials, palette)
        obj.parent = rig
        deform = obj.modifiers.new("Skeleton", "ARMATURE")
        deform.object = rig
        for label, indices in part.weights.items():
            group = obj.vertex_groups.new(name="b_" + label)
            for index, weight in indices:
                if weight > 0:
                    group.add([index], weight, "REPLACE")
        polish_mesh(obj, weighted=False, budget_fraction=.48)
        objects.append(obj)

    def add(label, part):
        if not zombie:
            add_mesh(label, part)
            return
        offset = len(combined.mesh.vertices)
        combined.add("root", part.mesh, 0)
        for bone, weights in part.weights.items():
            combined.weights.setdefault(bone, []).extend((offset + index, weight) for index, weight in weights)

    def rigid(label, piece, bone):
        part = SkinnedParts()
        part.add(bone, piece)
        add(label, part)

    rigid("head", make_head(zombie, scar), "head")
    add("hands", make_hands(zombie))
    for style in ((hairstyle,) if zombie and hairstyle else () if zombie else HAIR_STYLES):
        mesh = MeshParts()
        hair(mesh, style)
        rigid("hair_" + style, mesh, "head")
    for style in ((top,) if zombie else TOPS):
        add("top_" + style, make_top(style, scar))
    for style in ((bottom,) if zombie else BOTTOMS):
        add("bottom_" + style, make_bottom(style, scar))
    for style in ((footwear,) if zombie else SHOES):
        add("shoes_" + style, make_shoes(style))
    for style in ((headwear,) if zombie and headwear else () if zombie else HATS):
        rigid("hat_" + style, make_hat(style), "head")
    if zombie:
        add_mesh("outfit", combined)
    animate(rig, zombie, lean)
    return objects


def lighten(value, factor):
    return "".join(f"{min(255, round(int(value[i:i + 2], 16) * factor)):02x}" for i in (0, 2, 4))


def animate(rig, zombie, lean):
    """Store sampled loops and one-shots as named NLA strips for glTF."""
    def pose(frame, angles, lift, clip):
        for bone in rig.pose.bones:
            bone.rotation_mode = "XYZ"
            name = bone.name.removeprefix("b_")
            pitch, yaw, roll = angles.get(name, (0, 0, 0))
            # The source poses placed the right side at +X. Mirror their
            # yaw and roll to keep the same motion with anatomical sides.
            roll = -roll
            if zombie and clip != "lie":
                roll += lean if name == "torso" else -lean * 0.6 if name == "head" else 0
            bone.rotation_euler = tuple(map(math.radians, (pitch, -yaw, roll)))
            if bone.name == "b_root":
                bone.location = (0, lift, 0)
                bone.keyframe_insert(data_path="location", frame=frame)
            bone.keyframe_insert(data_path="rotation_euler", frame=frame)

    def cycle(duration, stride, arm_swing):
        keys = []
        for step, amount in enumerate((0, 1, 0, -1, 0)):
            angles = {"torso": (19 if zombie else stride / 7, 0, 0), "head": (-10 if zombie else 0, 0, 0)}
            for side, sign in (("l", -1), ("r", 1)):
                phase = sign * amount
                angles["leg_" + side] = (stride * phase, 0, 0)
                angles["shin_" + side] = (max(0, -phase) * stride * 0.86, 0, 0)
                angles["arm_" + side] = ((-37 if zombie else 0) - arm_swing * phase, 0, 0)
                angles["forearm_" + side] = ((-15 if zombie else -8) - max(0, -phase) * arm_swing / 2, 0, 0)
            keys.append((round(step * duration / 4), angles, 0.035 if step % 2 == 0 else 0.0))
        return keys

    base = {"torso": (24, 0, 0), "head": (-10, 0, 0), "arm_r": (-29, 0, -7), "forearm_r": (-20, 0, 0)} if zombie else {}
    breathe = dict(base, torso=(26 if zombie else 2, 0, 0))
    clips = {"idle": [(0, base, 0), (24, breathe, 0.005), (48, base, 0)],
             "walk": cycle(32 if zombie else 24, 21 if zombie else 30, 15 if zombie else 29),
             "lie": [(0, {"root": (-90, 0, 0), "arm_l": (0, 0, 9), "arm_r": (0, 0, -9)}, 0.14),
                     (1, {"root": (-90, 0, 0), "arm_l": (0, 0, 9), "arm_r": (0, 0, -9)}, 0.14)]}
    if zombie:
        clips["attack"] = [(0, base, 0), (4, {"torso": (-9, 0, 0), "arm_l": (-48, 0, 8), "arm_r": (-52, 0, -8)}, 0),
                           (9, {"torso": (36, 0, 0), "arm_l": (-85, 0, 0), "arm_r": (-94, 0, 0)}, 0),
                           (16, base, 0)]
    else:
        clips["run"] = cycle(16, 54, 46)
        clips["swing"] = [(0, {}, 0), (4, {"torso": (0, -35, 0), "arm_r": (-56, 24, -45), "forearm_r": (-70, 0, 0)}, 0),
                          (8, {"torso": (12, 42, 0), "arm_r": (-82, -22, 25), "forearm_r": (-12, 0, 0)}, 0),
                          (14, {}, 0)]
        clips["prone"] = [(frame, {"root": (90, 0, 0), "arm_l": (-85, 0, 17), "arm_r": (-85, 0, -17),
                                   "forearm_l": (-30, 0, 0), "forearm_r": (-30, 0, 0)}, 0.14) for frame in (0, 1)]

    data = rig.animation_data_create()
    for name, keys in clips.items():
        action = bpy.data.actions.new(name)
        data.action = action
        for frame, angles, lift in keys:
            pose(frame, angles, lift, name)
        data.action = None
        track = data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action)
        track.mute = True
    for bone in rig.pose.bones:
        bone.rotation_euler = (0, 0, 0)
        bone.location = (0, 0, 0)


def export_asset(name, objects, directory, animated=False):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")),
                                       export_format="GLB", use_selection=True,
                                       export_texcoords=False, export_animations=animated,
                                       export_animation_mode="NLA_TRACKS", export_frame_range=False)
    if result != {"FINISHED"}:
        raise RuntimeError(f"Export failed for {name}: {result}")
    # The next export must have a fresh Action namespace (idle, walk, lie).
    for obj in objects:
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)


def import_asset(directory, name):
    old = set(bpy.context.scene.objects)
    if bpy.ops.import_scene.gltf(filepath=str(directory / (name + ".glb"))) != {"FINISHED"}:
        raise RuntimeError(f"Could not reimport {name}")
    return [obj for obj in bpy.context.scene.objects if obj not in old]


def studio(focus, direction, width):
    previous = bpy.context.scene
    scene = bpy.data.scenes.new("LAST HAVEN Style A actors")
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(previous)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    scene.unit_settings.system = "METRIC"
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.fps = FPS
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Ambient")
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.34, 0.41, 0.48, 1)
    background.inputs["Strength"].default_value = 0.28
    collection = scene.collection
    camera = bpy.data.objects.new("Overview camera", bpy.data.cameras.new("Overview camera"))
    collection.objects.link(camera)
    camera.location = Vector(focus) + Vector(direction).normalized() * 20
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = width
    point_at(camera, focus)
    scene.camera = camera
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy, sun.angle, sun.color = 2.45, math.radians(15), (1.0, 0.89, 0.75)
    light = bpy.data.objects.new("Sun", sun)
    collection.objects.link(light)
    light.location = KEY_DIRECTION * 12
    point_at(light, (0, 0, 0))
    area_light(collection, "Sky fill", (3.5, -3.8, 6), 650, 7, (0.77, 0.86, 1), (0, 0, 0.7))
    area_light(collection, "Rim bounce", (1, 6, 5.4), 480, 6, (0.84, 0.93, 1), (0, 0, 1))
    backdrop = MeshParts()
    backdrop.box((0, 0, -0.34), (100, 100, 0.22), "backdrop")
    mesh_object("studio_floor", backdrop, {"backdrop": material("backdrop", color("backdrop"))})
    return scene


def preview_actor(directory, name, x, yaw, clip="idle", frame=0, look=None):
    objects = import_asset(directory, name)
    rig = next(obj for obj in objects if obj.type == "ARMATURE")
    rig.location = (x, 0, 0)
    rig.rotation_euler.z = math.radians(yaw)
    if look:
        top, bottom, shoes, hat, style, shirt, trousers, skin, hair_tone, width, height = look
        rig.scale = (width, width, height)
        visible = {"head", "hands", "top_" + top, "bottom_" + bottom, "shoes_" + shoes,
                   "hat_" + hat, "hair_" + style}
        tints = {"jacket": shirt, "jacket_light": lighten(shirt, 1.17), "pants": trousers,
                 "skin": skin, "skin_light": lighten(skin, 1.08), "hair": hair_tone}
        for obj in objects:
            if obj.type != "MESH":
                continue
            obj.hide_render = obj.name.split(".")[0] not in visible
            if obj.hide_render:
                continue
            for slot in obj.material_slots:
                key = slot.material.name.split(".")[0]
                if key in tints:
                    slot.material = material(key, hex_color(tints[key]))
    data = rig.animation_data
    track = next(track for track in data.nla_tracks if track.name == clip)
    strip = track.strips[0]
    data.use_nla = False
    data.action, data.action_slot = strip.action, strip.action_slot
    bpy.context.scene.frame_set(frame)
    sampled = [(bone, bone.matrix_basis.copy()) for bone in rig.pose.bones]
    data.action = None
    for bone, pose in sampled:
        bone.matrix_basis = pose
    bpy.context.view_layer.update()
    return rig


def preview_grip(rig, representative):
    meshes = import_asset(Path("assets/models/style_a").resolve(), representative)
    obj = next(obj for obj in meshes if obj.type == "MESH")
    grip_z = {"item_bat": 0.045, "item_blade": 0.025, "item_axe": 0.035, "item_pipe": 0.038}[representative]
    x_min = min(vertex.co.x for vertex in obj.data.vertices)
    # Match the Godot representative transform (+X to +Y, centered grip root).
    for vertex in obj.data.vertices:
        x, y, z = vertex.co
        vertex.co = GRIP_AXES @ Vector((grip_z - z, x - x_min - GRIP_INSET, -y))
    hand = rig.pose.bones["b_hand_r"]
    obj.matrix_world = rig.matrix_world @ hand.matrix @ hand.bone.matrix_local.inverted()
    # Put the vertices in the hand's rest pivot before deforming into the sampled pose.
    for vertex in obj.data.vertices:
        vertex.co += hand.bone.head_local


def preview_text(scene, value, x, y, size, ink, align="LEFT"):
    font = bpy.data.curves.new(value, "FONT")
    font.body, font.size, font.align_x = value, size, align
    obj = bpy.data.objects.new(value, font)
    scene.collection.objects.link(obj)
    obj.parent = scene.camera
    obj.location = (x, y, -6.0)
    font.materials.append(ink)


def render_line(directory, renders, name, heading, rows, separation, frustum):
    scene = studio((0, 0, 0.92), (0.0, -1, 0.32), frustum)
    ink = bpy.data.materials.new("Caption ink")
    ink.use_nodes = True
    node = ink.node_tree.nodes.new("ShaderNodeEmission")
    node.inputs["Color"].default_value = (0.045, 0.066, 0.058, 1.0)
    ink.node_tree.links.new(node.outputs[0], ink.node_tree.nodes.get("Material Output").inputs["Surface"])
    floor = MeshParts()
    floor.box((0, 0, -0.118), (frustum - 0.42, 1.63, 0.236), "stone")
    mesh_object("display_plinth", floor, {"stone": material("stone", color("stone"))})
    height = frustum * HEIGHT / WIDTH
    preview_text(scene, heading, -frustum * 0.455, height * 0.395, frustum * 0.044, ink)
    for index, (asset, label, yaw, clip, frame, look, weapon) in enumerate(rows):
        x = (index - (len(rows) - 1) * 0.5) * separation
        rig = preview_actor(directory, asset, x, yaw, clip, frame, look)
        if weapon:
            preview_grip(rig, weapon)
        preview_text(scene, label, x, -height * 0.36, frustum * 0.022, ink, "CENTER")
    scene.render.filepath = str(renders / name)
    bpy.ops.render.render(write_still=True)


def render_lineups(directory, renders):
    renders.mkdir(parents=True, exist_ok=True)
    (renders / ".gdignore").touch()
    zombie_names = ("Workwear", "Office suit", "Ward patient", "Patrol officer",
                    "Firefighter", "School uniform", "Courier")
    zombie_poses = ((-13, "walk", 5), (7, "idle", 22), (-18, "walk", 23), (17, "attack", 7),
                    (-14, "idle", 6), (5, "walk", 22), (13, "idle", 16))
    render_line(directory, renders, RENDERS[0], "Infected", [
        (asset, label, *pose, None, None)
        for asset, label, pose in zip(ZOMBIES, zombie_names, zombie_poses)
    ], 0.95, 7.45)
    people = (
        ("Jacket", -13, "idle", 0, ("jacket", "pants", "boots", "", "short",
                                  "b77a43", "535e66", "ca9273", "44392e", 1.04, 1.02)),
        ("T-shirt", 8, "walk", 3, ("tee", "shorts", "sneakers", "cap", "buzz",
                                  "a35f53", "737b5e", "946344", "44392e", 0.92, 1.0)),
        ("Hoodie", -24, "idle", 16, ("hoodie", "skirt", "sneakers", "", "bob",
                                    "758055", "545c72", "e1ad90", "613d31", 0.93, 0.96)),
        ("Vest", 16, "walk", 16, ("vest", "pants", "boots", "beanie", "bald",
                                 "76678a", "626862", "956f5b", "44392e", 1.12, 1.05)),
        ("Nurse", -5, "idle", 11, ("scrubs", "pants", "work_shoes", "", "ponytail",
                                  "4c8c81", "4a5872", "e0aa91", "392924", 0.93, 1.0)),
        ("Mechanic", 14, "idle", 17, ("coveralls", "pants", "boots", "", "short",
                                     "576d7d", "525e64", "bd8967", "362c26", 1.09, 1.06)),
        ("Gardener", -22, "walk", 8, ("apron", "shorts", "boots", "", "bun",
                                     "858457", "6b554b", "a97158", "392924", 0.96, 0.97)),
    )
    render_line(directory, renders, RENDERS[1], "Survivors", [
        ("person", *row, None) for row in people
    ], 0.95, 7.45)
    weapons = (("Bat", "item_bat", 3, -32), ("Blade", "item_blade", 6, 13),
               ("Axe", "item_axe", 5, -16), ("Pipe", "item_pipe", 8, -30))
    render_line(directory, renders, RENDERS[2], "Right-hand grips", [
        ("person", label, yaw, "swing", frame, people[index][-1], model)
        for index, (label, model, frame, yaw) in enumerate(weapons)
    ], 1.5, 6.85)


def export_actors(directory):
    directory.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.render.fps = FPS
    for name in ("person", *ZOMBIES):
        export_asset(name, make_actor(name), directory, animated=True)


def verify(directory, renders):
    import json
    import struct

    for name in ("person", *ZOMBIES):
        path = directory / (name + ".glb")
        data = path.read_bytes()
        length, kind = struct.unpack_from("<II", data, 12)
        assert data[:4] == b"glTF" and kind == 0x4E4F534A, name
        gltf = json.loads(data[20:20 + length])
        assert not gltf.get("images"), name
        objects = import_asset(directory, name)
        meshes = [obj for obj in objects if obj.type == "MESH" and
                  any(mod.type == "ARMATURE" for mod in obj.modifiers)]
        rig, = [obj for obj in objects if obj.type == "ARMATURE"]
        bones = rig.data.bones
        clips = {track.name for track in rig.animation_data.nla_tracks}
        assert clips == ({"idle", "walk", "run", "swing", "lie", "prone"} if name == "person"
                         else {"idle", "walk", "attack", "lie"}), (name, clips)
        expected = {"head", "hands", *("hair_" + key for key in HAIR_STYLES),
                    *("top_" + key for key in TOPS), *("bottom_" + key for key in BOTTOMS),
                    *("shoes_" + key for key in SHOES), *("hat_" + key for key in HATS)} if name == "person" else {"outfit"}
        actual = {obj.name.split(".")[0] for obj in meshes}
        assert actual == expected, (name, actual - expected, expected - actual)
        assert len(bones) == (12 if name == "person" else 11), name
        if name == "person":
            assert bones["b_hand_r"].parent.name == "b_forearm_r" and bones["b_hand_r"].head_local.x < 0, name
        else:
            assert len(meshes[0].data.materials) == 1 and meshes[0].data.color_attributes, name
        points = [obj.matrix_world @ vertex.co for obj in meshes for vertex in obj.data.vertices]
        low = tuple(min(point[axis] for point in points) for axis in range(3))
        size = tuple(max(point[axis] for point in points) - low[axis] for axis in range(3))
        assert abs(low[2]) < 0.002 and 1.55 < size[2] < 1.93, (name, low, size)
        print(f"VERIFIED {path.name}: {' x '.join(f'{d:.3f}' for d in size)} m, "
              f"{len(meshes)} meshes, {len(bones)} bones, {', '.join(sorted(clips))}", flush=True)
        for obj in objects:
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    for name in RENDERS:
        with (renders / name).open("rb") as stream:
            header = stream.read(24)
        assert header[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack_from(">II", header, 16) == (WIDTH, HEIGHT), name
        print(f"VERIFIED {name}: {WIDTH} x {HEIGHT} px", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path("assets/models/style_a/actors"))
    parser.add_argument("--renders", type=Path, default=Path("art/samples/assets_style_a_actors"))
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--models-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    directory, renders = args.out.resolve(), args.renders.resolve()
    if not args.verify_only:
        export_actors(directory)
        if args.models_only:
            return
        render_lineups(directory, renders)
    # Start fresh so render objects cannot change imported names or bounds.
    previous = bpy.context.scene
    bpy.context.window.scene = bpy.data.scenes.new("Actor verification")
    bpy.data.scenes.remove(previous)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    verify(directory, renders)


if __name__ == "__main__":
    main()
