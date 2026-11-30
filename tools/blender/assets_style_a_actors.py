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
from assets_style_a import ROUGHNESS, aged_color  # noqa: E402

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
    "hair": "503b30",
    "hair_ridge": "624b3d",
    "brow": "62483a",
    "eyelid": "9c6659",
    "sclera": "d5cfc2",
    "iris": "53423a",
    "lip_upper": "a6665c",
    "lip_lower": "b9796d",
    "eye": "514644",
    "eye_light": "b8bdab",
}
SWATCHES = BASE_PALETTE.copy()


class MeshParts:
    """Collect mesh faces, their palette keys and their shading mode."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.material_keys = []
        self.smooth = []

    def add(self, vertices, faces, material, smooth=False):
        offset = len(self.vertices)
        self.vertices.extend(Vector(vertex) for vertex in vertices)
        self.faces.extend(tuple(offset + index for index in face) for face in faces)
        self.material_keys.extend([material] * len(faces))
        self.smooth.extend([smooth] * len(faces))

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
        self.add(points, faces, material, True)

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
        self.add([Vector(center) + Vector(vertex) for vertex in vertices], faces, material, True)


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


def mesh_object(name, parts, materials, palette=None, cloth_wear=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()
    for polygon, smooth in zip(mesh.polygons, parts.smooth):
        polygon.use_smooth = smooth
    if palette is not None:
        # One surface lets every static model draw in a single MultiMesh pass.
        mesh.materials.append(palette)
        corners = mesh.color_attributes.new(name="Palette", type="BYTE_COLOR", domain="CORNER")
        for polygon, key in zip(mesh.polygons, parts.material_keys):
            swatch = color(key)
            for index in polygon.loop_indices:
                corners.data[index].color = swatch
    else:
        surface_keys = ["hair" if key == "hair_ridge" else key for key in parts.material_keys]
        keys = list(dict.fromkeys(surface_keys))
        index_of = {key: index for index, key in enumerate(keys)}
        for key in keys:
            mesh.materials.append(materials[key])
        for polygon, key in zip(mesh.polygons, surface_keys):
            polygon.material_index = index_of[key]
        if cloth_wear and any(key in ("jacket", "jacket_light", "pants", "hair") for key in keys):
            corners = mesh.color_attributes.new(name="FabricWear", type="BYTE_COLOR", domain="CORNER")
            for polygon, key in zip(mesh.polygons, parts.material_keys):
                worn = key in ("jacket", "jacket_light", "pants")
                for index in polygon.loop_indices:
                    v = mesh.vertices[mesh.loops[index].vertex_index].co
                    fade = .62 + .11 * math.sin(v.z * 9 + v.x * 6) if worn else 1.0
                    if key == "hair":
                        angle = math.atan2(v.y - .015, v.x)
                        fade = .74 + .16 * math.cos(7 * angle + 18 * (v.z - 1.60))
                    corners.data[index].color = (fade, fade, fade, 1.0)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


HAIR_STYLES = ("short", "buzz", "bob", "medium", "long", "ponytail", "bun", "curly")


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
               "87948a", "556c82", "536477", "neck", 4),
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
    "reflector": "e0ca65", "wound": "5d3838", "clotted": "392c2b", "glove": "434341",
    "lining": "c9c2ad", "rust": "8b4941", "white": "e5e2d5", "uniform_trim": "637080",
}

# Actor faces -Y in Blender and +Z after glTF conversion. Right is -X.
SIDES = ((1, "l"), (-1, "r"))
LIMBS = {
    side: ((sign * .178, .012, 1.365), (sign * .234, .009, 1.095), (sign * .250, -.026, .858),
           (sign * .093, .014, .903), (sign * .100, -.030, .501), (sign * .106, .018, .109))
    for sign, side in SIDES
}
GRIP_UP = Vector((0, -1, 0.26)).normalized()
GRIP_X = Vector((1, 0, 0))
# Blender representation of the item's Godot X/Y/Z axes.
GRIP_AXES = Matrix((GRIP_X, GRIP_UP, GRIP_X.cross(GRIP_UP))).transposed()
GRIP_INSET = 0.085
PALM_OFFSET = Vector((0, -.010, -.052))



class SkinnedParts:
    def __init__(self):
        self.mesh = MeshParts()
        self.weights = {}
        self.sections = []

    def add(self, bone, piece, weight=1.0, slot=""):
        offset = len(self.mesh.vertices)
        self.sections.append((slot or bone, offset, piece))
        self.mesh.vertices.extend(piece.vertices)
        self.mesh.faces.extend(tuple(offset + index for index in face) for face in piece.faces)
        self.mesh.material_keys.extend(piece.material_keys)
        self.mesh.smooth.extend(piece.smooth)
        if weight:
            self.weights.setdefault(bone, []).extend((offset + i, weight) for i in range(len(piece.vertices)))
        else:
            self.weights.setdefault(bone, [])

    def merge(self, part):
        offset = len(self.mesh.vertices)
        self.add("root", part.mesh, 0)
        for bone, weights in part.weights.items():
            self.weights.setdefault(bone, []).extend((offset + i, w) for i, w in weights)

    def chunks(self):
        """Keep the legacy GLB's arm, torso and leg node paths."""
        for slot, first, mesh in self.sections:
            part = SkinnedParts()
            part.mesh = mesh
            for bone, weights in self.weights.items():
                part.weights[bone] = [(i - first, w) for i, w in weights
                                      if first <= i < first + len(mesh.vertices)]
            yield slot, part


def waistcloth(part, lower, flare, material, zombie):
    """Blend the skirt/gown hem between both legs."""
    cloth = MeshParts()
    cloth.rings([(0, -.013, lower, flare, .166),
                 (0, -.015, lower + .034, flare * .985, .172),
                 (0, -.015, .68, .216, .173),
                 (0, -.010, .73, .211, .156),
                 (0, .002, .78, .191, .128),
                 (0, .011, .83, .176, .109),
                 (0, .015, .90, .164, .103)], material, 12)
    if zombie:
        for i in range(12):
            cloth.vertices[i].z += .020 * math.sin(i * 2.7)
        for i in (7, 8, 9):
            cloth.material_keys[2 + i] = "wound" if i != 8 else "clotted"
    offset = len(part.mesh.vertices)
    part.add("root", cloth, 0.0)
    for index, vertex in enumerate(cloth.vertices, offset):
        influence = min(1.0, max(0.0, (.87 - vertex.z) / .146))
        blend = min(1.0, abs(vertex.x) / .08)
        side = "l" if vertex.x > 0.0 else "r"
        other = "r" if side == "l" else "l"
        part.weights.setdefault("leg_" + side, []).append((index, influence * (0.5 + blend * 0.5)))
        part.weights.setdefault("leg_" + other, []).append((index, influence * (0.5 - blend * 0.5)))
        part.weights["root"].append((index, 1.0 - influence))



def tube(part, start, joint, end, profiles, sides, joints, damage=False, tuck=0.0):
    """Loft a limb across its joint and blend the two adjacent bones."""
    start, end = Vector(start), Vector(end)
    axis = end - start
    rotation = axis.to_track_quat("Z", "Y")
    joint_t = (joint - start).length / axis.length
    bend = joint - start.lerp(end, joint_t)
    mesh = MeshParts()
    rings = []
    for row, (t, width, depth, key) in enumerate(profiles):
        ring = []
        bend_factor = max(0, min(t / joint_t, (1 - t) / (1 - joint_t)))
        centre = start + bend * bend_factor
        centre.x -= tuck * max(0, min(1, (.14 - t) / .25))
        for i in range(sides):
            a = math.tau * i / sides
            fold = 1 + .028 * math.cos(a * 3 + row * 1.7)
            rip = .027 * math.sin(i * 2.6) if damage and abs(t - .72) < .06 else 0
            ring.append(centre + rotation @ Vector((width * math.cos(a) * fold,
                                                     depth * math.sin(a) * fold,
                                                     axis.length * (t + rip))))
        rings.append(ring)
    cap_between(mesh, rings, profiles[0][3])
    mesh.material_keys[1] = profiles[-1][3]
    for row, (t, _, _, key) in enumerate(profiles[:-1]):
        for i in range(sides):
            stained = damage and i in (1, 2, 3, 4) and abs(t - .69) < .15
            mesh.material_keys[2 + row * sides + i] = (
                ("clotted" if i in (2, 3) else "wound") if stained else key)
    first = len(part.mesh.vertices)
    part.add(joints[0][1], mesh, 0, slot=joints[1][1])
    for row, (t, _, _, _) in enumerate(profiles):
        for (lo, left), (hi, right) in zip(joints, joints[1:]):
            if t <= hi:
                f = min(1, max(0, (t - lo) / (hi - lo)))
                blend = {left: 1.0} if left == right else {left: 1 - f, right: f}
                break
        else:
            blend = {joints[-1][1]: 1.0}
        for bone, weight in blend.items():
            part.weights.setdefault(bone, []).extend(
                (first + row * sides + i, weight) for i in range(sides))


def make_top(style, scar="", zombie=False):
    part, body = SkinnedParts(), MeshParts()
    hem = .826 if style in ("gown", "firefighter", "coveralls", "apron") else .883
    bulky = style in ("hoodie", "vest", "firefighter", "workwear", "police", "security")
    profile = [
        (hem, .018, .179, .101), (hem + .024, .018, .183, .104),
        (1.005, .017, .158, .094), (1.046, .014, .149, .102),
        (1.084, .013, .152, .109), (1.118, .012, .164, .104),
        (1.155, .012, .174, .113), (1.217, .012, .183, .119),
        (1.274, .012, .192, .128), (1.325, .013, .208 if bulky else .193, .117),
        (1.35, .014, .199 if bulky else .183, .102),
        (1.371 if zombie else 1.387, .011, .151, .092),
        (1.411, .009, .099, .081), (1.428, .009, .072, .063),
    ]
    sides = 20
    rings = []
    for row, (z, cy, rx, ry) in enumerate(profile):
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            fold = 1 + .024 * math.cos(a * 6 + row * 1.5)
            rip = .009 + .022 * math.cos(i * 2.5) if zombie and row == 0 else 0
            ring.append((rx * math.cos(a) * fold, cy + ry * math.sin(a) * fold, z + rip))
        rings.append(ring)
    cap_between(body, rings, "jacket")
    if zombie:
        for row, indices in ((0, (13, 14, 15)), (1, (14, 15)), (2, (14,))):
            for i in indices:
                body.material_keys[2 + row * sides + i] = "clotted" if i == indices[0] else "wound"

    neck = MeshParts()
    neck.rings([(0, .010, 1.381, .065, .062), (0, .008, 1.423, .053, .053),
                (0, .004, 1.468, .045, .047), (0, -.002, 1.514, .046, .055)], "skin", 14)
    if scar == "neck":
        neck.material_keys[2 + 14 + 9] = "wound"
        neck.material_keys[2 + 14 + 10] = "clotted"
    neck_start = len(part.mesh.vertices)
    part.add("torso", neck, 0)
    for i, v in enumerate(neck.vertices, neck_start):
        blend = min(1, max(0, (v.z - 1.417) / .080))
        part.weights.setdefault("head", []).append((i, blend))
        part.weights["torso"].append((i, 1 - blend))

    def panel(outline, key, raised=.009):
        def project(x, z):
            cy, rx, ry = section(profile, z)
            return x, cy - ry * math.sqrt(max(.12, 1 - (x / rx) ** 2)) - raised, z
        points = [project(x, z) for x, z in outline]
        points.append(project(sum(x for x, z in outline) / len(outline),
                              sum(z for x, z in outline) / len(outline)))
        c = len(outline)
        polygon_normal = sum(x * outline[i - 1][1] - z * outline[i - 1][0]
                             for i, (x, z) in enumerate(outline))
        faces = [(c, i, (i + 1) % c) for i in range(c)]
        body.add(points, faces if polygon_normal < 0 else [face[::-1] for face in faces], key, True)

    def patch(x, z, width, height, key, raised=.009):
        w, h = width / 2, height / 2
        b = min(w, h) * .32
        panel([(x-w, z-h+b), (x-w+b, z-h), (x+w-b, z-h), (x+w, z-h+b),
               (x+w, z+h-b), (x+w-b, z+h), (x-w+b, z+h), (x-w, z+h-b)], key, raised)

    def stripe(z0, z1, x0, x1, width, material, raised=.012):
        sections = [z0, *(z for z, *_ in profile if z0 < z < z1), z1]
        for bottom, top in zip(sections, sections[1:]):
            a = x0 + (x1 - x0) * (bottom - z0) / (z1 - z0)
            b = x0 + (x1 - x0) * (top - z0) / (z1 - z0)
            panel([(a-width, bottom), (a+width, bottom),
                   (b+width, top), (b-width, top)], material, raised)

    formal = style in ("suit", "uniform")
    v_neck = formal or style == "scrubs"
    if v_neck:
        panel([(-.066, 1.402), (0, 1.275), (.066, 1.402), (.040, 1.420), (-.040, 1.420)],
              "white" if formal else "skin", .013)
    else:
        for side in (-1, 1):
            panel([(side*x, z) for x, z in ((0, 1.378), (.033, 1.388), (.054, 1.412),
                                             (.042, 1.417), (.027, 1.401), (0, 1.395))],
                  "jacket_light", .010)
    if style not in ("tee", "gown"):
        for side in (-1, 1):
            panel([(side*x, z) for x, z in ((.049, 1.419), (.107, 1.377), (.081, 1.349),
                                             (.097, 1.322), (.026, 1.257 if formal else 1.345))],
                  "lining" if style == "uniform" else "jacket_light", .018)
    if formal:
        stripe(1.273, 1.397, 0, 0, .011, "rust", .028)
        panel([(-.012, 1.274), (0, 1.245), (.012, 1.274), (0, 1.282)], "rust", .028)
    if style in ("jacket", "hoodie", "vest", "coveralls", "firefighter", "delivery", "workwear"):
        stripe(.921, 1.372, 0, 0, .005, "strap")
    if style == "hoodie":
        body.oval((0, .070, 1.379), (.123, .107, .073), "jacket_light", 14)
        for sign in (-1, 1):
            panel([(sign*x, z) for x, z in ((.043, 1.38), (.042, 1.328), (.051, 1.266),
                                             (.057, 1.267), (.051, 1.327), (.049, 1.38))], "canvas")
        patch(0, 1.018, .204, .078, "jacket_light", .013)
    if style in ("jacket", "workwear", "vest", "police", "security", "firefighter", "coveralls", "suit"):
        height = 1.059 if style in ("jacket", "suit", "firefighter", "vest") else 1.213
        for sign in (-1, 1):
            patch(sign * .095, height, .09, .080, "jacket_light", .011)
            patch(sign * .095, height + .033, .093, .017, "jacket", .018)
    if style in ("vest", "police", "security", "coveralls"):
        patch(0, .966, .282, .035, "strap", .012)
    if style in ("workwear", "firefighter", "delivery"):
        patch(0, .926, .331, .025, "reflector", .014)
        for sign in (-1, 1):
            stripe(.930, 1.351, sign * .134, sign * .123, .010, "reflector")
    if style in ("police", "security", "scrubs", "delivery", "coveralls"):
        patch(.087, 1.282, .053, .031, "lining" if style in ("scrubs", "coveralls") else "badge", .011)
    if style in ("police", "security"):
        for sign in (-1, 1):
            panel([(sign * x, z) for x, z in ((.094, 1.361), (.157, 1.343),
                                              (.174, 1.351), (.109, 1.374))], "uniform_trim", .014)
    if style == "scrubs":
        patch(-.086, 1.187, .082, .073, "jacket_light")
        patch(-.086, 1.194, .032, .008, "white", .014)
        patch(-.086, 1.194, .008, .033, "white", .014)
    if style == "gown":
        for i in range(4):
            patch(-.055 + (i % 2) * .110, 1.261 - i * .082, .015, .016, "jacket_light")
        body.box((0, .105, 1.211), (.129, .023, .015), "lining")
    if style == "apron":
        panel([(-.124, .868), (.124, .868), (.104, 1.276), (-.104, 1.276)], "jacket_light", .014)
        patch(0, .971, .175, .082, "jacket", .019)
    if scar == "ribs":
        panel([(.03, 1.137), (.091, 1.127), (.091, 1.072), (.128, 1.033),
               (.060, 1.048), (.039, 1.013)], "clotted", .015)
    part.add("torso", body)

    short = style in ("tee", "scrubs", "gown", "delivery", "vest", "apron")
    for sign, side in SIDES:
        shoulder, elbow, wrist = map(Vector, LIMBS[side][:3])
        if zombie:
            shoulder.z -= .016 if sign > 0 else .031
        elbow_t = (elbow - shoulder).length / (wrist - shoulder).length
        ragged = (scar, side) in (("forearm", "r"), ("sleeve", "l"))
        thin = .82 if zombie else 1.0
        upper_key = "skin" if short else "jacket"
        lower_key = "skin" if short or ragged else "jacket"
        profiles = [(t, w*thin, d*thin, mat) for t, w, d, mat in (
            (-.116, .026, .037, "jacket"), (-.052, .053, .054, "jacket"),
            (.019, .066, .069, "jacket"), (.123, .067, .065, "jacket"),
            (.221, .063, .057, "jacket"), (.256, .062, .056, "jacket_light" if short else "jacket"),
            (.283, .053 if short else .061, .050, upper_key), (.376, .048 if short else .056, .043, upper_key),
            (elbow_t - .052, .044 if short else .051, .040, upper_key),
            (elbow_t + .032, .043 if short else .049, .040, upper_key),
            (.642, .047 if short else .053, .043, upper_key), (.714, .044 if short else .050, .039, lower_key),
            (.775, .040 if short or ragged else .046, .038,
             "reflector" if style == "firefighter" and not ragged else lower_key),
            (.853, .035 if short or ragged else .041, .033, lower_key),
            (.927, .028 if short or ragged else .037, .030,
             lower_key if short or ragged else "jacket_light"),
            (.984, .026, .024, "skin"), (1.026, .022, .021, "skin"),
        )]
        arm, forearm = "arm_" + side, "forearm_" + side
        tube(part, shoulder, elbow, wrist, profiles, 12,
             [(-.116, "torso"), (.101, arm), (elbow_t - .085, arm), (elbow_t + .095, forearm)],
             ragged, tuck=sign * .067)
        if style in ("security", "police"):
            badge = MeshParts()
            badge.box((sign*.204, -.057, 1.291), (.044, .014, .046), "badge")
            part.add(arm, badge)
    return part


def cap_between(mesh, rings, material, smooth=True):
    """Join arbitrary closed sections with outward-facing normals."""
    sides = len(rings[0])
    top = (len(rings) - 1) * sides
    faces = [tuple(reversed(range(sides))), tuple(range(top, top + sides))]
    for row in range(len(rings) - 1):
        for side in range(sides):
            a = row * sides + side
            b = row * sides + (side + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    mesh.add([vertex for ring in rings for vertex in ring], faces, material, smooth)


# Height, half-width, depth centre, front depth and rear depth of the skull.
HEAD_PROFILE = (
    (1.486, .030, -.026, .032, .035), (1.500, .048, -.015, .056, .054),
    (1.515, .060, -.008, .068, .065), (1.531, .069, -.001, .073, .077),
    (1.548, .073, .005, .079, .084), (1.563, .077, .008, .082, .087),
    (1.575, .081, .010, .086, .089), (1.587, .082, .011, .086, .090),
    (1.598, .082, .011, .085, .091), (1.608, .080, .011, .086, .092),
    (1.619, .079, .010, .089, .093), (1.633, .079, .011, .090, .094),
    (1.654, .079, .012, .087, .095), (1.678, .075, .014, .082, .094),
    (1.700, .066, .016, .073, .085), (1.720, .049, .019, .055, .064),
    (1.733, .020, .021, .025, .032), (1.736, .006, .021, .008, .009),
)


def section(profile, z):
    lower = profile[0]
    for upper in profile[1:]:
        if z <= upper[0]:
            fraction = max(0, (z - lower[0]) / (upper[0] - lower[0]))
            return tuple(a + (b - a) * fraction for a, b in zip(lower[1:], upper[1:]))
        lower = upper
    return profile[-1][1:]


def facial_depth(x, z, zombie):
    ax = abs(x)
    def relief(cx, cz, width, height):
        return math.exp(-((ax - cx) / width) ** 2 - ((z - cz) / height) ** 2)

    # Nose bridge, tip and wings are continuous with the cheeks.
    depth = (.022 * relief(0, 1.592, .016, .033)
             + .025 * relief(0, 1.570, .016, .012)
             + .012 * relief(.019, 1.566, .009, .008))
    depth += (.008 * relief(.047, 1.620, .031, .011)
              - (.016 if zombie else .011) * relief(.038, 1.602, .024, .012)
              + .009 * relief(.050, 1.579, .026, .014)
              + .007 * relief(.014, 1.541, .028, .011)
              + .007 * relief(.015, 1.513, .033, .010))
    if zombie:
        depth -= .010 * relief(.056, 1.547, .023, .017)
    return depth


def face_y(x, z, zombie):
    rx, cy, front, _ = section(HEAD_PROFILE, z)
    weight = math.sqrt(max(0, 1 - (x / rx) ** 2))
    return cy - front * weight - facial_depth(x, z, zombie) * weight


def face_patch(mesh, outline, material, zombie, offset=.0015):
    points = [(x, face_y(x, z, zombie) - offset, z) for x, z in outline]
    x = sum(point[0] for point in points) / len(points)
    z = sum(point[2] for point in points) / len(points)
    points.append((x, face_y(x, z, zombie) - offset, z))
    centre = len(points) - 1
    mesh.add(points, [(centre, i, (i + 1) % centre) for i in range(centre)], material, True)


def make_head(zombie=False, scar=""):
    head = MeshParts()
    rings = []
    sides = 36
    for z, rx, cy, front, rear in HEAD_PROFILE:
        ring = []
        for index in range(sides):
            angle = math.tau * index / sides
            x = rx * math.cos(angle)
            forward = math.sin(angle)
            y = face_y(x, z, zombie) if forward < 0 else cy + rear * forward
            ring.append((x, y, z))
        rings.append(ring)
    cap_between(head, rings, "skin")

    for sign in (-1, 1):
        # The recessed concha is formed by the ear's inner section.
        ear = MeshParts()
        for radius, distance in ((1.0, .073), (.86, .091), (.59, .095), (.43, .083)):
            ear.vertices.extend(Vector((sign * distance, .000 + .020 * radius * math.cos(a),
                                        1.588 + .031 * radius * math.sin(a)
                                        + .006 * radius * math.cos(a)))
                                for a in (math.tau * i / 10 for i in range(10)))
        ear.faces = [
            (row * 10 + i, row * 10 + (i + 1) % 10,
             (row + 1) * 10 + (i + 1) % 10, (row + 1) * 10 + i)
            for row in range(3) for i in range(10)
        ] + [tuple(range(30, 40))]
        if sign < 0:
            ear.faces = [face[::-1] for face in ear.faces]
        head.add(ear.vertices, ear.faces, "skin", True)

        def eye_patch(outline, key, offset):
            points = [(sign * (.038 + x), 1.601 + z) for x, z in outline]
            face_patch(head, points if sign > 0 else points[::-1], key, zombie, offset)

        if zombie:
            eye = [(sign * (.037 + x), 1.601 + z * .68 + sign * .002)
                   for x, z in ((-.016, -.001), (-.009, -.0045), (.003, -.005), (.015, 0),
                                (.008, .004), (-.004, .0045))]
            face_patch(head, eye if sign > 0 else eye[::-1], "eye_light", True, .0032)
        else:
            eye_patch(((-.017, -.001), (-.010, -.005), (.003, -.0058), (.017, -.0005),
                       (.011, .0034), (.001, .0055), (-.009, .0037)), "sclera", .0046)
            eye_patch(tuple((.001 + .0052 * math.cos(a), .0007 + .0047 * math.sin(a))
                            for a in (math.tau * i / 8 for i in range(8))), "iris", .0057)
            eye_patch(((-.017, -.001), (-.009, .0037), (.001, .0055), (.011, .0034),
                       (.017, -.0005), (.012, .0055), (.001, .0074), (-.010, .0056)),
                      "eyelid", .0051)
            eye_patch(((-.019, .014), (-.010, .017), (.005, .018), (.019, .014),
                       (.009, .020), (-.002, .021), (-.014, .019)), "brow", .0033)
        nostril = [(sign * x, z) for x, z in ((.014, 1.562), (.020, 1.560), (.024, 1.562), (.019, 1.564))]
        face_patch(head, nostril if sign > 0 else nostril[::-1], "eye", zombie, .0024)

    if zombie:
        face_patch(head, [(-.023, 1.537), (-.013, 1.529), (.013, 1.529),
                          (.023, 1.537), (.007, 1.538), (0, 1.539), (-.009, 1.538)],
                   "clotted", zombie, .002)
    else:
        seam = [(-.024, 1.537), (-.010, 1.536), (0, 1.5357), (.010, 1.536), (.024, 1.537)]
        face_patch(head, seam + [(.012, 1.5395), (.006, 1.5415), (0, 1.5405),
                                (-.006, 1.5415), (-.012, 1.5395)], "lip_upper", False, .0035)
        face_patch(head, [(-.024, 1.537), (-.013, 1.532), (0, 1.531),
                          (.013, 1.532), *seam[:0:-1]], "lip_lower", False, .0035)
    if scar == "cheek":
        face_patch(head, [(x, z) for x, z in ((.029, 1.57), (.037, 1.542), (.049, 1.548),
                                              (.060, 1.561), (.055, 1.578))],
                   "wound", zombie, .0032)
    return head


def hair(mesh, style):
    """Shape the temple, nape and crown into a continuous head of hair."""
    sides = 20
    buzz = style == "buzz"
    gathered = style in ("ponytail", "bun")
    swept = style in ("short", "medium", "bob")
    crown_lift = .003 if buzz else .008 if gathered else .012
    volume = .004 if buzz else .008 if gathered else .012
    rings = []
    def scalp(angle, fraction):
        across, around = math.cos(angle), math.sin(angle)
        front, back = max(0, -around), max(0, around)
        temple = math.exp(-((around + .30) / .19) ** 2)
        hairline = 1.628 + .041 * front - .061 * back - (.021 if buzz else .037) * temple
        if swept:
            # One edge follows the part while the fringe extends across the forehead.
            fringe = .027 if style == "bob" else .021 if style == "medium" else .015
            hairline -= fringe * front * math.exp(-((across - .33) / .56) ** 2)
            hairline += .010 * front * math.exp(-((across + .43) / .19) ** 2)
        scalp_z = hairline + (1.736 - hairline) * fraction
        rx, cy, _, ry_back = section(HEAD_PROFILE, scalp_z)
        ridge = math.cos((7 if style == "curly" else 5) * angle + 2.5 * fraction)
        band = math.sin(math.pi * fraction)
        lift = .004 * (1 - fraction) + volume * band
        lift += (0 if buzz else .004 if gathered else .007) * ridge * band
        if style == "curly":
            lift += .004 * band
        y = face_y(rx * across, scalp_z, False) if front else cy + ry_back * around
        z = scalp_z + crown_lift * fraction + (0 if buzz else .004 * ridge * band)
        return Vector(((rx + lift) * across, y + lift * around, z))

    for fraction in (0, .16, .36, .57, .76, .91, 1):
        rings.append([scalp(math.tau * i / sides, fraction) for i in range(sides)])
    cap_between(mesh, rings, "hair")
    if swept:
        for start, sweep in ((4.05, -.47), (4.60, .32), (5.11, .48)):
            points = []
            rows = ((.06, .35), (.23, 1.0), (.46, .95), (.69, .74), (.88, .22))
            for fraction, width in rows:
                center = start + sweep * fraction
                for edge in (-1, 0, 1):
                    angle = center + .16 * width * edge
                    outward = Vector((math.cos(angle), math.sin(angle), .75 * fraction))
                    lift = .001 if edge else .009 * width
                    points.append(scalp(angle, fraction) + outward * lift)
            mesh.add(points, [(i, i + 1, i + 4, i + 3) for i in range(len(points) - 3)
                              if i % 3 != 2], "hair_ridge", True)

    if style in ("bob", "medium", "long"):
        end = {"bob": 1.505, "medium": 1.467, "long": 1.324}[style]
        for sign in (-1, 1):
            offset = .011 * sign if swept else 0
            mesh.rings([(sign * .078, .033, end + .012 + offset, .012, .028),
                        (sign * .083, .028, end + .054 + offset, .022, .061),
                        (sign * .069, .038, 1.609, .029, .067),
                        (sign * .052, .040, 1.664, .028, .053)], "hair", 10)
        mesh.rings([(0, .091, end, .042, .010), (0, .091, end + .036, .078, .025),
                    (0, .077, 1.618, .088, .049), (0, .065, 1.690, .067, .049)], "hair", 12)
    elif style == "ponytail":
        mesh.oval((0, .107, 1.629), (.028, .021, .026), "strap", 8)
        mesh.rings([(.020, .139, 1.434, .011, .012), (.012, .156, 1.474, .028, .024),
                    (0, .151, 1.545, .038, .029), (0, .116, 1.638, .023, .026)], "hair", 10)
    elif style == "bun":
        mesh.oval((0, .109, 1.699), (.044, .049, .038), "hair", 12)



def make_hands(no_hand_bone, zombie):
    part = SkinnedParts()
    for sign, side in SIDES:
        palm = Vector(LIMBS[side][2]) + PALM_OFFSET
        x, y, z = palm
        mesh = MeshParts()
        thin = .87 if zombie else 1.0
        mesh.rings([(x, y+.012, z-.028, .019*thin, .017),
                    (x, y+.012, z-.013, .025*thin, .023),
                    (x, y+.011, z+.017, .024*thin, .024),
                    (x, y+.007, z+.052, .018*thin, .019)], "skin", 10)
        curl = .007 if zombie else .017
        for i, length in enumerate((.034, .039, .030)):
            along = y + .016 - i * .019
            mesh.rings([(x-sign*.018, along, z-.024-length+curl, .006, .006),
                        (x+sign*.008, along, z-.032-length+curl, .010*thin, .009),
                        (x+sign*.022, along, z-.035, .011*thin, .011),
                        (x+sign*.019, along, z-.018, .010*thin, .011)], "skin", 8)
        mesh.rings([(x-sign*.027, y-.029, z-.026, .006, .006),
                    (x-sign*.032, y-.026, z-.015, .011*thin, .010),
                    (x-sign*.025, y-.019, z+.005, .013*thin, .013),
                    (x-sign*.014, y-.014, z+.028, .012*thin, .012)], "skin", 8)
        part.add("hand_r" if side == "r" and not no_hand_bone else "forearm_" + side,
                 mesh, slot="arm_" + side)
    return part


def make_bottom(style, scar="", zombie=False):
    part = SkinnedParts()
    if style in ("pants", "shorts"):
        pelvis = MeshParts()
        pelvis.rings([(0, .014, .809, .119, .071), (0, .014, .872, .164, .092),
                      (0, .015, .931, .158, .088)], "pants", 16)
        part.add("root", pelvis, slot="torso")
    for _, side in SIDES:
        _, _, _, hip, knee, ankle = map(Vector, LIMBS[side])
        high = "pants" if style in ("pants", "shorts") else "skin"
        clothed = style == "pants"
        low = "pants" if clothed else "skin"
        thin = .80 if zombie else 1.0
        knee_t = (knee - hip).length / (ankle - hip).length
        profiles = [(t, w*thin, d*thin, mat) for t, w, d, mat in (
            (-.09 if high == "pants" else .22, .071 if high == "pants" else .056, .069 if high == "pants" else .050, high),
            (.224, .091 if high == "pants" else .059, .083 if high == "pants" else .051, high),
            (.265, .089 if high == "pants" else .064, .084 if high == "pants" else .055, high),
            (.313, .084, .076, high), (.352, .083, .078, high),
            (.386, .082 if clothed else .073, .071 if clothed else .066, low),
            (.444, .073 if clothed else .063, .069 if clothed else .056, low),
            (knee_t, .066 if clothed else .057, .066 if clothed else .052, low),
            (.566, .067 if clothed else .052, .064 if clothed else .055, low),
            (.62, .071 if clothed else .057, .063 if clothed else .060, low),
            (.69, .066 if clothed else .055, .061 if clothed else .056, low),
            (.768, .057 if clothed else .048, .053 if clothed else .050, low),
            (.841, .052 if clothed else .038, .050 if clothed else .040, low),
            (.919, .049 if clothed else .031, .046 if clothed else .032, low),
            (.959, .052 if clothed else .029, .047 if clothed else .031, low),
            (1.028 if clothed else 1.060, .049 if clothed else .027, .045 if clothed else .028, low),
        )]
        leg, shin = "leg_" + side, "shin_" + side
        tube(part, hip, knee, ankle, profiles, 14,
             [(-.17, "root"), (.13, leg), (knee_t-.071, leg), (knee_t+.087, shin)],
             (scar, side) in (("knee", "r"), ("shin", "l")))
    if style in ("skirt", "gown"):
        waistcloth(part, .552 if style == "skirt" else .604,
                   .222 if style == "skirt" else .212, "pants" if style == "skirt" else "jacket", zombie)
    return part


def make_shoes(style):
    part = SkinnedParts()
    upper, sole = {
        "boots": ("boot", "sole"), "sneakers": ("canvas", "lining"),
        "work_shoes": ("rubber", "sole"), "slippers": ("lining", "canvas"),
    }[style]
    for _, side in SIDES:
        x = LIMBS[side][-1][0]
        shoe = MeshParts()
        top = {"boots": .135, "sneakers": .120, "work_shoes": .112, "slippers": .068}[style]
        rings = []
        for y, width, height in ((-.184, .016, .042), (-.169, .048, .062),
                                 (-.127, .061, .074), (-.068, .056, .088),
                                 (-.019, .047, top), (.031, .045, top),
                                 (.072, .033, top*.89), (.086, .011, top*.72)):
            rings.append([(x + width*math.cos(a), y, height*(.50 + .50*math.sin(a)))
                          for a in (-math.tau * i / 12 for i in range(12))])
        cap_between(shoe, rings, upper)
        for row in range(len(rings) - 1):
            for i in range(6):
                shoe.material_keys[2 + row*12 + i] = sole
        if style == "boots":
            shoe.rings([(x, .017, .072, .044, .060), (x, .018, .106, .047, .058),
                        (x, .018, .182, .055, .058), (x, .018, .201, .055, .057)], upper, 12)
        if style == "sneakers":
            for i in range(3):
                shoe.box((x, -.094+i*.024, .084+i*.011), (.052, .008, .006), "lining")
        if style == "slippers":
            shoe.box((x, -.094, .067), (.088, .038, .011), "jacket_light")
        part.add("shin_" + side, shoe, slot="leg_" + side)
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


def make_rig(name, resize, zombie, legacy):
    skeleton = bpy.data.armatures.new(name + "_skeleton")
    rig = bpy.data.objects.new(name + "_rig", skeleton)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(label, head, tail, parent=None):
        add_bone(skeleton, label, resize(head), resize(tail), parent)

    bone("root", (0, 0, 0), (0, 0, 0.33))
    bone("torso", (0, .016, .899), (0, .012, 1.429), "root")
    bone("head", (0, .011, 1.443), (0, .014, 1.695), "torso")
    for _, side in SIDES:
        shoulder, elbow, wrist, hip, knee, ankle = LIMBS[side]
        bone("arm_" + side, shoulder, elbow, "torso")
        bone("forearm_" + side, elbow, wrist, "arm_" + side)
        bone("leg_" + side, hip, knee, "root")
        bone("shin_" + side, knee, ankle, "leg_" + side)
    if not zombie and not legacy:
        palm = Vector(LIMBS["r"][2]) + PALM_OFFSET
        bone("hand_r", palm, palm + GRIP_UP * 0.088, "forearm_r")
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig



def make_actor(name, legacy=False):
    zombie = name != "person"
    scar, lean, width, height = "", 0, 1.0, 1.0
    SWATCHES.clear()
    SWATCHES.update(BASE_PALETTE)
    SWATCHES.update(NEUTRALS)
    if zombie:
        if legacy:
            top, bottom, footwear, headwear, hairstyle = "jacket", "pants", "boots", "", ""
            skin, shirt, pants, scar, lean = "899486", "6f594c", "495152", "forearm", -5
        else:
            top, bottom, footwear, headwear, hairstyle, width, height, skin, shirt, pants, scar, lean = ZOMBIES[name]
        SWATCHES.update(skin=skin, jacket=shirt, pants=pants)
        SWATCHES["skin_light"] = lighten(skin, 1.06)
        SWATCHES["jacket_light"] = lighten(shirt, 1.12)

    def resize(vertex):
        x, y, z = vertex
        return (x * width, y * width, z * height)

    rig = make_rig(name, resize, zombie, legacy)
    objects = [rig]
    near = []
    soles = []
    vertex_colors = zombie
    materials = {} if vertex_colors else {key: material(key, color(key)) for key in SWATCHES}
    palette = material("zombie_palette", (1, 1, 1, 1), True) if vertex_colors else None
    combined = {}

    def add_mesh(label, part, sole=False):
        part.mesh.vertices = [resize(vertex) for vertex in part.mesh.vertices]
        obj = mesh_object(label, part.mesh, materials, palette, cloth_wear=not zombie)
        obj.parent = rig
        for bone, indices in part.weights.items():
            group = obj.vertex_groups.new(name="b_" + bone)
            for index, weight in indices:
                if weight > 0:
                    group.add([index], weight, "REPLACE")
        low = make_lod(obj)
        for mesh in (obj, low):
            if sole and not zombie:
                add_prone_foot_shape(mesh)
            deform = mesh.modifiers.new("Skeleton", "ARMATURE")
            deform.object = rig
            objects.append(mesh)
        near.append(obj)
        if sole:
            soles.append(obj)

    def add(label, part, sole=False):
        if legacy:
            for slot, chunk in part.chunks():
                combined.setdefault(slot, SkinnedParts()).merge(chunk)
        elif zombie:
            combined.setdefault("outfit", SkinnedParts()).merge(part)
        else:
            add_mesh(label, part, sole)

    def rigid(label, piece, bone):
        part = SkinnedParts()
        part.add(bone, piece, slot=label)
        add(label, part)

    rigid("head", make_head(zombie, scar), "head")
    add("hands", make_hands(zombie or legacy, zombie), False)
    for style in ((hairstyle,) if zombie and hairstyle else () if zombie else HAIR_STYLES):
        mesh = MeshParts()
        hair(mesh, style)
        rigid("hair_" + style, mesh, "head")
    for style in ((top,) if zombie else ("hoodie",) if legacy else TOPS):
        add("top_" + style, make_top(style, scar, zombie))
    for style in ((bottom,) if zombie else ("pants",) if legacy else BOTTOMS):
        add("bottom_" + style, make_bottom(style, scar, zombie))
    for style in ((footwear,) if zombie else ("boots",) if legacy else SHOES):
        add("shoes_" + style, make_shoes(style), True)
    for style in ((headwear,) if zombie and headwear else () if zombie or legacy else HATS):
        rigid("hat_" + style, make_hat(style), "head")
    for label, part in combined.items():
        add_mesh(label, part, label.startswith("leg_") or label == "outfit")
    animate(rig, zombie, lean, near, soles)
    # Export order keeps every original mesh ahead of the lower-detail meshes.
    return [rig, *near, *(obj for obj in objects[1:] if obj not in near)]


def make_lod(source):
    """Collapse geometry before adding the armature, preserving skin and palette layers."""
    low = source.copy()
    low.data = source.data.copy()
    low.name = "lod_" + source.name
    bpy.context.scene.collection.objects.link(low)
    modifier = low.modifiers.new("Distance geometry", "DECIMATE")
    modifier.ratio = .29 if source.name == "outfit" else .32
    modifier.use_collapse_triangulate = True
    with bpy.context.temp_override(object=low, active_object=low):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    return low


def add_prone_foot_shape(obj):
    """Extend the ankle in the prone pose without changing the shared rig."""
    obj.shape_key_add(name="Basis")
    prone = obj.shape_key_add(name="prone_feet")
    rotation = Matrix.Rotation(math.radians(108), 3, "X")
    for vertex in obj.data.vertices:
        point = vertex.co
        ankle = Vector(LIMBS["l" if point.x > 0 else "r"][-1])
        # Keep the shoe rigid below the ankle and blend only into the high boot cuff.
        weight = min(1, max(0, (.203 - point.z) / .068))
        weight = weight * weight * (3 - 2 * weight)
        target = ankle + rotation @ (point - ankle)
        target.y -= .027
        prone.data[vertex.index].co = point.lerp(target, weight)


def lighten(value, factor):
    return "".join(f"{min(255, round(int(value[i:i + 2], 16) * factor)):02x}" for i in (0, 2, 4))



def animate(rig, zombie, lean, meshes, soles):
    """Bake the new rest proportions into the existing clip names and timing."""
    foot_shapes = [] if zombie else [obj.data.shape_keys.key_blocks["prone_feet"] for obj in soles]

    def pose(frame, angles, lift, clip):
        root = rig.pose.bones["b_root"]
        root.location = (0, 0, 0)
        for bone in rig.pose.bones:
            bone.rotation_mode = "XYZ"
            name = bone.name.removeprefix("b_")
            pitch, yaw, roll = angles.get(name, (0, 0, 0))
            roll = -roll
            if zombie and clip != "lie":
                roll += lean if name == "torso" else -lean * .45 if name == "head" else 0
            bone.rotation_euler = tuple(map(math.radians, (pitch, -yaw, roll)))
            bone.keyframe_insert(data_path="rotation_euler", frame=frame)

        settling = clip in ("lie", "prone")
        stepping = clip in ("walk", "run")
        for shape in foot_shapes:
            shape.value = float(clip == "prone")
        if settling or stepping:
            bpy.context.view_layer.update()
            graph = bpy.context.evaluated_depsgraph_get()
            support = meshes if settling else soles
            lift += -min(v.co.z for obj in support for v in obj.evaluated_get(graph).data.vertices)
        root.location = (0, lift, 0)
        root.keyframe_insert(data_path="location", frame=frame)

    def cycle(duration, stride, arm_swing):
        keys = []
        for frame in range(duration + 1):
            phase = math.tau * frame / duration
            sway = math.sin(phase)
            angles = {"torso": (24 if zombie else stride / 5, 5 * sway, 1.8 * sway),
                      "head": (-16 if zombie else -stride / 12, -2 * sway, -sway)}
            for side, sign in (("l", -1), ("r", 1)):
                step = sign * sway
                passing = max(0, math.cos(phase) * sign)
                angles["leg_" + side] = (stride * step, 0, 0)
                angles["shin_" + side] = ((.45 * max(0, -step) + .63 * passing) * stride, 0, 0)
                angles["arm_" + side] = ((-24 if zombie else 0) - arm_swing * step,
                                          0, -3 * sign)
                angles["forearm_" + side] = ((-18 if zombie else -9) -
                                              max(0, -step) * arm_swing * .6, 0, 0)
            flight = max(0, math.cos(phase * 2)) * .037 if duration == 16 else 0
            keys.append((frame, angles, flight))
        return keys

    base = {"torso": (26, 0, 0), "head": (-16, -4, 4), "arm_l": (-12, 0, 5),
            "arm_r": (-28, 0, -7), "forearm_r": (-19, 0, 0)} if zombie else {}
    breathe = dict(base, torso=(28 if zombie else 1.8, 0, 0))
    lie = {"root": (-90, 0, 0), "arm_l": (5, 0, -13), "arm_r": (6, 0, 8),
           "forearm_l": (-14, 0, 0), "forearm_r": (-11, 0, 0), "head": (-2, 0, 7)}
    clips = {"idle": [(0, base, 0), (24, breathe, .004), (48, base, 0)],
             "walk": cycle(32 if zombie else 24, 22 if zombie else 28, 18 if zombie else 27),
             "lie": [(frame, lie, .008) for frame in (0, 1)]}
    if zombie:
        clips["attack"] = [
            (0, base, 0),
            (4, {"torso": (9, -8, 0), "head": (-5, 5, -3), "arm_l": (-49, 0, 10),
                 "arm_r": (-54, 0, -9), "forearm_l": (-27, 0, 0), "forearm_r": (-37, 0, 0)}, 0),
            (9, {"torso": (37, 8, 0), "head": (-14, 0, 0), "arm_l": (-88, 0, 1),
                 "arm_r": (-99, 0, -3), "forearm_l": (-8, 0, 0), "forearm_r": (-13, 0, 0)}, 0),
            (16, base, 0),
        ]
    else:
        clips["run"] = cycle(16, 38, 37)
        clips["swing"] = [
            (0, {}, 0),
            (4, {"torso": (-6, -32, -7), "head": (2, 20, 1), "arm_l": (-19, 0, 12),
                 "arm_r": (-57, 15, -35), "forearm_r": (-63, 0, 0)}, 0),
            (8, {"torso": (12, 37, 4), "head": (-5, -18, 0), "arm_l": (12, 0, 8),
                 "arm_r": (-78, -16, 22), "forearm_r": (-22, 0, 0)}, 0),
            (11, {"torso": (7, 14, 0), "arm_r": (-41, -10, 12), "forearm_r": (-26, 0, 0)}, 0),
            (14, {}, 0),
        ]
        prone = {"root": (90, 0, 0), "arm_l": (34, 0, -25), "arm_r": (31, 0, 26),
                 "forearm_l": (-76, 0, 0), "forearm_r": (-73, 0, 0), "head": (-14, 0, -4),
                 "leg_l": (-15, 0, 0), "leg_r": (-15, 0, 0), "shin_l": (-7, 0, 0), "shin_r": (-7, 0, 0)}
        clips["prone"] = [(frame, prone, .006) for frame in (0, 1)]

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
    for shape in foot_shapes:
        shape.value = 0


def export_asset(name, objects, directory, animated=False):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")),
                                       export_format="GLB", use_selection=True,
                                       export_texcoords=False, export_animations=animated,
                                       export_vertex_color="ACTIVE",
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
    for obj in objects:
        if obj.name.startswith("lod_"):
            obj.hide_render = True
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
        expected |= {"lod_" + label for label in expected}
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
    parser.add_argument("--legacy-out", type=Path, default=Path("assets/models/style_a"))
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    directory, renders = args.out.resolve(), args.renders.resolve()
    if not args.verify_only:
        export_actors(directory)
        legacy = args.legacy_out.resolve()
        legacy.mkdir(parents=True, exist_ok=True)
        for name in ("person", "zombie"):
            export_asset(name, make_actor(name, legacy=True), legacy, animated=True)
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
