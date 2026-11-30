"""Generate LAST HAVEN Style A GLBs and three 1600?900 overview renders.

From the repository root in PowerShell:
  & "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup --python-exit-code 1 --python tools/blender/assets_style_a.py -- --out assets/models/style_a

Use --verify-only to reimport the GLBs and check the existing PNGs.
Use --renders to override art/samples/assets_style_a. All geometry and colors are procedural.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


GRID_M = 1.0
WALL_HEIGHT_M = 2.6
WALL_THICKNESS_M = 0.2
FIGURE_HEIGHT_M = 1.75
WIDTH, HEIGHT = 1600, 900
FPS = 24
KEY_DIRECTION = Vector((-0.55, -0.68, 0.86)).normalized()

# Style A base swatches in sRGB. Model colours are aged at export.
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

    def add(self, vertices, faces, material, smooth=False, closed=False):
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
        self.add([Vector(center) + Vector(vertex) for vertex in vertices], faces, material,
                 smooth=True, closed=True)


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


def point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def area_light(collection, name, position, power, size, color, target):
    light = bpy.data.lights.new(name, "AREA")
    light.energy, light.shape, light.size, light.color = power, "DISK", size, color
    obj = bpy.data.objects.new(name, light)
    collection.objects.link(obj)
    obj.location = position
    point_at(obj, target)


def linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


# Bend the silhouette where it pays off and keep one vertex-colour surface.
BEVEL_MIN_M, BEVEL_MAX_M = .01, .04
BEVEL_ANGLE = math.radians(55)
SMOOTH_ANGLE = math.radians(55)
ROUGHNESS = .92


def aged_color(value, saturation=.70, brightness=.88):
    """Convert a dusty sRGB swatch to linear vertex or material colour."""
    rgb = [int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    gray = sum(channel * weight for channel, weight in zip(rgb, (.2126, .7152, .0722)))
    return (*(linear((gray + (channel - gray) * saturation) * brightness) for channel in rgb), 1.0)


def weather_color(color, point, exposure):
    """Bake ground dirt or eave deposits into existing corner colours."""
    if exposure == "wall":
        amount = .31 * max(0, 1 - point.z / .78) ** 1.5
        deposit = (.071, .064, .048)
    elif exposure == "roof":
        amount = .20 * max(0, 1 - max(0, point.z) / .33)
        deposit = (.073, .086, .059)
    else:
        return color
    return tuple(a + (b - a) * amount for a, b in zip(color[:3], deposit)) + (color[3],)


def _closed_edges(bm):
    """Return each disconnected closed piece and its local sharp edges."""
    unvisited = set(bm.verts)
    for seed in bm.verts:
        if seed not in unvisited:
            continue
        pending = [seed]
        unvisited.remove(seed)
        edges = set()
        while pending:
            vertex = pending.pop()
            for edge in vertex.link_edges:
                edges.add(edge)
                neighbor = edge.other_vert(vertex)
                if neighbor in unvisited:
                    unvisited.remove(neighbor)
                    pending.append(neighbor)
        if edges and all(edge.is_manifold for edge in edges):
            sharp = [edge for edge in edges if edge.is_convex and edge.calc_face_angle() > BEVEL_ANGLE]
            if sharp:
                yield sorted(sharp, key=lambda edge: (-edge.calc_length(), edge.index))


def _bevel_cost(edges):
    # A one-segment bevel splits a corner into up to one more vertex per
    # incident bevel, or one point per face when all its edges are selected.
    counts = {}
    for edge in edges:
        for vertex in edge.verts:
            counts[vertex] = counts.get(vertex, 0) + 1
    return 2 * sum(min(count, len(vertex.link_edges) - 1) for vertex, count in counts.items())


def polish_mesh(obj, *, weighted=True, budget_fraction=1.0):
    """Bake small bevels and angle-based smooth shading into an export mesh."""
    import bmesh

    mesh = obj.data
    mesh.calc_loop_triangles()
    budget = int(len(mesh.loop_triangles) * budget_fraction)
    geometry = bmesh.new()
    geometry.from_mesh(mesh)
    geometry.edges.index_update()
    geometry.normal_update()
    groups = sorted(_closed_edges(geometry),
                    key=lambda edges: (-sum(edge.calc_length() for edge in edges), edges[0].index))
    beveled = False
    for edges in groups:
        if budget < 4:
            break
        selected = []
        cost = 0
        for edge in edges:
            if edge.calc_length() < BEVEL_MIN_M:
                continue
            proposed_cost = _bevel_cost([*selected, edge])
            if proposed_cost <= budget:
                selected.append(edge)
                cost = proposed_cost
        if not selected:
            continue
        target_width = min(BEVEL_MAX_M, max(BEVEL_MIN_M, selected[0].calc_length() * .025))
        # Stay below Blender’s overlap limit to keep very thin panels from
        # collapsing into zero-area triangles at the ends of long bevels.
        shortest = min(adjacent.calc_length() for edge in selected for vertex in edge.verts
                       for adjacent in vertex.link_edges)
        width = min(target_width, shortest * .24)
        bevel = bmesh.ops.bevel(geometry, geom=selected, offset=width, segments=1,
                               clamp_overlap=True, affect="EDGES")
        if bevel["faces"]:
            budget -= cost
            beveled = True

    geometry.normal_update()
    for face in geometry.faces:
        face.smooth = True
    for edge in geometry.edges:
        edge.smooth = edge.is_manifold and edge.calc_face_angle() <= SMOOTH_ANGLE
    geometry.to_mesh(mesh)
    geometry.free()
    mesh.update()

    if weighted and beveled:
        normal = obj.modifiers.new("Weighted bevel normals", "WEIGHTED_NORMAL")
        normal.keep_sharp = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=normal.name)


def color(key):
    return aged_color(SWATCHES[key])


def material(name, base, vertex_colors=False, metallic=0.0):
    result = bpy.data.materials.new(name)
    result.diffuse_color = base
    nodes = result.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = base
    shader.inputs["Roughness"].default_value = ROUGHNESS
    shader.inputs["Metallic"].default_value = metallic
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
            exposure = {"dev_wall": "wall", "dev_door": "wall", "window_wall": "wall",
                        "roof_tile": "roof"}.get(name)
            for index in polygon.loop_indices:
                point = mesh.vertices[mesh.loops[index].vertex_index].co
                corners.data[index].color = weather_color(swatch, point, exposure)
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


def wall_panel(mesh, window=False, doorway=False):
    # Structure assets are centred on their slot. Doors export frame and leaf separately.
    width, height, depth = GRID_M, WALL_HEIGHT_M, WALL_THICKNESS_M
    if window or doorway:
        half_open = 0.40 if doorway else 0.31
        lower, upper = (0.0, 2.14) if doorway else (0.91, 1.88)
        span = width / 2 - half_open
        for sign in (-1, 1):
            mesh.box((sign * (half_open + span / 2), 0, height / 2), (span, depth, height), "wall")
        if lower:
            mesh.box((0, 0, lower / 2), (half_open * 2, depth, lower), "wall")
        mesh.box((0, 0, (height + upper) / 2), (half_open * 2, depth, height - upper), "wall")
        for sign in (-1, 1):
            mesh.box((sign * half_open, 0, (lower + upper) / 2), (0.065, depth + 0.012, upper - lower), "trim")
        mesh.box((0, 0, upper), (half_open * 2, depth + 0.012, 0.075), "trim")
        if window:
            mesh.box((0, 0, (lower + upper) / 2), (0.615, 0.045, upper - lower), "glass")
            mesh.box((0, 0, (lower + upper) / 2), (0.041, 0.075, upper - lower), "trim")
            mesh.box((0, 0, 1.43), (0.615, 0.075, 0.045), "trim")
            mesh.box((0, 0, lower), (0.73, depth + 0.014, 0.11), "stone")
            mesh.box((-0.16, -0.024, 1.68), (0.16, 0.004, 0.027), "glass_light")
    else:
        mesh.box((0, 0, height / 2), (width, depth, height), "wall")
        for sign in (-1, 1):
            mesh.box((sign * 0.477, 0, height / 2), (0.046, depth + 0.004, height), "gable")
    rails = ((-0.45, 0.10), (0.45, 0.10)) if doorway else ((0.0, width),)
    for x, span in rails:
        mesh.box((x, 0, 0.09), (span, depth + 0.002, 0.18), "foundation")


def door_leaf(mesh):
    # Hinge at x=0; the closed leaf extends in positive x.
    mesh.box((0.368, 0, 1.05), (0.736, 0.078, 2.08), "door")
    for x in (0.12, 0.367, 0.614):
        for z in (0.40, 1.20, 1.78):
            mesh.box((x, 0, z), (0.18, 0.096, 0.38), "door_light")
    for y in (-0.046, 0.046):
        mesh.box((0.65, y, 1.02), (0.074, 0.038, 0.11), "iron")
        mesh.box((0.62, y * 1.45, 1.025), (0.087, 0.036, 0.036), "brass")


def floor_tile(mesh):
    mesh.box((0, 0, 0.049), (GRID_M, GRID_M, 0.098), "box_trim")
    for i in range(5):
        mesh.box((0, (i - 2) / 5, 0.105), (GRID_M, 0.193, 0.03),
                 "box_light" if i in (1, 4) else "box_wood")


def roof_tile(mesh):
    # One projected 1 m module. The low and high edges are at z=0 and 0.55 m.
    slope = 0.55
    mesh.box((0, 0, 0), (GRID_M, GRID_M, 0.074), "roof_rim")
    for i in range(4):
        mesh.box(((i - 1.5) / 4, 0, 0.044), (0.238, GRID_M, 0.032),
                 "roof" if i % 3 == 0 else "roof_alt")
    for point in mesh.vertices:
        point.z += (point.y / GRID_M + 0.5) * slope


def cabinet(mesh):
    mesh.box((0, 0, 0.61), (0.77, 0.43, 1.16), "box_trim")
    mesh.box((0, 0, 1.21), (0.81, 0.46, 0.065), "trim")
    for x in (-0.18, 0.18):
        mesh.box((x, -0.223, 0.625), (0.34, 0.036, 1.09), "box_light")
        for z in (0.30, 0.90):
            mesh.box((x, -0.244, z), (0.25, 0.019, 0.46), "box_wood")
        mesh.box((x * 0.35, -0.263, 0.63), (0.042, 0.035, 0.115), "brass")
        for y in (-0.135, 0.135):
            mesh.box((x * 1.75, y, 0.035), (0.09, 0.09, 0.07), "box_trim")


def crate(mesh):
    mesh.box((0, 0, 0.24), (0.71, 0.54, 0.48), "box_trim")
    for i in range(4):
        z = 0.065 + i * 0.12
        mesh.box((0, 0, z), (0.75, 0.58, 0.11), "box_light" if i % 2 else "box_wood")
    for x in (-0.32, 0.32):
        for y in (-0.25, 0.25):
            mesh.box((x, y, 0.25), (0.095, 0.115, 0.50), "box_trim")
        mesh.box((x, 0, 0.502), (0.095, 0.61, 0.032), "box_trim")
    mesh.limb((-0.29, -0.31, 0.075), (0.29, -0.31, 0.445), 0.031, 0.031, "box_trim", sides=4)


def chest(mesh):
    make_storage_box(mesh)
    low = Vector(tuple(min(v[i] for v in mesh.vertices) for i in range(3)))
    high = Vector(tuple(max(v[i] for v in mesh.vertices) for i in range(3)))
    center = (low + high) / 2
    size = high - low
    mesh.vertices = [Vector(((p.x - center.x) * 0.8 / size.x,
                             (p.y - center.y) * 0.55 / size.y, p.z * 0.65 / size.z))
                     for p in mesh.vertices]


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


def broadleaf(mesh):
    mesh.rings([(0, 0, 0, 0.25, 0.22), (-0.06, 0.02, 0.85, 0.17, 0.16),
                (0.06, 0.08, 2.0, 0.12, 0.10), (0.17, 0.13, 3.52, 0.04, 0.04)], "bark", 6)
    for x, y in ((-0.61, 0.02), (0.60, -0.21), (0.18, 0.64)):
        mesh.limb((0.05, 0.06, 1.82), (x, y, 3.15), 0.11, 0.032, "bark_dark", sides=5)
    for x, y, z, key in ((-0.83, -0.1, 3.24, "leaf_dark"), (0.77, -0.26, 3.39, "leaf"),
                          (0.11, -0.66, 3.68, "leaf"), (-0.40, 0.47, 3.86, "leaf"),
                          (0.56, 0.48, 4.01, "leaf_dark"), (-0.17, -0.09, 4.46, "leaf_light")):
        poly_oval(mesh, (x, y, z), (0.99, 0.84, 0.84), key, 2 if z > 3.85 else 1)


def conifer(mesh):
    mesh.rings([(0, 0, 0, 0.19, 0.19), (0.05, 0, 4.59, 0.037, 0.037)], "bark", 6)
    for z, radius, rise, key in ((1.25, 1.30, 1.97, "leaf_dark"), (2.12, 1.02, 1.84, "leaf"),
                                  (2.99, 0.76, 1.65, "leaf_dark"), (3.84, 0.47, 1.51, "leaf_light")):
        mesh.rings([(0, 0, z, radius * 0.83, radius * 0.83),
                    (0, 0, z + 0.14, radius, radius),
                    (0.038, 0, z + rise * .72, radius * .38, radius * .38),
                    (0.055, 0, z + rise, radius * .11, radius * .11)], key, 8)


def bush(mesh):
    for x, y, z, key in ((-0.27, 0, 0.34, "leaf_dark"), (0.33, 0.06, 0.37, "leaf"),
                          (0, -0.14, 0.52, "leaf_light"), (0.04, 0.24, 0.38, "leaf")):
        if key == "leaf_light":
            mesh.oval((x, y, z), (0.46, 0.40, 0.37), key, sides=11)
        else:
            poly_oval(mesh, (x, y, z), (0.46, 0.40, 0.41), key, 2)


def rock(mesh):
    mesh.rings([(0, 0, 0, 0.45, 0.32), (-0.04, 0.013, 0.13, 0.54, 0.37),
                (0.047, -0.036, 0.39, 0.35, 0.27), (0.13, 0.03, 0.51, 0.19, 0.17)], "stone", 8)
    poly_oval(mesh, (0.43, 0.18, 0.13), (0.23, 0.20, 0.14), "foundation")


def rail(mesh):
    for x in (-0.46, 0.46):
        mesh.box((x, 0, 0.45), (0.08, 0.10, 0.90), "box_trim")
    for z in (0.43, 0.83):
        mesh.box((0, 0, z), (GRID_M, 0.083, 0.095), "box_wood")


def can(mesh):
    mesh.rings([(0, 0, 0, 0.074, 0.074), (0, 0, 0.158, 0.074, 0.074)], "stone", 10)
    mesh.rings([(0, 0, 0.023, 0.076, 0.076), (0, 0, 0.134, 0.076, 0.076)], "roof_alt", 10)
    mesh.box((0, -0.069, 0.081), (0.085, 0.017, 0.047), "trim")
    mesh.box((0, 0.015, 0.162), (0.052, 0.025, 0.009), "iron")


def bottle(mesh):
    mesh.rings([(0, 0, 0, 0.052, 0.052), (0, 0, 0.171, 0.052, 0.052),
                (0, 0, 0.214, 0.024, 0.024), (0, 0, 0.256, 0.024, 0.024)], "glass_light", 8)
    mesh.rings([(0, 0, 0.061, 0.054, 0.054), (0, 0, 0.135, 0.054, 0.054)], "door", 8)
    mesh.rings([(0, 0, 0.246, 0.027, 0.027), (0, 0, 0.268, 0.027, 0.027)], "trim", 8)


def bandage(mesh):
    mesh.box((0, 0, 0.026), (0.23, 0.144, 0.052), "trim")
    mesh.box((0, 0, 0.052), (0.206, 0.124, 0.013), "eye_light")
    for dimensions in ((0.082, 0.026, 0.005), (0.026, 0.082, 0.005)):
        mesh.box((0, 0, 0.061), dimensions, "roof")


def ration(mesh):
    mesh.rings([(0, 0, 0.0, 0.112, 0.078), (0, 0, 0.031, 0.143, 0.093),
                (0, 0, 0.080, 0.116, 0.077)], "pack", 8)
    mesh.box((0, 0, 0.081), (0.09, 0.152, 0.006), "trim")


def bat(mesh):
    mesh.limb((-0.33, 0, 0.045), (0.37, 0, 0.045), 0.022, 0.044, "box_wood", sides=8)
    mesh.limb((-0.34, 0, 0.045), (-0.15, 0, 0.045), 0.028, 0.023, "strap", sides=8)


def blade(mesh):
    mesh.box((-0.22, 0, 0.025), (0.18, 0.051, 0.05), "boot")
    mesh.box((-0.114, 0, 0.027), (0.033, 0.117, 0.045), "iron")
    top = [(-0.10, -0.037, 0.04), (0.31, -0.063, 0.04), (0.40, -0.025, 0.032),
           (0.292, 0.046, 0.024), (-0.10, 0.036, 0.024)]
    points = [(x, y, 0.008) for x, y, _ in top] + top
    mesh.add(points, [(4, 3, 2, 1, 0), (5, 6, 7, 8, 9),
                      *[(i, (i + 1) % 5, (i + 1) % 5 + 5, i + 5) for i in range(5)]], "stone")


def axe(mesh):
    mesh.limb((-0.37, 0, 0.035), (0.28, 0, 0.035), 0.026, 0.034, "box_wood", sides=7)
    mesh.box((0.234, -0.075, 0.038), (0.16, 0.194, 0.075), "roof")
    mesh.box((0.234, -0.172, 0.039), (0.191, 0.025, 0.062), "iron")


def pipe(mesh):
    mesh.limb((-0.37, 0, 0.038), (0.36, 0, 0.038), 0.030, 0.030, "flashing", sides=7)
    for x in (-0.341, 0.33):
        mesh.limb((x - 0.024, 0, 0.038), (x + 0.024, 0, 0.038), 0.037, 0.037, "iron", sides=7)


ORGANIC_ASSETS = {"tree_broadleaf", "tree_conifer", "bush", "rock"}


STATIC_ASSETS = {
    "dev_floor": floor_tile, "dev_wall": wall_panel,
    "dev_door": lambda mesh: wall_panel(mesh, doorway=True), "door_leaf": door_leaf,
    "window_wall": lambda mesh: wall_panel(mesh, window=True), "roof_tile": roof_tile,
    "dev_storage_box": chest, "dev_storage_box_container": chest,
    "dev_cabinet": cabinet, "dev_crate": crate,
    "tree_broadleaf": broadleaf, "tree_conifer": conifer, "bush": bush, "rock": rock, "bridge_rail": rail,
    "item_can": can, "item_bottle": bottle, "item_bandage": bandage, "item_ration": ration,
    "item_bat": bat, "item_blade": blade, "item_axe": axe, "item_pipe": pipe,
}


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


def make_actor(name, materials):
    zombie = name == "zombie"
    skeleton = bpy.data.armatures.new(name + "_skeleton")
    rig = bpy.data.objects.new(name + "_rig", skeleton)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    add_bone(skeleton, "root", (0, 0, 0), (0, 0, 0.33))
    add_bone(skeleton, "torso", (0, 0, 0.81), (0, 0, 1.40), "root")
    add_bone(skeleton, "head", (0, 0, 1.40), (0, 0, 1.71), "torso")
    limbs = {}
    for sign, side in ((-1, "l"), (1, "r")):
        shoulder = (sign * 0.189, 0, 1.32)
        elbow = (sign * 0.252, 0, 1.078)
        wrist = (sign * 0.271, -0.04, 0.853)
        hip = (sign * 0.103, 0.015, 0.88)
        knee = (sign * 0.111, -0.037, 0.48)
        ankle = (sign * 0.113, 0.025, 0.12)
        add_bone(skeleton, "arm_" + side, shoulder, elbow, "torso")
        add_bone(skeleton, "forearm_" + side, elbow, wrist, "arm_" + side)
        add_bone(skeleton, "leg_" + side, hip, knee, "root")
        add_bone(skeleton, "shin_" + side, knee, ankle, "leg_" + side)
        limbs[side] = (shoulder, elbow, wrist, hip, knee, ankle)
    bpy.ops.object.mode_set(mode="OBJECT")
    objects = [rig]

    def part(part_name, mesh, weights):
        obj = mesh_object(part_name, mesh, materials)
        obj.parent = rig
        deform = obj.modifiers.new("Skeleton", "ARMATURE")
        deform.object = rig
        for bone, indices in weights.items():
            obj.vertex_groups.new(name="b_" + bone).add(list(indices), 1, "REPLACE")
        polish_mesh(obj, weighted=False, budget_fraction=.50)
        objects.append(obj)

    skin, shirt, pants = ("z_skin", "z_shirt", "z_pants") if zombie else ("skin", "jacket", "pants")
    detail = "z_shirt_dark" if zombie else "jacket_light"
    body = MeshParts()
    body.rings([(0, 0.012, 0.805, 0.165, 0.103), (0, 0.014, 0.947, 0.166, 0.103),
                (0, 0.002, 1.16, 0.186, 0.121), (0, 0, 1.33, 0.22, 0.121),
                (0, -0.015, 1.419, 0.111, 0.083)], shirt, 12)
    if zombie:
        body.add([(-0.155, -0.084, 0.93), (-0.124, -0.095, 0.825), (-0.068, -0.098, 0.763),
                  (-0.040, -0.098, 0.833), (0.016, -0.088, 0.781), (0.062, -0.089, 0.925)],
                 [(0, 1, 2, 3, 4, 5)], detail)
    else:
        body.box((0, -0.121, 1.12), (0.016, 0.022, 0.48), "strap")
        for side in (-1, 1):
            x = side * 0.097
            body.box((x, -0.119, 1.083), (0.107, 0.030, 0.122), detail)
            body.box((x, -0.138, 1.141), (0.105, 0.020, 0.031), shirt)
        body.oval((0, 0.072, 1.368), (0.15, 0.119, 0.075), detail, 8)
    body.rings([(0, -0.012, 1.371, 0.052, 0.057), (0, -0.013, 1.513, 0.054, 0.057)], skin, 7)
    part("torso", body, {"torso": range(len(body.vertices))})

    head = MeshParts()
    head.rings([(0, -0.043, 1.47, 0.049, 0.057), (0, -0.032, 1.53, 0.078, 0.079),
                (0, -0.012, 1.604, 0.092, 0.087), (0, 0.002, 1.678, 0.084, 0.077),
                (0, 0.008, 1.735, 0.049, 0.050)], skin, 10)
    for sign in (-1, 1):
        poly_oval(head, (sign * 0.087, -0.018, 1.569), (0.019, 0.024, 0.029), skin)
        if zombie:
            poly_oval(head, (sign * 0.038, -0.091, 1.603), (0.025, 0.018, 0.020), "z_skin_dark")
        poly_oval(head, (sign * 0.036, -0.094, 1.603), (0.014, 0.009, 0.008), "eye_light" if zombie else "eye")
    poly_oval(head, (0, -0.105, 1.566), (0.023, 0.023, 0.028), skin if zombie else "skin_light")
    poly_oval(head, (0, -0.103, 1.525), (0.029, 0.010, 0.009 if zombie else 0.005), "eye")
    part("head", head, {"head": range(len(head.vertices))})
    if not zombie:
        for style in HAIR_STYLES:
            hairstyle = MeshParts()
            hair(hairstyle, style)
            part("hair_" + style, hairstyle, {"head": range(len(hairstyle.vertices))})

    for side, (shoulder, elbow, wrist, hip, knee, ankle) in limbs.items():
        arm = MeshParts()
        arm.limb(shoulder, elbow, 0.081, 0.061, shirt, sides=9)
        split = len(arm.vertices)
        end = Vector(elbow).lerp(Vector(wrist), 0.35 if zombie and side == "r" else 0.88)
        arm.limb(elbow, end, 0.063, 0.045, shirt, sides=9)
        arm.limb(end, wrist, 0.044, 0.033, skin if zombie else detail, sides=9)
        if zombie and side == "r":
            arm.add([end + Vector(offset) for offset in ((-0.038, -0.027, 0.025),
                    (0.028, -0.033, 0.028), (0.035, -0.036, -0.046),
                    (0.004, -0.057, -0.015), (-0.022, -0.038, -0.067))], [(0, 4, 3, 2, 1)], detail)
        poly_oval(arm, Vector(wrist) + Vector((0, -0.012, -0.029)), (0.044, 0.040, 0.059), skin)
        part("arm_" + side, arm, {"arm_" + side: range(split), "forearm_" + side: range(split, len(arm.vertices))})

        leg = MeshParts()
        leg.limb(hip, knee, 0.097, 0.073, pants, sides=9)
        split = len(leg.vertices)
        leg.limb(knee, ankle, 0.075, 0.055, pants, sides=9)
        x = ankle[0]
        if zombie and side == "l":
            leg.rings([(x, -0.010, 0.255, 0.058, 0.062), (x, -0.017, 0.355, 0.066, 0.075)], skin, 7)
        leg.rings([(x, -0.056, 0.035, 0.075, 0.122), (x, -0.022, 0.104, 0.075, 0.111),
                   (x, 0.018, 0.174, 0.065, 0.065)], "boot", 7)
        leg.box((x, -0.052, 0.021), (0.146, 0.25, 0.042), "sole")
        part("leg_" + side, leg, {"leg_" + side: range(split), "shin_" + side: range(split, len(leg.vertices))})
    animate(rig, zombie)
    return objects


def animate(rig, zombie):
    """Store sampled loops and one-shots as named NLA strips for glTF."""
    def pose(frame, angles, lift=0):
        for bone in rig.pose.bones:
            bone.rotation_mode = "XYZ"
            bone.rotation_euler = tuple(math.radians(angle) for angle in angles.get(bone.name.removeprefix("b_"), (0, 0, 0)))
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
            pose(frame, angles, lift)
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


def export_all(directory):
    directory.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.render.fps = FPS
    materials = {key: material(key, color(key)) for key in SWATCHES}
    palette = material("Style A face palette", (1, 1, 1, 1), vertex_colors=True)
    metal = material("Weathered iron", (1, 1, 1, 1), vertex_colors=True, metallic=.16)
    for item in [palette, metal, *materials.values()]:
        item.use_fake_user = True
    for name, builder in STATIC_ASSETS.items():
        mesh = MeshParts()
        builder(mesh)
        obj = mesh_object(name, mesh, materials, metal if name == "item_pipe" else palette)
        organic = name in ORGANIC_ASSETS
        bevel_budget = .28 if organic else 1.0
        polish_mesh(obj, weighted=not organic, budget_fraction=bevel_budget)
        export_asset(name, [obj], directory)
    for name in ("person", "zombie"):
        export_asset(name, make_actor(name, materials), directory, animated=True)


CLIPS = {"person": {"idle", "walk", "run", "swing", "lie", "prone"},
         "zombie": {"idle", "walk", "attack", "lie"}}
OVERVIEWS = ("overview_characters.png", "overview_house.png", "overview_props.png")


def import_asset(directory, name):
    old = set(bpy.context.scene.objects)
    if bpy.ops.import_scene.gltf(filepath=str(directory / (name + ".glb"))) != {"FINISHED"}:
        raise RuntimeError(f"Could not reimport {name}")
    return [obj for obj in bpy.context.scene.objects if obj not in old]


def verify(directory, renders):
    """Check exported GLBs by reimporting, including topology, sizes and animation."""
    import json
    import struct
    previous = bpy.context.scene
    bpy.context.window.scene = bpy.data.scenes.new("GLB verification")
    bpy.data.scenes.remove(previous)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    for name in (*STATIC_ASSETS, *CLIPS):
        path = directory / (name + ".glb")
        data = path.read_bytes()
        size, block = struct.unpack_from("<II", data, 12)
        assert data[:4] == b"glTF" and block == 0x4E4F534A, name
        gltf = json.loads(data[20:20 + size])
        assert not gltf.get("images"), f"Unexpected textures: {name}"
        objects = import_asset(directory, name)
        meshes = [obj for obj in objects if obj.type == "MESH" and
                  (name not in CLIPS or any(mod.type == "ARMATURE" for mod in obj.modifiers))]
        rigs = [obj for obj in objects if obj.type == "ARMATURE"]
        clips = {clip["name"] for clip in gltf.get("animations", [])}
        assert clips == CLIPS.get(name, set()), (name, clips)
        actual_clips = {track.name for rig in rigs for track in rig.animation_data.nla_tracks}
        assert actual_clips == clips, (name, actual_clips)
        assert len(rigs) == int(name in CLIPS) and meshes, name
        if name not in CLIPS:
            assert len(meshes) == 1 and len(meshes[0].data.materials) == 1, name
            assert meshes[0].data.color_attributes, name
        points = [obj.matrix_world @ vertex.co for obj in meshes for vertex in obj.data.vertices]
        dimensions = [max(p[i] for p in points) - min(p[i] for p in points) for i in range(3)]
        if name in ("dev_floor", "roof_tile"):
            assert math.isclose(dimensions[1], GRID_M, abs_tol=1e-5), (name, dimensions)
        if name in ("dev_floor", "dev_wall", "dev_door", "window_wall", "roof_tile"):
            assert math.isclose(dimensions[0], GRID_M, abs_tol=1e-5), (name, dimensions)
        if name in ("dev_wall", "dev_door", "window_wall"):
            assert math.isclose(dimensions[2], WALL_HEIGHT_M, abs_tol=1e-5), (name, dimensions)
        if name == "person":
            assert abs(dimensions[2] - FIGURE_HEIGHT_M) < 0.07, dimensions
            assert {obj.name.split(".")[0] for obj in meshes} == {"torso", "head", "arm_l", "arm_r", "leg_l", "leg_r",
                                                    *("hair_" + style for style in HAIR_STYLES)}, [obj.name for obj in meshes]
        bones = len(rigs[0].data.bones) if rigs else 0
        print(f"VERIFIED {path.name}: {len(data):,} bytes, {' × '.join(f'{d:.3f}' for d in dimensions)} m, "
              f"{len(meshes)} meshes, {bones} bones, {', '.join(sorted(clips)) or 'static'}", flush=True)
        for obj in objects:
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    for name in OVERVIEWS:
        path = renders / name
        with path.open("rb") as stream:
            header = stream.read(24)
        assert header[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack_from(">II", header, 16) == (WIDTH, HEIGHT), name
        print(f"VERIFIED {path.name}: {WIDTH} × {HEIGHT} px, {path.stat().st_size:,} bytes", flush=True)


def studio(focus, direction, width):
    previous = bpy.context.scene
    scene = bpy.data.scenes.new("LAST HAVEN — Style A")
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


class Overview:
    def __init__(self, directory):
        self.directory = directory
        self.meshes = {}
        self.materials = {key: material("stage_" + key, color(key)) for key in SWATCHES}

    def prop(self, name, position, yaw=0, scale=1):
        if name not in self.meshes:
            imported = import_asset(self.directory, name)
            self.meshes[name] = next(obj.data for obj in imported if obj.type == "MESH")
            for obj in imported:
                bpy.data.objects.remove(obj, do_unlink=True)
        obj = bpy.data.objects.new(name, self.meshes[name])
        bpy.context.scene.collection.objects.link(obj)
        obj.location, obj.scale = position, (scale,) * 3
        obj.rotation_euler.z = yaw

    def actor(self, name, position, style="short", top="b77a43", bottom="525d65", skin="ca9273",
              hair_tone="44392e", height=1.0, width=1.0, yaw=0.0, clip="idle", frame=0):
        objects = import_asset(self.directory, name)
        rig = next(obj for obj in objects if obj.type == "ARMATURE")
        for obj in objects:
            if obj.type != "MESH" or not any(mod.type == "ARMATURE" for mod in obj.modifiers):
                continue
            part_name = obj.name.split(".")[0]
            if part_name.startswith("hair_") and part_name != "hair_" + style:
                obj.hide_render = True
            if name == "person":
                for slot in obj.material_slots:
                    key = slot.material.name.split(".")[0]
                    tint = {"jacket": top, "jacket_light": top, "pants": bottom, "skin": skin,
                            "skin_light": skin, "hair": hair_tone}.get(key)
                    if tint:
                        values = tuple(int(tint[i:i + 2], 16) / 255 for i in (0, 2, 4))
                        ratio = 1.11 if key.endswith("_light") else 1.0
                        slot.material = material(key, (*(linear(min(channel * ratio, 1)) for channel in values), 1.0))
        rig.location, rig.scale = position, (width, width, height)
        rig.rotation_euler.z = yaw
        rig.animation_data.use_nla = False
        track = next(track for track in rig.animation_data.nla_tracks if track.name.split(".")[0] == clip)
        strip = track.strips[0]
        rig.animation_data.action = strip.action
        rig.animation_data.action_slot = strip.action_slot
        bpy.context.scene.frame_set(frame)

    def stage(self, name, position, dimensions, key):
        mesh = MeshParts()
        mesh.box(position, dimensions, key)
        return mesh_object(name, mesh, self.materials)


def render_overviews(directory, renders):
    renders.mkdir(parents=True, exist_ok=True)

    scene = studio((0.0, 0.15, 1.10), (0.14, -1, 0.58), 9.55)
    view = Overview(directory)
    people = (
        ("short", "b77a43", "525d65", "ca9273", "44392e", 1.0, 1.0),
        ("buzz", "57807a", "5f5551", "946344", "3e332d", 1.045, 1.08),
        ("bob", "a66155", "55566b", "e1ad90", "613d31", 0.96, 0.91),
        ("medium", "758055", "4d535f", "b67d61", "382f2b", 1.02, 0.94),
        ("long", "647084", "5c514b", "d7a385", "543530", 1.0, 0.92),
        ("ponytail", "916253", "545c61", "bd8967", "362c26", 1.02, 1.0),
        ("bun", "b09b68", "4d5a52", "885d49", "3d3027", 0.96, 1.08),
        ("curly", "886782", "625c55", "a97158", "392924", 1.07, 1.02),
        ("bald", "77846b", "59606a", "956f5b", "44392e", 1.0, 1.05),
    )
    for i, look in enumerate(people):
        row, col = divmod(i, 5)
        x, y = (col - 2) * 1.43, (1.18 if row == 0 else -1.40)
        yaw = (-0.35, 0.36, 0.52, 0.28, 0.42, -0.37, -0.64, 0.2, 0.45)[i]
        lift = 0.49 if row == 0 else 0.0
        view.actor("person", (x, y, lift), *look, yaw=yaw)
        view.stage("character_plinth", (x, y, (lift - 0.16) / 2), (1.30, 1.18, lift + 0.16), "stone")
    view.actor("zombie", (2.86, -1.40, 0), yaw=0.48)
    view.stage("zombie_plinth", (2.86, -1.40, -0.08), (1.30, 1.18, 0.16), "foundation")
    scene.render.filepath = str(renders / OVERVIEWS[0])
    bpy.ops.render.render(write_still=True)

    scene = studio((0.22, 0.15, 1.23), (0.60, -1, 0.76), 14.6)
    view = Overview(directory)
    view.stage("earth", (0, 0, -0.13), (9.3, 6.7, 0.18), "earth_cut")
    view.stage("grass", (0, 0, -0.04), (9.3, 6.7, 0.08), "grass")
    view.stage("footpath", (-1.55, -2.42, 0.011), (0.94, 1.84, 0.024), "path")
    for col in range(4):
        x = -3.55 + col
        for row in range(4):
            view.prop("dev_floor", (x, row - 1.0, 0.0))
        for y, back in ((-1.5, False), (2.5, True)):
            name = "dev_wall" if back else ("dev_door" if col == 2 else "window_wall" if col in (1, 3) else "dev_wall")
            view.prop(name, (x, y, 0))
            if name == "dev_door":
                view.prop("door_leaf", (x - 0.37, y, 0), math.radians(21))
        for row in range(2):
            view.prop("roof_tile", (x, -1.0 + row, WALL_HEIGHT_M + row * 0.55))
            view.prop("roof_tile", (x, 2.0 - row, WALL_HEIGHT_M + row * 0.55), math.pi)
    for x in (-4.05, -0.05):
        for row in range(4):
            view.prop("window_wall" if row == 1 else "dev_wall", (x, row - 1.0, 0), math.pi / 2)
        gable = MeshParts()
        edge = 0.09
        points = [(x + side * edge, y, z) for side in (-1, 1)
                  for y, z in ((-1.5, 2.6), (2.5, 2.6), (0.5, 3.70))]
        gable.add(points, [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], "gable")
        mesh_object("overview_gable", gable, view.materials)
    view.prop("tree_broadleaf", (1.55, 0.93, 0), -0.2)
    view.prop("tree_conifer", (3.45, 2.0, 0), 0.42, 0.82)
    view.prop("dev_storage_box", (0.67, -1.42, 0), 0.23)
    view.prop("bush", (3.3, -1.70, 0), -0.6)
    view.prop("bush", (-3.77, -2.74, 0), 0.85, 0.75)
    view.prop("rock", (2.63, -2.37, 0), -0.16, 0.79)
    view.actor("person", (-1.64, -2.34, 0.023), style="short", yaw=0.32)
    view.actor("zombie", (1.94, -1.99, 0), yaw=-0.22)
    scene.render.filepath = str(renders / OVERVIEWS[1])
    bpy.ops.render.render(write_still=True)

    scene = studio((0, 0.16, 0.41), (0.21, -1, 0.89), 7.18)
    view = Overview(directory)
    view.stage("container_display", (-0.03, 0.88, 0.02), (4.55, 1.56, 0.50), "foundation")
    view.stage("item_display", (-0.03, -0.99, -0.015), (4.55, 1.78, 0.37), "stone")
    for name, x, yaw in (("dev_cabinet", -1.45, 0.0), ("dev_crate", -0.28, -0.15),
                        ("dev_storage_box_container", 0.70, 0.23), ("bridge_rail", 1.72, 0.25)):
        view.prop(name, (x, 0.91, 0.27), yaw, 0.68 if name == "bridge_rail" else 1.0)
    for i, name in enumerate(("item_can", "item_bottle", "item_ration", "item_bandage",
                              "item_bat", "item_blade", "item_axe", "item_pipe")):
        row, col = divmod(i, 4)
        x, y = (col - 1.5) * 1.05 - 0.03, -0.57 - row * 0.79
        view.stage("item_pad", (x, y, 0.19), (0.94, 0.69, 0.04), "trim")
        view.prop(name, (x, y, 0.21), math.radians(17), 1.4 if row == 0 else 1.0)
    scene.render.filepath = str(renders / OVERVIEWS[2])
    bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path("assets/models/style_a"))
    parser.add_argument("--renders", type=Path, default=Path("art/samples/assets_style_a"))
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    directory, renders = args.out.resolve(), args.renders.resolve()
    if not args.verify_only:
        export_all(directory)
        render_overviews(directory, renders)
    verify(directory, renders)


if __name__ == "__main__":
    main()


