"""Build and check the LAST HAVEN style comparison in Blender 5.3.

From the repository root in PowerShell:
  & "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/style_samples.py -- --out art/samples/style_2026-11-29

Add --verify-only to check existing PNGs and reimport the fifteen GLBs.
Every mesh and surface is generated here using Blender and its bundled NumPy.
"""

import argparse
import json
import math
import random
import struct
import sys
import time
import zlib
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector


WIDTH, HEIGHT = 1600, 900
GRID_M = 1.0  # data/tuning/building_settings.tres, grid_module_m
WALL_HEIGHT_M, WALL_THICKNESS_M = 2.6, 0.2
FIGURE_HEIGHT_M = 1.75
TEXTURE_SIZE = 256
RENDER_SECONDS_LIMIT = 60
STYLES = {"a": "lowpoly", "b": "semireal", "c": "toon"}
ASSETS = {
    "house": (-1.82, 1.16, 0),
    "npc": (-1.42, -2.13, 0),
    "zombie": (1.05, -2.26, 0),
    "tree": (2.55, 1.18, 0),
    "storage_box": (2.54, -0.86, 0),
}
KEY_DIRECTION = Vector((-0.55, -0.68, 0.86)).normalized()
TONES = (0.42, 0.72, 1.0)
TONE_CUTS = (0.14, 0.58)
OUTLINE_WIDTHS = {"house": 0.030, "npc": 0.014, "zombie": 0.014, "tree": 0.032, "storage_box": 0.021}
GROUND_SURFACES = {"grass", "grass_dark", "grass_light", "path", "path_edge"}

# Per-style sRGB swatches and the semi-real surface family.
SWATCHES = {
    "backdrop": ("b2bdb6", "a2aaa2", "aec4c5", None),
    "earth_cut": ("78604b", "675746", "816250", "soil"),
    "grass": ("86945e", "747a50", "8bb961", "grass"),
    "grass_dark": ("778652", "626b48", "71a556", "grass"),
    "grass_light": ("9ca36a", "82835a", "a7cb71", "grass"),
    "blade": ("647e48", "6f7854", "598e4b", None),
    "blade_tip": ("acb170", "a09a6b", "b4d775", None),
    "path": ("c9a780", "a99170", "e2b77f", "soil"),
    "path_edge": ("b5956f", "968060", "cfa873", "soil"),
    "stone": ("999589", "8e8b7f", "bcb3a1", "stone"),
    "foundation": ("888579", "7e796b", "9c9287", "stone"),
    "wall": ("d3b47d", "9c8063", "f2d998", "brick"),
    "gable": ("dfc896", "92897a", "f7e2af", "wood"),
    "trim": ("f1d9a9", "a99b82", "fff0bf", "wood"),
    "roof": ("a75038", "465151", "d6673f", "roof"),
    "roof_alt": ("b85d40", "505a58", "e37849", "roof"),
    "roof_rim": ("71382e", "3e4543", "8f3f35", "roof"),
    "flashing": ("515a55", "505650", "494951", "roof"),
    "door": ("4b7770", "546b62", "277e7e", "wood"),
    "door_light": ("5c8d7f", "61786c", "429f98", "wood"),
    "glass": ("4e6e73", "596d70", "4b8192", None),
    "glass_light": ("8bb3b5", "879a98", "b2e3dc", None),
    "iron": ("424845", "4c4c43", "3b4849", "roof"),
    "brass": ("d9ae69", "a69058", "f2c55b", "roof"),
    "bark": ("765037", "635143", "89583b", "bark"),
    "bark_dark": ("583d2d", "4d4033", "63412f", "bark"),
    "leaf": ("547f54", "52654a", "4b995c", "grass"),
    "leaf_light": ("779855", "697951", "73b85e", "grass"),
    "leaf_dark": ("416c4a", "425441", "347549", "grass"),
    "box_wood": ("a9784d", "7e644c", "bd8551", "wood"),
    "box_light": ("c08d57", "907454", "dba65f", "wood"),
    "box_trim": ("755237", "574c3c", "774e42", "wood"),
    "boot": ("554437", "49413a", "5b4140", "cloth"),
    "sole": ("343635", "373935", "3c3541", None),
    "pants": ("525d65", "545f5c", "465771", "cloth"),
    "jacket": ("b77a43", "987655", "df9245", "cloth"),
    "jacket_light": ("d19a56", "a78b64", "f0b056", "cloth"),
    "strap": ("474f47", "515149", "4c5249", "cloth"),
    "pack": ("677650", "62694f", "628257", "cloth"),
    "skin": ("ca9273", "b28b74", "e0a07c", None),
    "skin_light": ("daaa88", "c09b80", "edb58c", None),
    "hair": ("44392e", "4a4036", "554043", None),
    "eye": ("352e31", "342f2e", "353047", None),
    "eye_light": ("e9d7ba", "d3cabc", "f6e3cb", None),
    "z_skin": ("98a17d", "888e75", "a0bb87", None),
    "z_skin_dark": ("757b65", "6f7564", "739474", None),
    "z_shirt": ("876777", "79686a", "a96d8b", "cloth"),
    "z_shirt_dark": ("63505d", "625557", "775675", "cloth"),
    "z_pants": ("6d735a", "646754", "777c57", "cloth"),
}


def srgb_hex(value):
    """Read an sRGB swatch as three normalized channels."""
    return np.array([int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def linear_color(rgb):
    """Convert sRGB channels to Blender scene-linear values."""
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def texture_fields():
    """Create seamless height and tint fields for the semi-real materials."""
    rng = np.random.default_rng(291126)
    u, v = np.meshgrid(np.arange(TEXTURE_SIZE) / TEXTURE_SIZE,
                       np.arange(TEXTURE_SIZE) / TEXTURE_SIZE)

    def noise(x, y):
        samples = rng.random((y, x))
        px, py = u * x, v * y
        ix, iy = px.astype(int), py.astype(int)
        fx, fy = px - ix, py - iy
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        left = samples[iy, ix] * (1 - fy) + samples[(iy + 1) % y, ix] * fy
        right = samples[iy, (ix + 1) % x] * (1 - fy) + samples[(iy + 1) % y, (ix + 1) % x] * fy
        return left * (1 - fx) + right * fx

    fine = rng.random(u.shape)
    coarse, medium = noise(5, 5), noise(18, 16)
    knots = noise(8, 3)
    grain = np.sin(2 * math.pi * (u * 28 + knots * 1.65 + noise(13, 4) * 0.8))
    fibers = 0.45 * grain + 0.55 * noise(61, 6)
    # An even row count keeps the half-brick offset continuous across UV tiles.
    row = np.floor(v * 10).astype(int)
    shifted = u * 4 + (row % 2) * 0.5
    col = np.floor(shifted).astype(int) % 4
    edge = np.minimum(np.abs((shifted + 0.5) % 1 - 0.5) * 2.5,
                      np.abs((v * 10 + 0.5) % 1 - 0.5))
    raised = np.clip((edge + (medium - 0.5) * 0.035 - 0.045) / 0.035, 0, 1)
    brick_variation = rng.uniform(0.72, 1.20, (10, 4))[row, col]
    weave = (np.sin(2 * math.pi * u * 61) + np.sin(2 * math.pi * v * 58)) / 2
    return {
        "brick": (raised * (brick_variation + 0.11 * fine), raised * 0.65 + fine * 0.05),
        "wood": (0.92 + 0.17 * fibers + 0.13 * knots, fibers * 0.48 + fine * 0.10),
        "bark": (0.80 + 0.40 * fibers + 0.26 * knots, fibers * 0.58 + fine * 0.17),
        "soil": (0.77 + 0.19 * coarse + 0.16 * medium + 0.21 * fine, medium * 0.38 + fine * 0.12),
        "grass": (0.80 + 0.28 * coarse + 0.18 * medium + 0.14 * fine, medium * 0.32 + fine * 0.10),
        "stone": (0.79 + 0.29 * coarse + 0.20 * medium + 0.14 * fine, medium * 0.36 + fine * 0.16),
        "roof": (0.82 + 0.26 * coarse + 0.14 * medium + 0.16 * fine, medium * 0.26 + fine * 0.16),
        "cloth": (0.90 + 0.12 * coarse + 0.07 * fine + 0.08 * weave, weave * 0.11 + fine * 0.07),
    }


def packed_image(name, rgb, is_data=False):
    """Pack the generated pixels inside Blender for the glTF exporter."""
    image = bpy.data.images.new(name, width=TEXTURE_SIZE, height=TEXTURE_SIZE, alpha=False)
    if is_data:
        image.colorspace_settings.name = "Non-Color"
    rgba = np.ones((TEXTURE_SIZE, TEXTURE_SIZE, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(rgb, 0, 1)
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    return image


def make_materials(style):
    """Build flat, textured PBR, or three-tone illustration materials."""
    fields = texture_fields() if style == "b" else {}
    normal_maps = {}
    materials = {}
    for name, (a, b, c, family) in SWATCHES.items():
        swatch = srgb_hex({"a": a, "b": b, "c": c}[style])
        color = (*linear_color(swatch), 1.0)
        material = bpy.data.materials.new(name)
        material.diffuse_color = color
        nodes, links = material.node_tree.nodes, material.node_tree.links
        shader = nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = 0.87
        if name in {"glass", "glass_light", "brass", "iron"}:
            shader.inputs["Roughness"].default_value = 0.30
            shader.inputs["Metallic"].default_value = 0.35 if name in {"brass", "iron"} else 0.05
        if style == "b" and family:
            tint, height = fields[family]
            albedo = tint[:, :, None] * swatch
            if family == "brick":
                mortar = np.array([0.49, 0.46, 0.39])
                albedo += (1 - np.clip((height - 0.05) / 0.60, 0, 1))[:, :, None] * mortar
            color_node = nodes.new("ShaderNodeTexImage")
            color_node.image = packed_image(name + "_albedo", albedo)
            links.new(color_node.outputs["Color"], shader.inputs["Base Color"])
            if family not in normal_maps:
                dx = (np.roll(height, 1, axis=1) - np.roll(height, -1, axis=1)) * 0.66
                dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) * 0.66
                length = np.sqrt(dx * dx + dy * dy + 1)
                normal_maps[family] = packed_image(
                    family + "_normal", np.dstack((dx / length, dy / length, 1 / length)) * 0.5 + 0.5,
                    is_data=True,
                )
            normal_image = nodes.new("ShaderNodeTexImage")
            normal_image.image = normal_maps[family]
            normal_map = nodes.new("ShaderNodeNormalMap")
            normal_map.inputs["Strength"].default_value = 0.40
            links.new(normal_image.outputs["Color"], normal_map.inputs["Color"])
            links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
        if style == "c" and name != "backdrop":
            # Explicit directional bands give the same thresholds on every model.
            if name in GROUND_SURFACES:
                diffuse = nodes.new("ShaderNodeBsdfDiffuse")
                diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
                lighting = nodes.new("ShaderNodeShaderToRGB")
                links.new(diffuse.outputs["BSDF"], lighting.inputs["Shader"])
                luminance = nodes.new("ShaderNodeRGBToBW")
                links.new(lighting.outputs["Color"], luminance.inputs["Color"])
                intensity = nodes.new("ShaderNodeMath")
                intensity.operation = "MULTIPLY"
                intensity.inputs[1].default_value = 0.52
                links.new(luminance.outputs["Val"], intensity.inputs[0])
                signal = intensity.outputs["Value"]
                cuts = (0.40, 0.68)
            else:
                geometry = nodes.new("ShaderNodeNewGeometry")
                dot = nodes.new("ShaderNodeVectorMath")
                dot.operation = "DOT_PRODUCT"
                dot.inputs[1].default_value = KEY_DIRECTION
                links.new(geometry.outputs["Normal"], dot.inputs[0])
                signal = dot.outputs["Value"]
                cuts = TONE_CUTS
            ramp = nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.interpolation = "CONSTANT"
            stops = [ramp.color_ramp.elements[0], ramp.color_ramp.elements[1]]
            stops[1].position = cuts[0]
            stops.append(ramp.color_ramp.elements.new(cuts[1]))
            for stop, tone in zip(stops, TONES):
                stop.color = (*(np.array(color[:3]) * tone), 1)
            links.new(signal, ramp.inputs["Fac"])
            emission = nodes.new("ShaderNodeEmission")
            links.new(ramp.outputs["Color"], emission.inputs["Color"])
            links.new(emission.outputs["Emission"], nodes.get("Material Output").inputs["Surface"])
        materials[name] = material
    if style == "c":
        ink = bpy.data.materials.new("contour_ink")
        ink.diffuse_color = (*linear_color(srgb_hex("302939")), 1)
        ink.use_backface_culling = True
        nodes, links = ink.node_tree.nodes, ink.node_tree.links
        emission = nodes.new("ShaderNodeEmission")
        emission.inputs["Color"].default_value = ink.diffuse_color
        links.new(emission.outputs["Emission"], nodes.get("Material Output").inputs["Surface"])
        materials["contour_ink"] = ink
    return materials


class MeshParts:
    """Collect modeled pieces into one mesh, retaining UVs and face materials."""

    def __init__(self, style, outline_width=0):
        self.style = style
        self.outline_width = outline_width if style == "c" else 0
        self.vertices = []
        self.faces = []
        self.material_keys = []
        self.smooth = []

    def add(self, vertices, faces, material, smooth=False, closed=False):
        offset = len(self.vertices)
        self.vertices.extend(vertices)
        self.faces.extend(tuple(i + offset for i in face) for face in faces)
        self.material_keys.extend([material] * len(faces))
        self.smooth.extend([smooth and self.style == "b"] * len(faces))
        if closed and self.outline_width and material != "wall":
            extent = min(max(v[axis] for v in vertices) - min(v[axis] for v in vertices)
                         for axis in range(3))
            if extent >= 0.077:
                self.add_outline(vertices, faces, min(self.outline_width, extent * 0.115))

    def add_outline(self, vertices, faces, width):
        # Reversed faces show the expanded hull only around the solid. The
        # single-sided ink material keeps this border portable in glTF.
        normals = [Vector((0, 0, 0)) for vertex in vertices]
        for face in faces:
            a, b, c = (vertices[index] for index in face[:3])
            normal = (b - a).cross(c - a).normalized()
            for index in face:
                normals[index] += normal
        outline = [vertex + width * normal.normalized() for vertex, normal in zip(vertices, normals)]
        for vertex in outline:
            vertex.z = max(0, vertex.z)
        self.add(outline, [tuple(reversed(face)) for face in faces], "contour_ink")

    def box(self, center, dimensions, material, rotation=None):
        x, y, z = (extent / 2 for extent in dimensions)
        points = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                  (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        if rotation is not None:
            points = [rotation @ Vector(point) for point in points]
        vertices = [Vector(center) + Vector(point) for point in points]
        self.add(vertices, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4),
                            (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], material, closed=True)

    def rings(self, profiles, material, sides=8, rotation=None, origin=(0, 0, 0), smooth=True):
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
        self.add(points, faces, material, smooth, closed=True)

    def limb(self, start, end, width_start, width_end, material, depth=0.90, sides=8):
        offset = Vector(end) - Vector(start)
        self.rings([(0, 0, 0, width_start, width_start * depth),
                    (0, 0, offset.length, width_end, width_end * depth)], material,
                   sides, offset.to_track_quat("Z", "Y"), start)

    def oval(self, center, radii, material, sides=9):
        """Add a faceted ellipsoid with vertices at the vertical extrema."""
        x, y, z = radii
        latitudes = 7 if self.style == "b" else 5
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
        self.add([Vector(center) + Vector(vertex) for vertex in vertices], faces, material,
                 smooth=True, closed=True)

    def finish(self, name, materials, collection, location=(0, 0, 0)):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        keys = list(dict.fromkeys(self.material_keys))
        indices = {key: index for index, key in enumerate(keys)}
        for key in keys:
            mesh.materials.append(materials[key])
        uv = mesh.uv_layers.new(name="UVMap").uv
        for poly, key, smooth in zip(mesh.polygons, self.material_keys, self.smooth):
            poly.material_index = indices[key]
            poly.use_smooth = smooth
            normal = poly.normal
            # House surfaces tile in meters. Horizontal roof, leaf and ground
            # planes use XY, and upright pieces keep grain along Z.
            dominant = max(range(3), key=lambda axis: abs(normal[axis]))
            axes = ((1, 2), (0, 2), (0, 1))[dominant]
            if key in {"box_wood", "box_light"}:
                axes = axes[::-1]
            scale = 2.8 if key in FIGURE_MATERIALS else 1.0
            for loop_index in poly.loop_indices:
                co = mesh.vertices[mesh.loops[loop_index].vertex_index].co
                uv[loop_index].vector = (co[axes[0]] * scale, co[axes[1]] * scale)
        obj = bpy.data.objects.new(name, mesh)
        obj.location = location
        collection.objects.link(obj)
        return obj


FIGURE_MATERIALS = {"boot", "sole", "pants", "jacket", "jacket_light", "strap", "pack",
                    "skin", "skin_light", "hair", "eye", "eye_light", "z_skin", "z_skin_dark",
                    "z_shirt", "z_shirt_dark", "z_pants"}


def make_house(mesh):
    """Model a four-by-three-module cottage with recessed openings."""
    half_w, half_d = 2 * GRID_M, 1.5 * GRID_M
    wall = WALL_THICKNESS_M
    eave = WALL_HEIGHT_M
    front = -half_d
    side_span = 2 * (half_d - wall)
    mesh.box((0, 0, 0.09), (4.14, 3.13, 0.18), "foundation")
    mesh.box((0, half_d - wall / 2, eave / 2), (2 * half_w, wall, eave), "wall")
    mesh.box((-half_w + wall / 2, 0, eave / 2), (wall, side_span, eave), "wall")

    # Each opening is surrounded by four segments of the structural wall.
    def wall_with_opening(width, center, opening_w, bottom, top, fixed, side=False, offset=0):
        left, right = center - opening_w / 2, center + opening_w / 2
        pieces = [(-width / 2, left, 0, eave), (right, width / 2, 0, eave),
                  (left, right, 0, bottom), (left, right, top, eave)]
        for a, b, low, high in pieces:
            if high > low:
                mid, z = offset + (a + b) / 2, (low + high) / 2
                position = (fixed, mid, z) if side else (mid, fixed, z)
                size = (wall, b - a, high - low) if side else (b - a, wall, high - low)
                mesh.box(position, size, "wall")

    # Front door plus window. Split the front wall at their shared jamb span.
    wall_with_opening(1.8, 0.03, 0.88, 0.15, 2.17, front + wall / 2)
    for shift, center in ((-1.45, 0.02), (1.45, 0.11)):
        wall_with_opening(1.10, center, 0.76, 1.08, 1.91, front + wall / 2, offset=shift)
    wall_with_opening(side_span, -0.15, 0.83, 1.04, 1.90, half_w - wall / 2, side=True)

    # Timber frames and angular highlights on dark glass.
    for center, side in ((-1.43, False), (1.56, False), (-0.15, True)):
        rotation = Matrix.Rotation(math.pi / 2, 3, "Z") if side else None
        depth = -half_w if side else front

        def window_box(u, v, z, dimensions, key):
            xy = Vector((center + u, depth + v, z))
            mesh.box(rotation @ xy if side else xy, dimensions, key, rotation)

        window_box(0, 0.045, 1.49, (0.80, 0.055, 0.88), "glass")
        for offset in (-0.42, 0.42):
            window_box(offset, -0.025, 1.49, (0.070, 0.15, 0.94), "trim")
        for height in (1.05, 1.94):
            window_box(0, -0.025, height, (0.92, 0.15, 0.067), "trim")
        window_box(0, 0.004, 1.49, (0.044, 0.10, 0.86), "trim")
        window_box(0, 0.004, 1.49, (0.82, 0.10, 0.046), "trim")
        window_box(-0.23, 0.013, 1.71, (0.20, 0.012, 0.15), "glass_light")
        window_box(0, -0.090, 1.026, (0.98, 0.23, 0.071), "stone")

    mesh.box((0.03, front + 0.015, 1.154), (0.91, 0.11, 2.02), "door")
    for x in (-0.45, 0.51):
        mesh.box((x, front - 0.026, 1.17), (0.082, 0.16, 2.10), "trim")
    mesh.box((0.03, front - 0.03, 2.22), (1.05, 0.16, 0.092), "trim")
    for z in (0.54, 1.48):
        mesh.box((0.03, front - 0.05, z), (0.72, 0.028, 0.56), "door_light")
        for x in (-0.10, 0.16):
            mesh.box((x, front - 0.068, z), (0.018, 0.017, 0.56), "door")
    mesh.box((0.32, front - 0.075, 1.04), (0.095, 0.038, 0.15), "iron")
    mesh.limb((0.32, front - 0.12, 1.055), (0.24, front - 0.12, 1.055),
              0.023, 0.023, "brass", sides=6)
    mesh.box((0.03, front - 0.16, 0.095), (1.23, 0.55, 0.19), "stone")
    for x in (-1.93, 1.93):
        mesh.box((x, front - 0.016, 1.38), (0.125, 0.085, 2.40), "trim")
    # Porch light set against the wall between the front door and window.
    mesh.box((0.71, front - 0.04, 2.03), (0.14, 0.11, 0.29), "iron")
    mesh.box((0.71, front - 0.11, 2.015), (0.093, 0.085, 0.16), "brass")

    ridge = eave + 1.04
    for x, reverse in ((-half_w, True), (half_w, False)):
        points = [(x, -half_d, eave), (x, half_d, eave), (x, 0, ridge)]
        mesh.add(points, [(2, 1, 0) if reverse else (0, 1, 2)], "gable")
    overhang = 0.25
    roof_width, roof_run = 2 * half_w + 2 * overhang, half_d + overhang
    pitch = math.atan2(ridge - eave, half_d)
    roof_length = roof_run / math.cos(pitch)
    for side in (-1, 1):
        rot = Matrix.Rotation(-side * pitch, 3, "X")
        center_z = ridge - math.tan(pitch) * roof_run / 2
        for i in range(10):
            x = -roof_width / 2 + roof_width * (i + 0.5) / 10
            mesh.box((x, side * roof_run / 2, center_z), (roof_width / 10 - 0.012, roof_length, 0.09),
                     "roof_alt" if i in {1, 4, 7} else "roof", rot)
            if i:
                mesh.box((x - roof_width / 20, side * roof_run / 2, center_z + 0.047),
                         (0.026, roof_length * 0.988, 0.050), "roof_rim", rot)
        for x in (-roof_width / 2, roof_width / 2):
            mesh.box((x, side * roof_run / 2, center_z - 0.025), (0.09, roof_length, 0.16), "roof_rim", rot)
        mesh.box((0, side * roof_run, ridge - math.tan(pitch) * roof_run),
                 (roof_width + 0.05, 0.10, 0.14), "roof_rim")
    mesh.limb((-2.31, 0, ridge + 0.025), (2.31, 0, ridge + 0.025), 0.075, 0.075, "roof_rim")
    mesh.box((-1.17, 0.64, 3.36), (0.40, 0.47, 1.12), "wall")
    mesh.box((-1.17, 0.64, 3.93), (0.52, 0.57, 0.13), "flashing")
    mesh.box((-1.17, 0.64, 4.003), (0.29, 0.34, 0.024), "iron")


def make_figure(mesh, zombie):
    """Build a standing human silhouette and a stooped variant of equal stature."""
    pants = "z_pants" if zombie else "pants"
    skin = "z_skin" if zombie else "skin"
    shirt = "z_shirt" if zombie else "jacket"
    cuff = "z_shirt_dark" if zombie else "jacket_light"
    for sign in (-1, 1):
        x = sign * (0.128 if zombie else 0.108)
        foot_y = 0.025 * sign
        mesh.box((x, foot_y - 0.052, 0.026), (0.146, 0.255, 0.052), "sole")
        mesh.rings([(x, foot_y - 0.05, 0.047, 0.074, 0.125),
                    (x, foot_y - 0.022, 0.095, 0.073, 0.110),
                    (x, foot_y + 0.018, 0.185, 0.066, 0.068)], "boot")
        mesh.rings([(x, foot_y + 0.022, 0.151, 0.062, 0.062),
                    (x, 0.045 if zombie else 0.012, 0.39, 0.068, 0.071),
                    (x * 0.94, -0.035 if zombie else -0.009, 0.55, 0.086, 0.083),
                    (x * 0.82, 0.075 if zombie else 0.035, 0.80, 0.100, 0.105),
                    (x * 0.66, 0.061 if zombie else 0.018, 0.895, 0.095, 0.097)], pants)
        if zombie and sign == 1:
            mesh.add([(0.090, -0.109, 0.57), (0.168, -0.115, 0.59), (0.182, -0.121, 0.55),
                      (0.157, -0.114, 0.525), (0.107, -0.112, 0.547)], [(4, 3, 2, 1, 0)], skin)
    shift = -0.122 if zombie else 0
    mesh.rings([(0, 0.045 if zombie else 0.012, 0.805, 0.179, 0.109),
                (0, 0.030 if zombie else 0.009, 0.960, 0.179, 0.111),
                (0, shift * 0.52, 1.140, 0.200, 0.128),
                (0, shift, 1.310 if zombie else 1.35, 0.226, 0.123),
                (0, shift - 0.015, 1.405 if zombie else 1.432, 0.111, 0.086)], shirt, 10)
    if zombie:
        # Jagged shirt hem and torn sleeve expose color and silhouette breaks.
        mesh.add([(-0.154, -0.078, 0.91), (-0.116, -0.110, 0.812), (-0.062, -0.098, 0.75),
                  (-0.039, -0.106, 0.822), (0.016, -0.085, 0.782), (0.065, -0.075, 0.89)],
                 [(0, 1, 2, 3, 4, 5)], cuff)
    else:
        mesh.box((0, -0.123, 1.116), (0.018, 0.025, 0.44), "strap")
        for x in (-0.096, 0.096):
            mesh.box((x, -0.118, 1.09), (0.104, 0.035, 0.123), "jacket_light")
            mesh.box((x, -0.139, 1.145), (0.109, 0.023, 0.036), "jacket")
        mesh.oval((0, 0.041, 1.365), (0.161, 0.134, 0.110), "jacket_light")
        mesh.rings([(0, 0.179, 1.005, 0.139, 0.081), (0, 0.188, 1.165, 0.151, 0.101),
                    (0, 0.156, 1.327, 0.135, 0.078)], "pack", 8)
        for x in (-0.155, 0.155):
            mesh.limb((x, -0.092, 1.355), (x * 0.93, -0.123, 1.192), 0.028, 0.021, "strap", sides=5)
    for sign in (-1, 1):
        shoulder = (sign * 0.184, shift, 1.317)
        if zombie:
            elbow = (sign * 0.276, -0.192 if sign == 1 else -0.107, 1.048 if sign == 1 else 1.040)
            wrist = (sign * 0.304, -0.377 if sign == 1 else -0.216, 0.935 if sign == 1 else 0.805)
        else:
            elbow = (sign * 0.246, -0.007, 1.098)
            wrist = (sign * 0.268, -0.055, 0.875)
        mesh.limb(shoulder, elbow, 0.083, 0.059, shirt)
        end = Vector(elbow).lerp(Vector(wrist), 0.32 if zombie and sign == 1 else 0.89)
        mesh.limb(elbow, end, 0.059, 0.046, shirt)
        mesh.limb(end, wrist, 0.044, 0.032, skin if zombie else cuff)
        if zombie and sign == 1:
            mesh.add([tuple(end + Vector(delta)) for delta in
                      ((-0.04, -0.028, 0.037), (0.026, -0.031, 0.030),
                       (0.028, -0.044, -0.031), (0.003, -0.058, -0.011),
                       (-0.016, -0.044, -0.047))], [(0, 4, 3, 2, 1)], cuff)
        mesh.oval((wrist[0], wrist[1] - 0.018, wrist[2] - 0.042), (0.044, 0.036, 0.064), skin, 7)

    head_y = -0.205 if zombie else -0.015
    mesh.limb((0, shift - 0.025, 1.365), (0, head_y, 1.546), 0.056, 0.064, skin)
    mesh.rings([(0, head_y - 0.034, 1.472, 0.050, 0.058),
                (0, head_y - 0.021, 1.524, 0.083, 0.084),
                (0, head_y, 1.609, 0.092, 0.092),
                (0, head_y + 0.007, 1.685, 0.084, 0.076),
                (0, head_y + 0.010, 1.721, 0.049, 0.054)], skin, 10)
    mesh.oval((0, head_y + 0.028, 1.635), (0.095, 0.090, FIGURE_HEIGHT_M - 1.635),
              "z_skin_dark" if zombie else "hair", 10)
    if not zombie:
        mesh.oval((-0.028, head_y - 0.047, 1.685), (0.071, 0.042, 0.051), "hair", 8)
    for sign in (-1, 1):
        mesh.oval((sign * 0.088, head_y - 0.003, 1.570), (0.019, 0.027, 0.029), skin, 7)
        if zombie:
            mesh.oval((sign * 0.039, head_y - 0.082, 1.605),
                      (0.028, 0.018, 0.021), "z_skin_dark", 7)
        mesh.oval((sign * 0.038, head_y - 0.092, 1.601), (0.015, 0.009, 0.008),
                  "eye_light" if zombie else "eye", 6)
    mesh.oval((0, head_y - 0.094, 1.568), (0.024, 0.026, 0.028),
              "z_skin" if zombie else "skin_light", 7)
    mesh.oval((0.002, head_y - 0.092, 1.525), (0.032, 0.008, 0.011 if zombie else 0.005),
              "eye", 6)


def make_tree(mesh):
    """Build a split trunk and clustered deciduous crown."""
    mesh.rings([(0, 0, 0, 0.30, 0.25), (-0.035, 0.014, 0.22, 0.23, 0.20),
                (-0.085, 0.05, 1.18, 0.162, 0.149), (0.07, 0.086, 2.1, 0.129, 0.115),
                (0.19, 0.13, 3.17, 0.078, 0.067), (0.11, 0.17, 3.62, 0.036, 0.040)], "bark", 9)
    for angle in (0.15, 1.45, 2.56, 3.48, 4.77, 5.75):
        mesh.limb((0, 0, 0.195), (0.61 * math.cos(angle), 0.49 * math.sin(angle), 0.024),
                  0.138, 0.023, "bark_dark", sides=5)
    forks = [
        ((0, 0.04, 1.61), (-0.52, 0.03, 2.44), (-1.00, -0.05, 3.21)),
        ((0.085, 0.09, 1.99), (0.59, -0.21, 2.56), (1.03, -0.32, 3.24)),
        ((0.12, 0.11, 2.22), (0.20, 0.57, 2.75), (0.12, 0.96, 3.50)),
    ]
    for start, middle, end in forks:
        mesh.limb(start, middle, 0.108, 0.070, "bark", sides=7)
        mesh.limb(middle, end, 0.071, 0.024, "bark", sides=7)
    crown = [
        ((-0.92, -0.10, 3.19), (0.93, 0.76, 0.69), "leaf_dark"),
        ((0.93, -0.24, 3.20), (0.93, 0.77, 0.70), "leaf"),
        ((0.18, -0.69, 3.52), (0.95, 0.76, 0.75), "leaf"),
        ((-0.51, 0.47, 3.64), (0.98, 0.73, 0.70), "leaf"),
        ((0.47, 0.67, 3.68), (0.92, 0.79, 0.65), "leaf_dark"),
        ((-0.36, -0.24, 4.03), (0.93, 0.76, 0.74), "leaf_light"),
        ((0.59, 0.12, 4.08), (0.87, 0.74, 0.76), "leaf_light"),
        ((-0.01, 0.54, 4.26), (0.76, 0.77, 0.69), "leaf"),
    ]
    rng = random.Random(223)
    for center, radii, color in crown:
        mesh.oval(center, radii, color, 9)
        if mesh.style == "b":
            for i in range(8):
                angle = i * math.tau / 8 + rng.uniform(-0.13, 0.13)
                point = (center[0] + radii[0] * 0.79 * math.cos(angle),
                         center[1] + radii[1] * 0.79 * math.sin(angle),
                         center[2] + rng.uniform(-0.29, 0.40))
                mesh.oval(point, (rng.uniform(0.25, 0.41), 0.27, 0.24), color, 7)


def make_storage_box(mesh):
    """Build a timber chest with a raised lid, battens, hinges and latch."""
    for x in (-0.40, 0.40):
        mesh.box((x, 0, 0.045), (0.14, 0.68, 0.09), "box_trim")
    mesh.box((0, 0, 0.31), (0.99, 0.63, 0.48), "box_trim")
    for i, z in enumerate((0.167, 0.300, 0.433)):
        key = "box_light" if i == 1 else "box_wood"
        mesh.box((0, 0, z), (1.04, 0.68, 0.124), key)
    mesh.box((0, 0, 0.556), (1.13, 0.75, 0.096), "box_wood")
    for y in (-0.25, -0.08, 0.08, 0.25):
        mesh.box((0, y, 0.610), (1.09, 0.151, 0.046), "box_light")
    for x in (-0.40, 0.40):
        mesh.box((x, 0, 0.644), (0.087, 0.79, 0.038), "box_trim")
        for y in (-0.359, 0.359):
            mesh.box((x, y, 0.303), (0.109, 0.057, 0.431), "box_trim")
            for z in (0.172, 0.420):
                mesh.oval((x, y * 1.09, z), (0.025, 0.013, 0.025), "iron", 6)
        mesh.box((x, 0.367, 0.525), (0.123, 0.031, 0.100), "iron")
    mesh.box((0, -0.391, 0.526), (0.144, 0.040, 0.175), "iron")
    mesh.box((0, -0.423, 0.499), (0.088, 0.024, 0.072), "brass")
    mesh.box((0, -0.439, 0.497), (0.019, 0.010, 0.027), "iron")


def make_stage(mesh):
    """Build the grass plot, a continuous dirt approach and sparse verge growth."""
    rim = [(-4.62, -2.58), (-4.25, -3.27), (-2.90, -3.51), (-1.02, -3.62),
           (1.07, -3.55), (3.11, -3.39), (4.47, -2.83), (4.73, -1.43),
           (4.69, 0.41), (4.46, 2.26), (3.85, 3.17), (2.26, 3.58),
           (0.35, 3.54), (-1.52, 3.42), (-3.66, 3.15), (-4.48, 2.41),
           (-4.71, 0.81), (-4.77, -1.09)]
    grass_colors = random.Random(452)
    count = len(rim)
    layers = [(0.96, -0.43), (1.00, -0.35), (1.00, -0.11), (0.98, 0)]
    for i, (scale, height) in enumerate(layers[:-1]):
        next_scale, next_height = layers[i + 1]
        for j, (x, y) in enumerate(rim):
            nx, ny = rim[(j + 1) % count]
            mesh.add([(x * scale, y * scale, height), (nx * scale, ny * scale, height),
                      (nx * next_scale, ny * next_scale, next_height),
                      (x * next_scale, y * next_scale, next_height)], [(0, 1, 2, 3)],
                     "grass_dark" if i == 2 else "earth_cut")
    for i, (x, y) in enumerate(rim):
        nx, ny = rim[(i + 1) % count]
        key = grass_colors.choice(("grass", "grass", "grass", "grass_dark", "grass_light")) if mesh.style == "a" else "grass"
        mesh.add([(0, 0, 0), (x * 0.98, y * 0.98, 0), (nx * 0.98, ny * 0.98, 0)], [(0, 1, 2)], key)

    trail = [(-1.79, -0.38, 0.54), (-1.82, -0.66, 0.59), (-1.78, -0.97, 0.63),
             (-1.62, -1.33, 0.69), (-1.48, -1.73, 0.69), (-1.47, -2.07, 0.68),
             (-1.52, -2.37, 0.68), (-1.65, -2.70, 0.71), (-1.92, -3.10, 0.74),
             (-2.12, -3.43, 0.76)]
    across = (-1, -0.87, 0.84, 1)
    for (x0, y0, w0), (x1, y1, w1) in zip(trail, trail[1:]):
        for a, b in zip(across, across[1:]):
            points = [(x0 + a * w0, y0, 0.015), (x1 + a * w1, y1, 0.015),
                      (x1 + b * w1, y1, 0.015), (x0 + b * w0, y0, 0.015)]
            mesh.add(points, [(0, 1, 2, 3)], "path" if a == -0.87 else "path_edge")

    rng = random.Random(453)
    for _ in range(140):
        x, y = rng.uniform(-4.32, 4.32), rng.uniform(-3.21, 3.12)
        if abs(x + 1.82) < 2.24 and -0.57 < y < 2.83:
            continue
        if x * x / 4.68 ** 2 + y * y / 3.63 ** 2 > 1.16:
            continue
        if any(abs(y - ky) < 0.43 and abs(x - kx) < w + 0.16 for kx, ky, w in trail):
            continue
        if any(math.hypot(x - ox, y - oy) < 0.49 for ox, oy, _ in ASSETS.values()):
            continue
        for _ in range(4):
            ox, oy = rng.uniform(-0.07, 0.07), rng.uniform(-0.07, 0.07)
            dx, dy = rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)
            h = rng.uniform(0.08, 0.20)
            points = [(x + ox - 0.018, y + oy, 0.003), (x + ox + 0.018, y + oy + 0.018, 0.002),
                      (x + ox + dx, y + oy + dy, h)]
            mesh.add(points, [(0, 1, 2)], rng.choice(("blade", "blade", "blade_tip")))
    for x, y, scale in [(-3.59, -1.09, 0.26), (-3.31, -1.18, 0.13), (-2.40, -2.70, 0.14),
                        (2.26, -2.43, 0.17), (2.53, -2.52, 0.10), (3.61, 1.63, 0.24), (3.77, 1.50, 0.12)]:
        mesh.oval((x, y, 0.04), (scale, scale * 0.69, scale * 0.48), "stone", 7)


def point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def area_light(collection, name, position, power, size, color, target):
    light = bpy.data.lights.new(name, "AREA")
    light.energy, light.shape, light.size, light.color = power, "DISK", size, color
    obj = bpy.data.objects.new(name, light)
    collection.objects.link(obj)
    obj.location = position
    point_at(obj, target)


def new_scene():
    """Replace the background session's scene and free the previous sample's data."""
    previous = bpy.context.scene
    scene = bpy.data.scenes.new("LAST HAVEN style comparison")
    bpy.context.window.scene = scene
    bpy.data.scenes.remove(previous)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    return scene


def build_scene(style):
    """Place the same assets and camera for each style."""
    scene = new_scene()
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.view_transform = "Standard" if style == "c" else "AgX"
    scene.world = bpy.data.worlds.new("Ambient")
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = (0.34, 0.41, 0.48, 1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.28

    materials = make_materials(style)
    collection = scene.collection
    builders = {
        "house": make_house,
        "npc": lambda mesh: make_figure(mesh, zombie=False),
        "zombie": lambda mesh: make_figure(mesh, zombie=True),
        "tree": make_tree,
        "storage_box": make_storage_box,
    }
    objects = []
    for name, position in ASSETS.items():
        mesh = MeshParts(style, OUTLINE_WIDTHS[name])
        builders[name](mesh)
        obj = mesh.finish(name, materials, collection, position)
        if name in {"npc", "zombie"}:
            obj.rotation_euler.z = math.radians(15)
        objects.append(obj)
    stage = MeshParts(style)
    make_stage(stage)
    stage.finish("grass_and_footpath", materials, collection)
    backdrop = MeshParts(style)
    backdrop.box((0, 0, -0.57), (200, 200, 0.27), "backdrop")
    backdrop.finish("studio_floor", materials, collection)

    camera = bpy.data.objects.new("Comparison camera", bpy.data.cameras.new("Comparison camera"))
    collection.objects.link(camera)
    focus = Vector((0.03, 0.0, 0.65))
    direction = Vector((0.55, -0.835, math.hypot(0.55, 0.835)))
    camera.location = focus + direction.normalized() * 17.8
    camera.data.lens = 35
    point_at(camera, focus)
    scene.camera = camera

    sun = bpy.data.lights.new("Sun", "SUN")
    sun.energy = 2.2 if style == "b" else 2.45
    sun.angle = math.radians(15 if style == "a" else 9)
    sun.color = (1.0, 0.89, 0.75)
    sun_obj = bpy.data.objects.new("Sun", sun)
    collection.objects.link(sun_obj)
    sun_obj.location = KEY_DIRECTION * 12
    point_at(sun_obj, (0, 0, 0))
    area_light(collection, "Sky fill", (3.5, -3.8, 6), 650, 7, (0.77, 0.86, 1), (0, 0, 0.7))
    area_light(collection, "Rim bounce", (1, 6, 5.4), 480, 6, (0.84, 0.93, 1), (0, 0, 1))
    return scene, objects


def install_portable_toon_colors(objects):
    """Convert render node bands to fixed glTF unlit face colors."""
    palette = {}
    for obj in objects:
        mesh = obj.data
        original = list(mesh.materials)
        slots = {}
        for face in mesh.polygons:
            source = original[face.material_index]
            dot = (obj.matrix_world.to_3x3() @ face.normal).dot(KEY_DIRECTION)
            tone = sum(dot >= cutoff for cutoff in TONE_CUTS)
            ink = source.name == "contour_ink"
            key = (source.name, None if ink else tone)
            if key not in palette:
                suffix = "unlit" if ink else f"tone_{tone + 1}"
                material = bpy.data.materials.new(f"{source.name}_{suffix}")
                material.use_backface_culling = ink
                nodes, links = material.node_tree.nodes, material.node_tree.links
                rgb = nodes.new("ShaderNodeRGB")
                value = 1 if ink else TONES[tone]
                material.diffuse_color = (*(channel * value for channel in source.diffuse_color[:3]), 1)
                rgb.outputs["Color"].default_value = material.diffuse_color
                # Blender's exporter recognizes a direct color as KHR_materials_unlit.
                links.new(rgb.outputs["Color"], nodes.get("Material Output").inputs["Surface"])
                palette[key] = material
            if key not in slots:
                slots[key] = len(mesh.materials)
                mesh.materials.append(palette[key])
            face.material_index = slots[key]


def export_assets(objects, directory, style):
    """Export five independent ground-centered assets."""
    directory.mkdir(parents=True, exist_ok=True)
    bpy.context.view_layer.update()
    if style == "c":
        install_portable_toon_colors(objects)
    for obj in objects:
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        original = obj.location.copy()
        rotation = obj.rotation_euler.copy()
        obj.location = (0, 0, 0)
        obj.rotation_euler = (0, 0, 0)
        if style == "b":
            triangulation = obj.modifiers.new("Triangulate for glTF tangents", "TRIANGULATE")
            triangulation.keep_custom_normals = True
        bpy.context.view_layer.update()
        result = bpy.ops.export_scene.gltf(
            filepath=str(directory / (obj.name + ".glb")),
            export_format="GLB", use_selection=True, export_animations=False,
            export_tangents=(style == "b"), export_apply=(style == "b"), export_image_format="AUTO",
        )
        obj.location = original
        obj.rotation_euler = rotation
        if style == "b":
            obj.modifiers.remove(triangulation)
        if result != {"FINISHED"}:
            raise RuntimeError(f"Export failed for {style}/{obj.name}: {result}")


# Small single-line vector letters for the sheet, independent of system fonts.
LABEL_STROKES = (
    (((-11, -12), (0, 12), (11, -12)), ((-7, -4), (7, -4))),
    (((-9, -12), (-9, 12), (3, 12), (9, 9), (9, 4), (4, 0), (-9, 0)),
     ((4, 0), (10, -3), (10, -8), (4, -12), (-9, -12))),
    (((10, 9), (3, 12), (-4, 11), (-10, 5), (-10, -5), (-4, -11), (3, -12), (10, -9)),),
)
SHEET_GAP, SHEET_MARGIN, SHEET_FOOTER = 24, 28, 84
SHEET_WIDTH = WIDTH * 3 + 2 * SHEET_GAP + 2 * SHEET_MARGIN
SHEET_HEIGHT = HEIGHT + SHEET_MARGIN + SHEET_FOOTER


def render_path(directory, style):
    return directory / f"style_{style}_{STYLES[style]}.png"


def make_sheet(directory):
    """Copy the full-resolution renders side by side and draw centered labels."""
    canvas = np.empty((SHEET_HEIGHT, SHEET_WIDTH, 3), dtype=np.uint8)
    canvas[:] = (28, 34, 34)
    for index, style in enumerate(STYLES):
        path = render_path(directory, style)
        img = bpy.data.images.load(str(path), check_existing=False)
        img.colorspace_settings.name = "Non-Color"
        if tuple(img.size) != (WIDTH, HEIGHT):
            raise ValueError(f"Unexpected render size for {path.name}: {tuple(img.size)}")
        pixels = np.empty(WIDTH * HEIGHT * 4, dtype=np.float32)
        img.pixels.foreach_get(pixels)
        rgb = np.rint(pixels.reshape(HEIGHT, WIDTH, 4)[::-1, :, :3] * 255).astype(np.uint8)
        left = SHEET_MARGIN + index * (WIDTH + SHEET_GAP)
        canvas[SHEET_MARGIN:SHEET_MARGIN + HEIGHT, left:left + WIDTH] = rgb
        bpy.data.images.remove(img)
        center_x = left + WIDTH // 2
        center_y = SHEET_MARGIN + HEIGHT + SHEET_FOOTER // 2
        radius, scale = 30, 2
        yy, xx = np.mgrid[-radius:radius + 1, -radius:radius + 1] / scale
        distance = np.full(xx.shape, np.inf)
        for stroke in LABEL_STROKES[index]:
            for (x0, y0), (x1, y1) in zip(stroke, stroke[1:]):
                dx, dy = x1 - x0, y1 - y0
                fraction = np.clip(((xx - x0) * dx + (-yy - y0) * dy) / (dx * dx + dy * dy), 0, 1)
                distance = np.minimum(distance, np.hypot(xx - x0 - fraction * dx, -yy - y0 - fraction * dy))
        tile = canvas[center_y - radius:center_y + radius + 1, center_x - radius:center_x + radius + 1]
        alpha = np.clip(2.90 - distance * scale, 0, 1)[:, :, None]
        tile[:] = np.rint(tile * (1 - alpha) + np.array([243, 240, 224]) * alpha)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", SHEET_WIDTH, SHEET_HEIGHT, 8, 2, 0, 0, 0)
    # PNG Sub filtering reduces the size of gradients and uninterrupted flat colors.
    filtered = canvas.copy()
    filtered[:, 1:] = canvas[:, 1:] - canvas[:, :-1]
    rows = b"".join(b"\x01" + row.tobytes() for row in filtered)
    (directory / "style_sheet.png").write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"sRGB", b"\x00")
        + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b"")
    )


def verify(directory):
    """Decode four PNGs and reimport every GLB to measure world-space bounds."""
    for path, expected in [
        *((render_path(directory, style), (WIDTH, HEIGHT)) for style in STYLES),
        (directory / "style_sheet.png", (SHEET_WIDTH, SHEET_HEIGHT)),
    ]:
        img = bpy.data.images.load(str(path), check_existing=False)
        size = tuple(img.size)
        if size != expected or len(img.pixels) != size[0] * size[1] * 4:
            raise ValueError(f"{path.name}: expected {expected}, got {size}")
        bpy.data.images.remove(img)
        print(f"PNG {path.name}: {size[0]}x{size[1]}", flush=True)

    new_scene()
    for style in STYLES:
        for name in ASSETS:
            path = directory / style / (name + ".glb")
            with path.open("rb") as handle:
                magic, version, total, count, kind = struct.unpack("<4sIII4s", handle.read(20))
                document = json.loads(handle.read(count))
            if (magic, version, total, kind) != (b"glTF", 2, path.stat().st_size, b"JSON"):
                raise ValueError(f"{style}/{name}: invalid GLB container")
            images = document.get("images", [])
            if style == "b" and (not images or any("bufferView" not in image for image in images)):
                raise ValueError(f"{style}/{name}: missing embedded texture maps")
            if style == "b" and any("TANGENT" not in primitive["attributes"]
                                    for mesh in document["meshes"] for primitive in mesh["primitives"]):
                raise ValueError(f"{style}/{name}: missing exported tangents")
            if style != "b" and images:
                raise ValueError(f"{style}/{name}: flat-color asset contains textures")
            if style == "c" and not all("KHR_materials_unlit" in mat.get("extensions", {})
                                        for mat in document["materials"]):
                raise ValueError(f"{style}/{name}: missing unlit tone or line material")
            if style == "c" and not any(mat["name"] == "contour_ink_unlit"
                                        and not mat.get("doubleSided", False) for mat in document["materials"]):
                raise ValueError(f"{style}/{name}: missing single-sided contour material")
            before = set(bpy.context.scene.objects)
            result = bpy.ops.import_scene.gltf(filepath=str(path))
            imported = set(bpy.context.scene.objects) - before
            objects = [obj for obj in imported if obj.type == "MESH"]
            if result != {"FINISHED"} or len(imported) != 1 or len(objects) != 1:
                raise RuntimeError(f"{style}/{name}: expected one mesh, got {len(imported)} objects")
            bpy.context.view_layer.update()
            corners = [obj.matrix_world @ Vector(corner) for obj in objects for corner in obj.bound_box]
            low = [min(point[i] for point in corners) for i in range(3)]
            high = [max(point[i] for point in corners) for i in range(3)]
            dimensions = [b - a for a, b in zip(low, high)]
            width, depth, height = dimensions
            bounds = {"house": (4.0, 4.1), "tree": (4.8, 5.1), "storage_box": (0.63, 0.72),
                      "npc": (1.72, 1.79), "zombie": (1.72, 1.79)}[name]
            if not bounds[0] <= height <= bounds[1] or abs(low[2]) > 0.035:
                raise ValueError(f"{style}/{name}: unexpected height/base {height:.3f}/{low[2]:.3f} m")
            print(f"GLB {style}/{name}: {len(imported)} object, {width:.3f} x {depth:.3f} x "
                  f"{height:.3f} m, base z={low[2]:.3f} m, {len(images)} embedded images", flush=True)
            bpy.data.objects.remove(objects[0], do_unlink=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    directory = args.out.resolve()
    render_times = {}
    if not args.verify_only:
        directory.mkdir(parents=True, exist_ok=True)
        (directory / ".gdignore").touch()
        for style in STYLES:
            scene, objects = build_scene(style)
            scene.render.filepath = str(render_path(directory, style))
            started = time.perf_counter()
            result = bpy.ops.render.render(write_still=True)
            elapsed = time.perf_counter() - started
            render_times[style] = elapsed
            print(f"RENDER {style}: {elapsed:.2f}s", flush=True)
            if result != {"FINISHED"}:
                raise RuntimeError(f"Render failed for {style}: {result}")
            export_assets(objects, directory / style, style)
        make_sheet(directory)
    verify(directory)
    if any(elapsed > RENDER_SECONDS_LIMIT for elapsed in render_times.values()):
        raise RuntimeError(f"Render exceeded the {RENDER_SECONDS_LIMIT}s budget: {render_times}")


if __name__ == "__main__":
    main()
