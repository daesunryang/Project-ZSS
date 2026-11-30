"""Build and verify LAST HAVEN Style A item GLBs and display sheets."""

import argparse
import math
import re
import sys
from pathlib import Path


import bpy
from mathutils import Matrix, Vector


sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from assets_style_a import aged_color, material, polish_mesh  # noqa: E402


ROOT = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT = 1600, 900
WEAPON_EXPORT_ROTATION = Matrix.Rotation(math.pi / 2, 3, "X")


# Shared Style A palette, flat mesh parts and material setup from assets_style_a.py.
SWATCHES = {
    "backdrop": "b2bdb6",
    "earth_cut": "78604b",
    "grass": "86945e",
    "grass_dark": "778652",
    "grass_light": "9ca36a",
    "blade": "647e48",
    "blade_tip": "acb170",
    "path": "c9a780",
    "path_edge": "b5956f",
    "stone": "999589",
    "foundation": "888579",
    "wall": "d3b47d",
    "gable": "dfc896",
    "trim": "f1d9a9",
    "roof": "a75038",
    "roof_alt": "b85d40",
    "roof_rim": "71382e",
    "flashing": "515a55",
    "door": "4b7770",
    "door_light": "5c8d7f",
    "glass": "4e6e73",
    "glass_light": "8bb3b5",
    "iron": "424845",
    "brass": "d9ae69",
    "bark": "765037",
    "bark_dark": "583d2d",
    "leaf": "547f54",
    "leaf_light": "779855",
    "leaf_dark": "416c4a",
    "box_wood": "a9784d",
    "box_light": "c08d57",
    "box_trim": "755237",
    "boot": "554437",
    "sole": "343635",
    "pants": "525d65",
    "jacket": "b77a43",
    "jacket_light": "d19a56",
    "strap": "474f47",
    "pack": "677650",
    "skin": "ca9273",
    "skin_light": "daaa88",
    "hair": "44392e",
    "eye": "352e31",
    "eye_light": "e9d7ba",
    "z_skin": "98a17d",
    "z_skin_dark": "757b65",
    "z_shirt": "876777",
    "z_shirt_dark": "63505d",
    "z_pants": "6d735a",
}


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
        self.material_keys.extend([material] * len(faces) if isinstance(material, str) else material)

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
    # Keep paper labels and medical markings legible on a dark ground.
    return aged_color(SWATCHES[key], saturation=.76, brightness=.92)


def mesh_object(name, parts, palette):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.materials.append(palette)
    mesh.update()
    corners = mesh.color_attributes.new(name="Palette", type="BYTE_COLOR", domain="CORNER")
    for polygon, key in zip(mesh.polygons, parts.material_keys):
        swatch = color(key)
        for index in polygon.loop_indices:
            corners.data[index].color = swatch
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj



# Muted food and packaging accents, in the same sRGB palette as the base assets.
SWATCHES.update({
    "steel": "a9b2ad", "steel_edge": "d0d2c4", "gunmetal": "6a7571",
    "cream": "ede0ba", "paper": "d8d1ab", "mustard": "ca9a45",
    "orange": "d88343", "tomato": "b45944", "plum": "825565",
    "berry": "a05261", "pink": "c98276", "flesh": "a95851",
    "cooked": "925d3f", "crust": "ab7849", "toast": "674535",
    "cocoa": "614038", "egg": "d5ae89", "yolk": "e2af51",
    "pond": "87844f", "teal": "43827c", "mint": "91b59d",
    "blue": "617e99", "light_blue": "a0b9c2", "celadon": "a2a76a",
    "text": "393e36", "tray": "d3c8ad",
})


def outline(mesh, points, bottom, top, key, inset=0.0, cap=None, bevel_key=None):
    """Extrude a simple XY silhouette. The inset makes a visible flat bevel."""
    signed_area = sum(x * v - y * u for (x, y), (u, v) in
                      zip(points, points[1:] + points[:1]))
    if signed_area < 0:
        points = points[::-1]
    count = len(points)
    tiers = [(bottom, 1), (top, 1)]
    if inset:
        tiers = [(bottom, 1 - inset), ((bottom + top) / 2, 1), (top, 1 - inset)]
    center_x = sum(x for x, _ in points) / count
    center_y = sum(y for _, y in points) / count
    vertices = [(center_x + (x - center_x) * factor, center_y + (y - center_y) * factor, z)
                for z, factor in tiers for x, y in points]
    faces = [
        (base + i, base + (i + 1) % count,
         base + (i + 1) % count + count, base + i + count)
        for base in range(0, len(vertices) - count, count) for i in range(count)
    ]
    top_face = tuple(len(vertices) - count + i for i in range(count))
    mesh.add(vertices, [tuple(reversed(range(count))), *faces, top_face], key)
    mesh.material_keys[-1] = cap or key
    if bevel_key:
        mesh.material_keys[-count - 1:-1] = [bevel_key] * count


def chamfer(width, depth, cut):
    x, y = width / 2, depth / 2
    return [(-x + cut, -y), (x - cut, -y), (x, -y + cut), (x, y - cut),
            (x - cut, y), (-x + cut, y), (-x, y - cut), (-x, -y + cut)]


def offset(points, x, y):
    return [(a + x, b + y) for a, b in points]


def tube(mesh, radius, z1, z2, key, sides=12, x=0.0, y=0.0):
    mesh.rings([(x, y, z1, radius, radius), (x, y, z2, radius, radius)], key, sides)


def annulus(mesh, outer, inner, z, key, sides=12, x=0, y=0):
    vertices = [(x + r * math.cos(math.tau * (i + 0.5) / sides),
                 y + r * math.sin(math.tau * (i + 0.5) / sides), z)
                for r in (outer, inner) for i in range(sides)]
    mesh.add(vertices, [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides)
                        for i in range(sides)], key)


def carton(mesh, width, depth, height, key, panel, cap):
    body_top = height * 0.76
    x, y = width / 2, depth / 2
    mesh.box((0, 0, body_top / 2), (width, depth, body_top), key)
    mesh.add([(-x, -y, body_top), (x, -y, body_top), (x, y, body_top), (-x, y, body_top),
              (-x, 0, height), (x, 0, height)],
             [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], panel)
    mesh.box((0, 0, height), (width, 0.010, 0.006), cap)
    mesh.box((0, -y - 0.0005, body_top * 0.49), (width * 0.71, 0.002, body_top * 0.38), panel)
    mesh.box((0, -y - 0.002, body_top * 0.52), (width * 0.58, 0.001, 0.006), cap)


def can(mesh, radius, height, key, band, emblem):
    tube(mesh, radius * 0.97, 0, height, "steel", 12)
    tube(mesh, radius, 0.007, height - 0.007, key, 12)
    tube(mesh, radius * 1.012, height * 0.23, height * 0.29, band, 12)
    annulus(mesh, radius * 0.985, radius * 0.87, height + 0.001, "steel_edge")
    annulus(mesh, radius * 0.29, radius * 0.15, height + 0.002, "gunmetal",
            sides=8, y=radius * 0.13)
    outline(mesh, [(-radius * 0.19, -radius * 0.54), (radius * 0.17, -radius * 0.55),
                   (radius * 0.09, -radius * 0.20), (-radius * 0.12, -radius * 0.18)],
            height, height + 0.0007, "iron")
    if emblem == "fish":
        sign = [(-0.021, 0), (-0.011, -0.007), (0.009, -0.004), (0.024, -0.009),
                (0.021, 0.010), (0.009, 0.005), (-0.012, 0.008)]
    elif emblem == "bolt":
        sign = [(-0.019, -0.007), (0.004, -0.019), (-0.001, -0.004),
                (0.016, -0.005), (0.015, 0.017), (-0.008, 0.007)]
    else:
        sign = [(-0.018, 0), (-0.010, -0.008), (0.006, -0.009), (0.016, -0.002),
                (0.015, 0.008), (0.005, 0.010), (-0.011, 0.006)]
    # Facing the camera, on the middle facet of the cylindrical wrapper.
    for index, face in enumerate([sign] if emblem != "berries" else [sign, offset(sign, 0, 0.015)]):
        points = [(x, -math.sqrt(max(0.0, radius ** 2 - x ** 2)) - 0.0015,
                   height * 0.60 + z - index * 0.001) for x, z in face]
        mesh.add(points, [tuple(range(len(points)))], band)


def bottle(mesh, radius, height, key, cap_key, sleeve, shoulder=0.73, square=False):
    neck = radius * 0.43
    sides = 8 if not square else 4
    mesh.rings([(0, 0, 0, radius * 0.90, radius * 0.90),
                (0, 0, height * 0.06, radius, radius),
                (0, 0, height * shoulder, radius, radius),
                (0, 0, height * 0.88, neck, neck),
                (0, 0, height * 0.96, neck, neck)], key, sides)
    tube(mesh, neck * 1.18, height * 0.90, height, cap_key, 10)
    tube(mesh, radius * 1.012, height * 0.29, height * 0.54, sleeve, sides)
    face_y = -radius * math.cos(math.pi / sides)
    mesh.box((0, face_y - 0.0012, height * 0.43),
             (radius * 0.69, 0.002, height * 0.068), "cream")


def sachet(mesh, width, depth, height, key, stripe, label):
    shape = chamfer(width, depth, min(width, depth) * 0.16)
    outline(mesh, shape, 0, height, key, 0.16)
    for y in (-depth * 0.44, depth * 0.44):
        mesh.box((0, y, height * 0.20), (width * 0.79, depth * 0.105, height * 0.26), stripe)
    outline(mesh, chamfer(width * 0.52, depth * 0.42, width * 0.045),
            height - 0.0005, height + 0.001, label)
    mesh.box((0, -depth * 0.075, height + 0.0018), (width * 0.39, depth * 0.025, 0.001), stripe)


def bread(mesh):
    mesh.rings([(0, 0, 0, 0.073, 0.117), (0, 0, 0.020, 0.077, 0.123),
                (0, 0, 0.065, 0.071, 0.122), (0, 0, 0.095, 0.050, 0.104)],
               "crust", 10)
    for y in (-0.055, 0, 0.055):
        mesh.box((0, y, 0.095), (0.069, 0.009, 0.002), "mustard",
                 Matrix.Rotation(0.32, 3, "Z"))


def egg(mesh, cooked):
    mesh.rings([(0, 0, 0, 0.009, 0.012), (0, 0, 0.005, 0.016, 0.021),
                (0, -0.002, 0.019, 0.022, 0.029),
                (0, 0, 0.032, 0.015, 0.022), (0, 0, 0.039, 0.005, 0.010)],
               "cream" if cooked else "egg", 10)
    if cooked:
        outline(mesh, chamfer(0.027, 0.037, 0.008), 0.032, 0.041, "cream", 0.30)
        tube(mesh, 0.0085, 0.040, 0.043, "yolk", 9)


def potato(mesh, baked):
    mesh.rings([(-0.005, 0, 0, 0.023, 0.044), (0.002, 0, 0.019, 0.039, 0.064),
                (0.003, -0.008, 0.038, 0.032, 0.057), (-0.001, 0, 0.050, 0.021, 0.043)],
               "cooked" if baked else "mustard", 7)
    if baked:
        outline(mesh, [(-0.015, -0.039), (0.006, -0.036), (0.020, 0.012),
                       (0.009, 0.042), (-0.015, 0.027)], 0.049, 0.054, "cream", 0.16)
        mesh.box((0, 0.002, 0.055), (0.015, 0.015, 0.006), "yolk")
    else:
        for x, y, z in [(-0.015, -0.029, 0.050), (0.012, 0.014, 0.050), (-0.028, 0.015, 0.036)]:
            tube(mesh, 0.003, z - 0.003, z + 0.0005, "box_trim", 6, x, y)


def apple(mesh):
    mesh.rings([(0, 0, 0, 0.022, 0.022), (0, 0, 0.012, 0.035, 0.035),
                (0, 0, 0.039, 0.044, 0.042), (0, 0, 0.065, 0.035, 0.036),
                (0, 0, 0.069, 0.018, 0.018)], "tomato", 10)
    mesh.limb((0, 0, 0.066), (0.005, -0.002, 0.085), 0.0033, 0.002, "bark_dark", sides=5)
    outline(mesh, [(0, 0), (0.015, 0), (0.033, 0.014), (0.017, 0.020), (0.004, 0.011)],
            0.072, 0.075, "leaf", 0.07)


def carrot(mesh):
    mesh.limb((0, -0.09, 0.014), (0, 0.064, 0.022), 0.0045, 0.023, "orange", sides=8)
    mesh.limb((0, 0.063, 0.021), (0.002, 0.074, 0.022), 0.022, 0.017, "mustard", sides=8)
    for x, y, z in [(-0.020, 0.109, 0.037), (0.001, 0.126, 0.045), (0.025, 0.110, 0.032)]:
        mesh.limb((0, 0.070, 0.024), (x, y, z), 0.008, 0.005, "leaf_dark", depth=0.7, sides=5)
        mesh.oval((x, y, z), (0.010, 0.018, 0.005), "leaf_light", 6)


def meat(mesh, cooked):
    points = [(-0.074, -0.043), (-0.041, -0.063), (0.025, -0.058),
              (0.094, -0.020), (0.095, 0.020), (0.068, 0.055), (-0.008, 0.057),
              (-0.065, 0.031), (-0.083, 0.003)]
    outline(mesh, points, 0, 0.030 if cooked else 0.038, "toast" if cooked else "pink",
            0.13, "cooked" if cooked else "flesh")
    if cooked:
        for x in (-0.040, 0, 0.040):
            mesh.box((x, 0, 0.030), (0.006, 0.064, 0.002), "toast", Matrix.Rotation(0.33, 3, "Z"))
    else:
        outline(mesh, [(-0.076, 0.003), (-0.050, 0.026), (0.018, 0.047),
                       (0.074, 0.036), (0.040, 0.025), (-0.020, 0.016), (-0.064, -0.005)],
                0.036, 0.040, "egg")
        tube(mesh, 0.019, 0.035, 0.042, "cream", 10, 0.045, -0.014)
        tube(mesh, 0.009, 0.041, 0.043, "pink", 8, 0.045, -0.014)


def fish(mesh, cooked):
    points = [(-0.161, 0), (-0.128, -0.030), (-0.052, -0.045), (0.048, -0.031),
              (0.107, -0.010), (0.157, -0.043), (0.143, 0), (0.157, 0.044),
              (0.105, 0.011), (0.034, 0.028), (-0.017, 0.046), (-0.122, 0.025)]
    height = 0.030 if cooked else 0.045
    outline(mesh, points, 0, height, "toast" if cooked else "blue", 0.12,
            "cooked" if cooked else "glass_light", "mustard" if cooked else "light_blue")
    outline(mesh, [(-0.066, 0.020), (-0.024, 0.062), (0.027, 0.024)],
            height * 0.36, height * 0.85, "toast" if cooked else "blue", 0.10)
    tube(mesh, 0.006, height * 0.85, height + 0.0008, "iron", 8, -0.114, 0.005)
    for x in (-0.056, -0.020, 0.017):
        mesh.box((x, -0.006, height), (0.005, 0.034, 0.0016),
                 "toast" if cooked else "teal", Matrix.Rotation(-0.49, 3, "Z"))


def chocolate(mesh):
    sachet(mesh, 0.075, 0.157, 0.015, "plum", "paper", "pink")
    mesh.box((0, 0.039, 0.011), (0.065, 0.041, 0.021), "cocoa")
    for x in (-0.018, 0.018):
        for y in (0.034, 0.053):
            outline(mesh, offset(chamfer(0.029, 0.016, 0.002), x, y),
                    0.021, 0.024, "cocoa", 0.12, "toast")


def ramen(mesh):
    sachet(mesh, 0.157, 0.139, 0.035, "tomato", "mustard", "cream")
    for x in (-0.032, -0.016, 0.0, 0.016, 0.032):
        mesh.box((x, 0.013, 0.037), (0.006, 0.025, 0.0018), "orange",
                 Matrix.Rotation(0.24, 3, "Z"))


def grain_bag(mesh, flour):
    key = "paper" if flour else "cream"
    stripe = "blue" if flour else "tomato"
    sachet(mesh, 0.139 if flour else 0.121, 0.208 if flour else 0.191,
           0.065 if flour else 0.045, key, stripe, "light_blue" if flour else "mustard")
    if flour:
        for y in (0.007, 0.017, 0.027):
            mesh.box((0, y, 0.067), (0.031, 0.003, 0.001), "paper")
    else:
        for x, y in ((-0.019, 0.009), (-0.005, 0.015), (0.013, 0.007), (0.020, 0.024)):
            mesh.box((x, y, 0.047), (0.005, 0.013, 0.002), "cream", Matrix.Rotation(0.47, 3, "Z"))


def thermos(mesh):
    tube(mesh, 0.043, 0, 0.158, "teal", 10)
    tube(mesh, 0.044, 0.010, 0.019, "steel", 10)
    tube(mesh, 0.045, 0.054, 0.100, "mint", 10)
    tube(mesh, 0.040, 0.151, 0.192, "iron", 10)
    tube(mesh, 0.032, 0.191, 0.194, "steel", 10)
    for z in (0.160, 0.173, 0.183):
        tube(mesh, 0.041, z, z + 0.002, "gunmetal", 10)


def tea_bottle(mesh):
    bottle(mesh, 0.033, 0.194, "celadon", "leaf_dark", "leaf")
    for x in (-0.008, 0.008):
        outline(mesh, offset(chamfer(0.009, 0.017, 0.003), x, -0.020),
                0.065, 0.067, "mint")
    mesh.box((0, -0.033, 0.076), (0.018, 0.001, 0.008), "mustard")


def water_bottle(mesh):
    bottle(mesh, 0.035, 0.217, "light_blue", "blue", "teal")
    for z in (0.028, 0.039, 0.050, 0.131, 0.143):
        tube(mesh, 0.0355, z, z + 0.003, "glass_light", 8)


def shaft(mesh, y0, y1, radius, end_radius, key, sides=8, x=0, z=0):
    """Build in the local drawing plane, with the butt-to-head direction +Y."""
    mesh.rings([(0, 0, y0, radius, radius), (0, 0, y1, end_radius, end_radius)],
               key, sides, Matrix.Rotation(-math.pi / 2, 3, "X"), (x, 0, z))


def grip(mesh, length, radius, key="boot", end=0.0):
    shaft(mesh, end, end + length, radius, radius * 0.83, key)
    shaft(mesh, end, end + 0.012, radius * 1.11, radius * 1.11, "iron")
    for step in range(1, 5):
        y = end + length * step / 5
        shaft(mesh, y, y + 0.003, radius * (1.03 - step * 0.035),
              radius * (1.03 - step * 0.035), "strap")


def knife(mesh, handle, grip_width, blade_points, edge_points, key, guard=0.0):
    mesh.box((0, handle / 2, 0), (grip_width, handle, grip_width * 0.60), key)
    for y in (handle * 0.27, handle * 0.72):
        tube(mesh, 0.0031, grip_width * 0.28, grip_width * 0.33, "brass", 7, 0, y)
    if guard:
        mesh.box((0, handle, 0), (guard, 0.012, grip_width * 0.64), "iron")
    outline(mesh, blade_points, -0.005, 0.0055, "gunmetal", 0.055, "steel")
    outline(mesh, edge_points, 0.0046, 0.0060, "steel_edge")


def hunting_knife(mesh):
    knife(mesh, 0.116, 0.031,
          [(-0.016, 0.111), (0.018, 0.111), (0.022, 0.203), (0.013, 0.246),
           (-0.002, 0.266), (-0.015, 0.233)],
          [(0.013, 0.120), (0.021, 0.204), (0.013, 0.245), (-0.002, 0.264),
           (0.003, 0.240), (0.012, 0.205), (0.007, 0.120)], "box_trim", 0.047)


def kitchen_knife(mesh):
    knife(mesh, 0.106, 0.027,
          [(-0.016, 0.098), (0.027, 0.109), (0.023, 0.213), (0.010, 0.275),
           (-0.014, 0.308), (-0.020, 0.236)],
          [(0.019, 0.111), (0.026, 0.113), (0.022, 0.214), (0.010, 0.275),
           (-0.014, 0.305), (0.003, 0.265), (0.014, 0.211)], "strap")


def machete(mesh):
    knife(mesh, 0.136, 0.037,
          [(-0.020, 0.130), (0.024, 0.135), (0.033, 0.310), (0.052, 0.504),
           (0.027, 0.555), (-0.008, 0.544), (-0.033, 0.400), (-0.025, 0.255)],
          [(0.016, 0.150), (0.022, 0.310), (0.039, 0.499), (0.027, 0.548),
           (0.049, 0.503), (0.032, 0.310), (0.024, 0.150)], "boot")


def katana(mesh):
    grip(mesh, 0.246, 0.021, "plum")
    tube(mesh, 0.041, -0.009, 0.009, "iron", 8, 0, 0.244)
    mesh.box((0, 0.244, 0), (0.072, 0.011, 0.019), "brass")
    outline(mesh, [(-0.014, 0.246), (0.015, 0.246), (0.020, 0.516), (0.037, 0.771),
                   (0.065, 0.947), (0.041, 0.977), (0.015, 0.814), (-0.009, 0.573)],
            -0.004, 0.004, "gunmetal", 0.0, "steel")
    outline(mesh, [(0.009, 0.254), (0.014, 0.255), (0.019, 0.516), (0.036, 0.771),
                   (0.064, 0.946), (0.041, 0.977), (0.053, 0.944), (0.030, 0.772),
                   (0.012, 0.516)], 0.0037, 0.0047, "steel_edge")


def sickle(mesh):
    grip(mesh, 0.139, 0.019, "box_wood")
    shaft(mesh, 0.111, 0.207, 0.012, 0.011, "gunmetal")
    outline(mesh, [(-0.017, 0.160), (-0.015, 0.260), (0.029, 0.308), (0.089, 0.320),
                   (0.150, 0.302), (0.182, 0.265), (0.177, 0.219), (0.153, 0.201),
                   (0.159, 0.252), (0.113, 0.273), (0.062, 0.266), (0.025, 0.234),
                   (0.019, 0.162)], -0.005, 0.007, "gunmetal", 0.035, "steel")
    outline(mesh, [(0.024, 0.230), (0.062, 0.266), (0.112, 0.273), (0.158, 0.252),
                   (0.151, 0.204), (0.172, 0.226), (0.167, 0.260), (0.117, 0.280),
                   (0.058, 0.273), (0.021, 0.243)], 0.006, 0.008, "steel_edge")


def axe(mesh, long):
    handle = 0.83 if long else 0.36
    shaft(mesh, 0, handle, 0.022 if long else 0.017, 0.018, "box_wood")
    if long:
        grip(mesh, 0.158, 0.024, "roof_rim")
    d = 1.0 if long else 0.67
    points = [(-0.075, -0.052), (-0.031, -0.046), (0.070, -0.105),
              (0.135, -0.089), (0.143, 0.070), (0.085, 0.088),
              (0.010, 0.032), (-0.073, 0.035)]
    y = handle - 0.043
    points = [(x * d, y + v * d) for x, v in points]
    outline(mesh, points, -0.030 * d, 0.030 * d, "roof" if long else "gunmetal",
            0.08, "roof_alt" if long else "iron")
    outline(mesh, [(0.102 * d, y - 0.092 * d), (0.131 * d, y - 0.087 * d),
                   (0.140 * d, y + 0.068 * d), (0.114 * d, y + 0.077 * d)],
            -0.020 * d, 0.032 * d, "steel_edge", 0.04)


def hammer(mesh):
    shaft(mesh, 0, 0.333, 0.016, 0.014, "box_wood")
    grip(mesh, 0.097, 0.018)
    mesh.box((0, 0.308, 0), (0.070, 0.045, 0.035), "iron")
    mesh.limb((-0.069, 0.308, 0), (-0.023, 0.308, 0), 0.021, 0.014, "steel", sides=8)
    for z in (-0.010, 0.010):
        outline(mesh, [(0.023, 0.326), (0.063, 0.329), (0.098, 0.307), (0.100, 0.291),
                       (0.076, 0.307), (0.023, 0.294)], z - 0.007, z + 0.007, "gunmetal", 0.10)


def sledgehammer(mesh):
    shaft(mesh, 0, 0.900, 0.025, 0.021, "bark")
    grip(mesh, 0.205, 0.026, "strap")
    outline(mesh, offset(chamfer(0.259, 0.104, 0.020), 0, 0.87),
            -0.054, 0.054, "iron", 0.10, "gunmetal")
    for x in (-0.101, 0.101):
        outline(mesh, offset(chamfer(0.053, 0.115, 0.009), x, 0.87),
                -0.055, 0.055, "steel", 0.10)


def pickaxe(mesh):
    shaft(mesh, 0, 0.949, 0.023, 0.020, "box_wood")
    grip(mesh, 0.167, 0.024)
    outline(mesh, [(-0.281, 0.791), (-0.267, 0.833), (-0.159, 0.919), (-0.048, 0.955),
                   (0.053, 0.953), (0.164, 0.917), (0.268, 0.860), (0.284, 0.816),
                   (0.247, 0.801), (0.204, 0.848), (0.096, 0.878), (-0.036, 0.898),
                   (-0.129, 0.881), (-0.223, 0.824)],
            -0.026, 0.028, "gunmetal", 0.045, "steel", "steel_edge")
    mesh.box((0, 0.915, 0.026), (0.075, 0.069, 0.020), "iron")


def shovel(mesh):
    shaft(mesh, 0.076, 0.943, 0.019, 0.018, "box_wood")
    mesh.limb((-0.056, 0, 0), (0.056, 0, 0), 0.013, 0.013, "iron", sides=8)
    for x in (-0.054, 0.054):
        mesh.limb((x, 0.007, 0), (x * 0.46, 0.074, 0), 0.010, 0.012, "gunmetal", sides=6)
    outline(mesh, [(-0.095, 0.909), (0.095, 0.909), (0.102, 1.056), (0.069, 1.119),
                   (0.0, 1.165), (-0.069, 1.119), (-0.102, 1.056)],
            -0.023, 0.023, "gunmetal", 0.095, "steel")
    outline(mesh, [(-0.027, 0.922), (0.027, 0.922), (0.030, 1.010),
                   (0, 1.086), (-0.030, 1.010)], 0.016, 0.031, "gunmetal", 0.08)


def spear(mesh):
    shaft(mesh, 0, 1.549, 0.017, 0.014, "box_wood")
    shaft(mesh, 1.456, 1.573, 0.022, 0.017, "iron")
    for y in (1.477, 1.496, 1.515, 1.534):
        shaft(mesh, y, y + 0.008, 0.022, 0.022, "box_trim")
    outline(mesh, [(0, 1.728), (0.040, 1.597), (0.026, 1.554), (-0.027, 1.554),
                   (-0.038, 1.598)], -0.011, 0.011, "steel", 0.09, "steel_edge")
    outline(mesh, [(0, 1.722), (0.012, 1.575), (-0.012, 1.575)],
            0.008, 0.014, "gunmetal")


def bat(mesh, variant):
    length = 0.813 if variant == "metal" else 0.779
    body = "steel" if variant == "metal" else "box_wood"
    shaft(mesh, 0, 0.064, 0.027, 0.016, body)
    shaft(mesh, 0.048, 0.255, 0.016, 0.020, body)
    shaft(mesh, 0.255, 0.457, 0.020, 0.034, body)
    shaft(mesh, 0.457, length - 0.014, 0.034, 0.036, body)
    shaft(mesh, length - 0.014, length, 0.036, 0.029, body)
    grip(mesh, 0.168, 0.021, "blue" if variant == "metal" else "box_trim", 0.023)
    if variant == "metal":
        for y in (0.434, 0.457, 0.718):
            shaft(mesh, y, y + 0.010, 0.037, 0.037, "teal")
        shaft(mesh, length - 0.013, length, 0.037, 0.030, "iron")
    elif variant == "barbed":
        points = [(0.039 * math.cos(step * math.tau / 7), 0.465 + step * 0.0105,
                   0.039 * math.sin(step * math.tau / 7)) for step in range(29)]
        for start, end in zip(points, points[1:]):
            mesh.limb(start, end, 0.0044, 0.0044, "gunmetal", sides=5)
        for x, y, z in points[3::5]:
            mesh.limb((x, y, z), (x * 1.32, y + 0.010, z * 1.32),
                      0.004, 0.0016, "steel", sides=5)
    elif variant == "nail":
        for x, y, z in [(0.027, 0.501, 0.021), (-0.019, 0.572, 0.028),
                        (0.008, 0.634, -0.028), (0.030, 0.681, 0.013),
                        (-0.031, 0.728, 0.012), (0.005, 0.752, 0.030)]:
            mesh.limb((x, y, z), (x * 1.72, y + 0.009, z * 1.72), 0.006, 0.002, "steel", sides=5)


def baton(mesh, stun):
    length = 0.432 if stun else 0.586
    shaft(mesh, 0, length - 0.018, 0.023 if stun else 0.024, 0.016, "iron")
    grip(mesh, 0.157, 0.025, "strap")
    shaft(mesh, 0.164, 0.193, 0.027, 0.026, "gunmetal")
    if stun:
        shaft(mesh, 0.218, 0.401, 0.021, 0.021, "teal")
        mesh.box((0, 0.223, 0.019), (0.020, 0.031, 0.009), "roof_alt")
        shaft(mesh, 0.393, 0.417, 0.025, 0.025, "iron")
        for x in (-0.010, 0.010):
            shaft(mesh, 0.408, length, 0.005, 0.004, "steel", sides=6, x=x)
    else:
        shaft(mesh, length - 0.034, length, 0.020, 0.020, "gunmetal")
        shaft(mesh, 0.333, 0.343, 0.021, 0.021, "strap")


def crowbar(mesh):
    path = [(0, 0, 0), (0, 0.560, 0), (0.009, 0.642, 0),
            (0.047, 0.696, 0), (0.107, 0.710, 0), (0.154, 0.681, 0), (0.166, 0.635, 0)]
    for start, end in zip(path, path[1:]):
        mesh.limb(start, end, 0.015, 0.015, "roof_rim", sides=6)
    outline(mesh, [(-0.017, 0), (0.018, 0), (0.014, 0.065), (-0.012, 0.060)],
            -0.009, 0.009, "gunmetal", 0.08)
    outline(mesh, [(0.142, 0.681), (0.173, 0.675), (0.195, 0.624), (0.178, 0.616),
                   (0.167, 0.637), (0.164, 0.612), (0.148, 0.620)],
            -0.010, 0.010, "steel", 0.04)


def wrench(mesh):
    shape = [(-0.017, 0), (0.016, 0), (0.026, 0.205), (0.046, 0.232),
             (0.045, 0.288), (0.023, 0.300), (0.016, 0.269), (-0.015, 0.265),
             (-0.028, 0.296), (-0.046, 0.278), (-0.043, 0.223), (-0.023, 0.208)]
    outline(mesh, shape, -0.011, 0.013, "gunmetal", 0.06, "steel")
    outline(mesh, offset(chamfer(0.030, 0.147, 0.010), 0, 0.112),
            0.009, 0.015, "iron", 0.06)
    mesh.box((0, 0.230, 0.013), (0.043, 0.019, 0.015), "iron")
    for x in (-0.014, -0.007, 0, 0.007, 0.014):
        mesh.box((x, 0.229, 0.021), (0.003, 0.017, 0.002), "steel")


def pipe(mesh):
    sides = 10
    outer, inner, length = 0.025, 0.019, 0.675
    # Retain both open ends and round the thin lip without filling the bore.
    rim = .002
    rings = [(outer - rim, 0), (outer, rim), (outer, length - rim), (outer - rim, length),
             (inner + rim, length), (inner, length - rim), (inner, rim), (inner + rim, 0)]
    vertices = [(r * math.cos(math.tau * i / sides), y, r * math.sin(math.tau * i / sides))
                for r, y in rings for i in range(sides)]
    faces, colors = [], []
    band_colors = ("steel_edge", "gunmetal", "steel_edge", "steel_edge",
                   "steel_edge", "iron", "steel_edge", "steel_edge")
    for row, key in enumerate(band_colors):
        low, high = row * sides, ((row + 1) % len(rings)) * sides
        for i in range(sides):
            a, b = i, (i + 1) % sides
            faces.append((low + a, high + a, high + b, low + b))
            colors.append(key)
    mesh.add(vertices, faces, colors)
    for y in (0.019, length - 0.042):
        # The lip remains open at both ends.
        for side in range(sides):
            a = side * math.tau / sides
            b = (side + 1) * math.tau / sides
            r = outer * 1.08
            mesh.add([(r * math.cos(a), y, r * math.sin(a)),
                      (r * math.cos(a), y + 0.018, r * math.sin(a)),
                      (r * math.cos(b), y + 0.018, r * math.sin(b)),
                      (r * math.cos(b), y, r * math.sin(b))], [(0, 1, 2, 3)], "steel")


def chainsaw(mesh):
    body = offset(chamfer(0.204, 0.283, 0.038), 0, 0.222)
    outline(mesh, body, -0.108, 0.091, "roof", 0.12, "roof_alt")
    outline(mesh, offset(chamfer(0.157, 0.202, 0.025), 0, 0.251), 0.080, 0.114,
            "iron", 0.11)
    for y in (0.185, 0.205, 0.225, 0.245):
        mesh.box((-0.048, y, 0.114), (0.038, 0.009, 0.004), "gunmetal")
    tube(mesh, 0.026, 0.106, 0.122, "mustard", 10, 0.040, 0.251)
    grip(mesh, 0.115, 0.022)
    mesh.limb((0, 0.015, 0), (-0.060, 0.093, -0.050), 0.015, 0.017, "iron", sides=6)
    mesh.limb((0, 0.105, 0), (0.048, 0.137, 0.019), 0.019, 0.015, "strap", sides=6)
    for x in (-0.106, 0.106):
        mesh.limb((x * 0.8, 0.286, 0.034), (x, 0.270, 0.142), 0.011, 0.011, "strap", sides=6)
    mesh.limb((-0.106, 0.270, 0.142), (0.106, 0.270, 0.142), 0.011, 0.011, "strap", sides=6)
    blade = [(0.009, 0.304), (0.112, 0.314), (0.107, 0.714), (0.081, 0.752),
             (0.042, 0.756), (0.012, 0.728)]
    outline(mesh, blade, -0.016, 0.019, "iron", 0.06)
    outline(mesh, [(0.024, 0.324), (0.095, 0.325), (0.092, 0.711), (0.073, 0.737),
                   (0.048, 0.740), (0.026, 0.717)], 0.015, 0.022, "steel")
    for y in (0.378, 0.431, 0.484, 0.537, 0.590, 0.643, 0.696):
        for x in (0.010, 0.110):
            mesh.box((x, y, 0.005), (0.015, 0.019, 0.030), "gunmetal")


def bandage(mesh):
    roll_center = (0.024, 0.007, 0.027)
    roll_axis = Matrix.Rotation(math.pi / 2, 3, "Y")
    mesh.rings([(0, 0, -0.048, 0.026, 0.026), (0, 0, 0.048, 0.026, 0.026)],
               "cream", 12, roll_axis, roll_center)
    for x, radius, key in [(0.073, 0.020, "paper"), (0.074, 0.014, "cream"), (0.075, 0.007, "box_trim")]:
        mesh.limb((x - 0.001, 0.007, 0.027), (x, 0.007, 0.027),
                  radius, radius, key, sides=12)
    sheet = offset(chamfer(0.096, 0.081, 0.003), -0.029, -0.035)
    outline(mesh, sheet, 0, 0.005, "paper")
    mesh.box((-0.036, -0.039, 0.005), (0.028, 0.008, 0.002), "roof")
    mesh.box((-0.036, -0.039, 0.005), (0.008, 0.028, 0.002), "roof")


def cure(mesh):
    tube(mesh, 0.017, 0, 0.047, "teal", 10)
    mesh.rings([(0, 0, 0.046, 0.017, 0.017), (0, 0, 0.056, 0.009, 0.009),
                (0, 0, 0.062, 0.009, 0.009)], "glass_light", 10)
    tube(mesh, 0.011, 0.058, 0.069, "orange", 10)
    tube(mesh, 0.0175, 0.011, 0.038, "cream", 10)
    mesh.box((0, -0.0174, 0.024), (0.012, 0.001, 0.004), "leaf_dark")
    mesh.box((0, -0.0175, 0.024), (0.004, 0.001, 0.012), "leaf_dark")


def wood(mesh):
    for cx, cy, h, length, shade, yaw in [(-0.165, -0.058, 0.023, 0.892, "box_wood", -0.014),
                                         (0.009, 0.058, 0.023, 0.828, "box_light", 0.026),
                                         (0.052, 0.0, 0.066, 0.709, "crust", -0.128)]:
        sine, cosine = math.sin(yaw), math.cos(yaw)
        points = [(cx + x * cosine - y * sine, cy + x * sine + y * cosine)
                  for x, y in chamfer(length, 0.104, 0.006)]
        outline(mesh, points, h - 0.023, h + 0.023, shade, 0.025, shade, "box_wood")


def nails(mesh):
    outline(mesh, chamfer(0.085, 0.067, 0.008), 0, 0.024, "box_trim", 0.06)
    outline(mesh, chamfer(0.080, 0.063, 0.007), 0.021, 0.028, "paper", 0.05)
    outline(mesh, offset(chamfer(0.059, 0.047, 0.006), 0.021, 0.001),
            0.024, 0.030, "mustard", 0.07)
    for x, y, dx, dy in [(-0.019, -0.018, 0.041, 0.006),
                           (-0.013, 0.010, 0.044, 0.014), (0.007, -0.006, 0.044, -0.009)]:
        head = Vector((x, y, 0.032))
        tip = Vector((x + dx, y + dy, 0.031))
        neck = head.lerp(tip, 0.89)
        mesh.limb(head, neck, 0.0027, 0.0027, "gunmetal", sides=6)
        mesh.limb(neck, tip, 0.0027, 0.0004, "steel_edge", sides=6)
        mesh.limb(head.lerp(tip, -0.07), head, 0.006, 0.006, "steel", sides=7)


def test_token(mesh):
    outline(mesh, chamfer(0.083, 0.083, 0.014), 0, 0.040, "flashing", 0.11, "mustard")
    for x, y in [(-0.022, -0.021), (0.022, 0.021), (0, 0)]:
        tube(mesh, 0.006 if x else 0.009, 0.039, 0.042, "iron", 7, x, y)
    for x in (-0.014, 0.014):
        mesh.box((x, -x, 0.040), (0.008, 0.019, 0.002), "cream")


FOODS = {
    "raw_meat": ("Raw meat", lambda m: meat(m, False)),
    "grilled_meat": ("Grilled meat", lambda m: meat(m, True)),
    "raw_fish": ("Raw fish", lambda m: fish(m, False)),
    "grilled_fish": ("Grilled fish", lambda m: fish(m, True)),
    "raw_egg": ("Raw egg", lambda m: egg(m, False)),
    "boiled_egg": ("Boiled egg", lambda m: egg(m, True)),
    "raw_potato": ("Raw potato", lambda m: potato(m, False)),
    "baked_potato": ("Baked potato", lambda m: potato(m, True)),
    "fruit": ("Fruit", apple),
    "vegetable": ("Vegetable", carrot),
    "bread": ("Bread", bread),
    "rice": ("Rice", lambda m: grain_bag(m, False)),
    "flour": ("Flour", lambda m: grain_bag(m, True)),
    "instant_ramen": ("Instant ramen", ramen),
    "snack_chips": ("Chips", lambda m: sachet(m, 0.118, 0.181, 0.060, "orange", "roof", "mustard")),
    "chocolate_bar": ("Chocolate", chocolate),
    "canned_beans": ("Canned beans", lambda m: can(m, 0.038, 0.109, "tomato", "cream", "bean")),
    "canned_fruit": ("Canned fruit", lambda m: can(m, 0.044, 0.095, "mustard", "cream", "berries")),
    "canned_tuna": ("Canned tuna", lambda m: can(m, 0.042, 0.043, "teal", "cream", "fish")),
    "dev_food_ration": ("Food ration", lambda m: sachet(m, 0.155, 0.235, 0.048, "pack", "leaf_dark", "trim")),
}
DRINKS = {
    "dev_water_bottle": ("Bottled water", water_bottle),
    "dirty_water": ("Dirty water", lambda m: bottle(m, 0.041, 0.195, "pond", "box_trim", "celadon", 0.65)),
    "boiled_water": ("Boiled water", thermos),
    "milk": ("Milk", lambda m: carton(m, 0.078, 0.076, 0.212, "cream", "light_blue", "blue")),
    "juice": ("Juice", lambda m: carton(m, 0.055, 0.046, 0.112, "orange", "cream", "leaf")),
    "soda": ("Soda", lambda m: can(m, 0.033, 0.123, "roof_alt", "cream", "berry")),
    "energy_drink": ("Energy drink", lambda m: can(m, 0.028, 0.154, "iron", "mint", "bolt")),
    "coffee": ("Coffee", lambda m: can(m, 0.031, 0.085, "cocoa", "mustard", "bean")),
    "tea": ("Tea", tea_bottle),
    "alcohol": ("Liquor", lambda m: bottle(m, 0.047, 0.228, "bark", "iron", "paper", 0.62, True)),
}
MELEE = {
    "melee_kitchen_knife": ("Kitchen knife", kitchen_knife),
    "melee_hunting_knife": ("Hunting knife", hunting_knife),
    "melee_machete": ("Machete", machete),
    "melee_katana": ("Katana", katana),
    "melee_sickle": ("Sickle", sickle),
    "melee_spear": ("Spear", spear),
    "melee_hatchet": ("Hatchet", lambda m: axe(m, False)),
    "melee_fire_axe": ("Fire axe", lambda m: axe(m, True)),
    "melee_hammer": ("Hammer", hammer),
    "melee_sledgehammer": ("Sledgehammer", sledgehammer),
    "melee_pickaxe": ("Pickaxe", pickaxe),
    "melee_shovel": ("Shovel", shovel),
    "melee_chainsaw": ("Chainsaw", chainsaw),
    "melee_crowbar": ("Crowbar", crowbar),
    "melee_wrench": ("Wrench", wrench),
    "dev_melee_pipe": ("Steel pipe", pipe),
    "melee_baton": ("Baton", lambda m: baton(m, False)),
    "melee_stun_baton": ("Stun baton", lambda m: baton(m, True)),
    "melee_wooden_bat": ("Wooden bat", lambda m: bat(m, "wood")),
    "melee_metal_bat": ("Metal bat", lambda m: bat(m, "metal")),
    "melee_nail_bat": ("Nail bat", lambda m: bat(m, "nail")),
    "melee_barbed_wire_bat": ("Barbed wire bat", lambda m: bat(m, "barbed")),
}
SUPPLIES = {
    "dev_bandage": ("Bandage", bandage),
    "dev_cure": ("Antidote", cure),
    "dev_wood": ("Lumber", wood),
    "dev_nails": ("Nails", nails),
    "dev_test_item": ("Test item", test_token),
}
SHEETS = (
    ("01_food.png", "Food", FOODS, 5),
    ("02_drinks.png", "Drinks", DRINKS, 5),
    ("03_melee.png", "Melee weapons", MELEE, 6),
    ("04_supplies.png", "Medical and building supplies", SUPPLIES, 3),
)
MODELS = {item_id: builder for _, _, group, _ in SHEETS for item_id, (_, builder) in group.items()}


def bounds(points):
    return (
        Vector(tuple(min(point[i] for point in points) for i in range(3))),
        Vector(tuple(max(point[i] for point in points) for i in range(3))),
    )


def export_all(directory):
    directory.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    bpy.ops.object.select_all(action="DESELECT")
    palette = material("Style A item palette", (1, 1, 1, 1), vertex_colors=True)
    metal = material("Weathered steel", (1, 1, 1, 1), vertex_colors=True, metallic=.16)
    bare_metal = {"dev_melee_pipe", "melee_crowbar", "melee_wrench"}
    for item_id, builder in MODELS.items():
        parts = MeshParts()
        builder(parts)
        if item_id in MELEE:
            # Blender +Z exports as glTF +Y. Keep the butt's centre at the origin.
            # Shovel/crowbar curves can project just behind the drawn butt plane.
            parts.vertices = [WEAPON_EXPORT_ROTATION @ p for p in parts.vertices]
        obj = mesh_object(item_id, parts, metal if item_id in bare_metal else palette)
        polish_mesh(obj, budget_fraction=.78)
        if item_id not in MELEE:
            low, high = bounds([vertex.co for vertex in obj.data.vertices])
            origin = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
            for vertex in obj.data.vertices:
                vertex.co -= origin
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        result = bpy.ops.export_scene.gltf(filepath=str(directory / f"{item_id}.glb"),
                                           export_format="GLB", use_selection=True,
                                           export_texcoords=False, export_animations=False)
        if result != {"FINISHED"}:
            raise RuntimeError(f"Export failed for {item_id}: {result}")
        bpy.data.objects.remove(obj, do_unlink=True)


def import_item(directory, item_id):
    prior = set(bpy.context.scene.objects)
    result = bpy.ops.import_scene.gltf(filepath=str(directory / f"{item_id}.glb"))
    added = set(bpy.context.scene.objects) - prior
    if result != {"FINISHED"} or len(added) != 1:
        raise RuntimeError(f"{item_id}: import must produce one mesh node, got {len(added)} objects")
    obj = added.pop()
    if obj.type != "MESH" or obj.matrix_world != Matrix.Identity(4):
        raise RuntimeError(f"{item_id}: expected one mesh with identity transform")
    return obj


def verify_models(directory):
    paths = set(path.stem for path in directory.glob("*.glb"))
    if paths != set(MODELS):
        raise RuntimeError(f"GLB set mismatch: missing {set(MODELS) - paths}, extra {paths - set(MODELS)}")
    triangles = 0
    for item_id in sorted(MODELS):
        obj = import_item(directory, item_id)
        data = obj.data
        low, high = bounds([vertex.co for vertex in data.vertices])
        size = high - low
        data.calc_loop_triangles()
        faces = len(data.loop_triangles)
        if len(data.materials) != 1 or len(data.color_attributes) != 1 or data.uv_layers:
            raise RuntimeError(f"{item_id}: expected one material, one vertex palette and no UVs")
        if faces <= 0 or not all(0.005 < axis < 2.0 for axis in size):
            raise RuntimeError(f"{item_id}: invalid bounds {size} or triangle count {faces}")
        if item_id in MELEE:
            if not (-0.016 <= low.z <= 0.006 and size.z > max(size.x, size.y)):
                raise RuntimeError(f"{item_id}: butt origin or +Y GLB weapon axis is invalid, {low}, {size}")
        elif abs(low.z) > 0.00001 or abs(high.x + low.x) > 0.00001 or abs(high.y + low.y) > 0.00001:
            raise RuntimeError(f"{item_id}: expected a centered ground origin")
        triangles += faces
        # Reimport is Blender XYZ; print the delivered Godot/glTF XYZ order.
        print(f"ITEM {item_id:24s}  {size.x:.3f} x {size.z:.3f} x {size.y:.3f} m  {faces:4d} triangles")
        bpy.data.objects.remove(obj, do_unlink=True)
    print(f"VERIFIED {len(MODELS)} GLBs, {triangles} triangles total")


def add_text(scene, body, position, size, ink, align="CENTER"):
    font = bpy.data.curves.new(body, "FONT")
    font.body = body
    font.align_x, font.align_y, font.size = align, "CENTER", size
    font.materials.append(ink)
    obj = bpy.data.objects.new(body, font)
    scene.collection.objects.link(obj)
    obj.location = position


def render_sheet(directory, destination, title, items, columns):
    old = bpy.context.scene
    scene = bpy.data.scenes.new(title)
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(old)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("Ambient")
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.34, 0.41, 0.48, 1)
    background.inputs["Strength"].default_value = 0.28

    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    camera.location = (0, -8, 15)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 8.45
    point_at(camera, (0, 0, 0))
    scene.camera = camera
    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy, sun.angle, sun.color = 2.45, math.radians(15), (1.0, 0.89, 0.75)
    key = bpy.data.objects.new("Sun", sun)
    scene.collection.objects.link(key)
    key.location = (-5.5, -6.8, 8.6)
    point_at(key, (0, 0, 0))
    area_light(scene.collection, "Sky fill", (3.5, -3.8, 6), 650, 7, (0.77, 0.86, 1), (0, 0, 0))
    area_light(scene.collection, "Rim bounce", (1, 6, 5.4), 480, 6, (0.84, 0.93, 1), (0, 0, 0))

    palette = material("Display palette", (1, 1, 1, 1), vertex_colors=True)
    ink = material("Dark lettering", color("text"))
    backdrop = MeshParts()
    backdrop.box((0, 0, -0.072), (50, 50, 0.1), "backdrop")
    mesh_object("Backdrop", backdrop, palette)

    rows = math.ceil(len(items) / columns)
    pitch_x = 7.56 / columns
    pitch_y = min(1.63, 4.25 / rows)
    top = 2.18 - pitch_y / 2
    add_text(scene, title, (-3.75, 2.38, 0.004), 0.28, ink, "LEFT")
    add_text(scene, "LAST HAVEN  /  STYLE A", (3.75, 2.39, 0.003), 0.122, ink, "RIGHT")
    for index, (item_id, (label, _)) in enumerate(items.items()):
        row, column = divmod(index, columns)
        in_row = min(columns, len(items) - row * columns)
        x = (column - (in_row - 1) / 2) * pitch_x
        y = top - row * pitch_y
        tray = MeshParts()
        outline(tray, offset(chamfer(pitch_x - 0.073, pitch_y - 0.065, 0.063), x, y),
                -0.034, 0.010, "stone", 0.02, "tray")
        mesh_object(f"Tray {index + 1}", tray, palette)
        add_text(scene, label, (x, y - pitch_y * 0.379, 0.013), 0.116, ink)

        obj = import_item(directory, item_id)
        if item_id in MELEE:
            rotation = Matrix.Rotation(-math.pi / 2 + 0.40, 3, "Z") @ WEAPON_EXPORT_ROTATION.inverted()
        elif item_id == "dev_wood":
            rotation = Matrix.Rotation(0.22, 3, "Z")
        else:
            rotation = Matrix.Rotation(-0.22, 3, "Z")
        low, high = bounds([rotation @ vertex.co for vertex in obj.data.vertices])
        size = high - low
        # Display sheets frame each object for inspection; the GLBs keep their metre scale.
        scale = min(pitch_x * 0.78 / size.x, pitch_y * 0.56 / (size.y + size.z * 0.56))
        obj.rotation_mode = "XYZ"
        obj.rotation_euler = rotation.to_euler()
        obj.scale = (scale,) * 3
        obj.location = (x - (low.x + high.x) / 2 * scale,
                        y + pitch_y * 0.105 - (low.y + high.y) / 2 * scale - size.z * 0.11 * scale,
                        0.011 - low.z * scale)

    scene.render.filepath = str(destination)
    if bpy.ops.render.render(write_still=True) != {"FINISHED"}:
        raise RuntimeError(f"Render failed for {destination}")


def verify_sheets(directory):
    for filename, _, _, _ in SHEETS:
        # PNG signature and IHDR carry the dimensions without loading graphics again.
        with (directory / filename).open("rb") as stream:
            header = stream.read(24)
        dimensions = (int.from_bytes(header[16:20], "big"), int.from_bytes(header[20:24], "big"))
        if not header.startswith(b"\x89PNG\r\n\x1a\n") or dimensions != (WIDTH, HEIGHT):
            raise RuntimeError(f"{filename}: invalid PNG or dimensions {dimensions}")
        print(f"VERIFIED {filename} {WIDTH}x{HEIGHT}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "assets/models/style_a/items")
    parser.add_argument("--renders", type=Path, default=ROOT / "art/samples/assets_style_a_items")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    definitions = {
        re.search(r'^definition_id = "([a-z0-9_]+)"$', path.read_text(encoding="utf8"), re.M)[1]
        for path in (ROOT / "resources/definitions/items").glob("*.tres")
    }
    if definitions != set(MODELS) or len(MODELS) != sum(len(group) for _, _, group, _ in SHEETS):
        raise RuntimeError(f"Item catalog mismatch: missing {definitions - set(MODELS)}, extra {set(MODELS) - definitions}")
    if not args.verify_only:
        args.renders.mkdir(parents=True, exist_ok=True)
        (args.renders / ".gdignore").touch()
        export_all(args.out)
    verify_models(args.out)
    if not args.verify_only:
        for filename, title, group, columns in SHEETS:
            render_sheet(args.out, args.renders / filename, title, group, columns)
    verify_sheets(args.renders)


if __name__ == "__main__":
    main()
