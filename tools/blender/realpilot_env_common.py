"""Shared helpers of the LAST HAVEN step 2 environment pilot generators (branch art-real-env).

Used by realpilot_env_walls.py, realpilot_env_roofs.py, realpilot_env_nature.py and
realpilot_env_yards.py. Blender 5.3, background mode, from the repository root:
  blender -b --factory-startup --python-exit-code 1 --python tools/blender/realpilot_env_<part>.py

Rules of a pilot piece (the game side is scripts/presentation/realpilot_env.gd):
  * same file name, pivot and bounding box as its Style A piece under assets/models/style_a/
  * one mesh, 1 to 3 material slots named "rp_<key>"; no textures inside the GLB, the game
    replaces each slot by name with a shared material
  * vertex colours (COLOR_0) multiply the texture in game: cheap dirt, moss and rust
  * "box" materials are projected in local metres by the game, so their UVs are ignored;
    "uv" materials (door, bark, leaves, needles, chain_link) use the mesh UVs
"""

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
STYLE_A = ROOT / "assets" / "models" / "style_a"
ENV = ROOT / "assets" / "models" / "realpilot" / "env"
TEXTURES = ENV / "textures"
MAX_SURFACES = 3
BOUNDS_TOLERANCE_M = 0.03
BOUNDS_TOLERANCE_FRACTION = 0.03
WHITE = (1.0, 1.0, 1.0)


class Parts:
    """Polygons with a material key and a colour each. Blender axes: X right, Y back, Z up."""

    def __init__(self):
        self.vertices = []
        self.faces = []
        self.keys = []
        self.colors = []
        self.uvs = []

    def add(self, vertices, faces, key, color=WHITE, uvs=None):
        """uvs: one list of (u, v) per face, in face corner order (only for "uv" materials)."""
        offset = len(self.vertices)
        self.vertices.extend(tuple(v) for v in vertices)
        for index, face in enumerate(faces):
            self.faces.append(tuple(offset + i for i in face))
            self.keys.append(key)
            self.colors.append(color)
            self.uvs.append(uvs[index] if uvs else None)

    def box(self, center, size, key, color=WHITE):
        x, y, z = (value / 2 for value in size)
        corners = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                   (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
        self.add([tuple(a + b for a, b in zip(center, c)) for c in corners],
                 [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], key, color)

    def cylinder(self, start, end, radius, key, color=WHITE, sides=8, end_radius=None, caps=True):
        """A tube from start to end. UVs wrap once around (u) and run along the axis (v, in metres)."""
        axis = Vector(end) - Vector(start)
        turn = axis.to_track_quat("Z", "Y")
        top = radius if end_radius is None else end_radius
        vertices = []
        for center, r in ((start, radius), (end, top)):
            for i in range(sides):
                angle = math.tau * i / sides
                vertices.append(tuple(Vector(center) + turn @ Vector((r * math.cos(angle), r * math.sin(angle), 0))))
        faces, uvs = [], []
        length = axis.length
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((i, j, sides + j, sides + i))
            uvs.append([(i / sides, 0), ((i + 1) / sides, 0), ((i + 1) / sides, length), (i / sides, length)])
        if caps:
            faces += [tuple(reversed(range(sides))), tuple(range(sides, 2 * sides))]
            uvs += [[(0.5, 0.5)] * sides, [(0.5, 0.5)] * sides]
        self.add(vertices, faces, key, color, uvs)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(key):
    """Slot material "rp_<key>". The texture is linked for Blender previews only."""
    name = "rp_" + key
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 0.9
    colors = nodes.new("ShaderNodeVertexColor")
    colors.layer_name = "Col"
    source = None
    for extension in ("jpg", "png"):
        path = TEXTURES / f"{key}_albedo.{extension}"
        if path.exists():
            source = path
    if source is None:
        mat.node_tree.links.new(colors.outputs["Color"], shader.inputs["Base Color"])
        return mat
    image = nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(source), check_existing=True)
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mat.node_tree.links.new(image.outputs["Color"], mix.inputs["A"])
    mat.node_tree.links.new(colors.outputs["Color"], mix.inputs["B"])
    mat.node_tree.links.new(mix.outputs["Result"], shader.inputs["Base Color"])
    return mat


def make_object(name, parts, color_fn=None, bevel=0.0, bevel_segments=1, smooth_angle=None, merge=0.0005):
    """Build one mesh object from Parts.

    color_fn(point, normal, key, color) -> (r, g, b) can age the face colours by position
    (linear values, 1 = unchanged). bevel rounds sharp edges by that many metres; the bounding
    box can only shrink at corners, never grow. smooth_angle (radians) shades smooth below it.
    """
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(parts.vertices, [], parts.faces)
    mesh.update()
    keys = []
    for key in parts.keys:
        if key not in keys:
            keys.append(key)
    if len(keys) > MAX_SURFACES:
        raise ValueError(f"{name}: {len(keys)} materials, at most {MAX_SURFACES}")
    for key in keys:
        mesh.materials.append(material(key))
    uv_layer = mesh.uv_layers.new(name="UVMap")
    colors = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    for polygon, key, color, uvs in zip(mesh.polygons, parts.keys, parts.colors, parts.uvs):
        polygon.material_index = keys.index(key)
        for corner, loop in enumerate(polygon.loop_indices):
            colors.data[loop].color = (*color, 1.0)
            if uvs is not None:
                uv_layer.data[loop].uv = uvs[corner]
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if merge > 0.0:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
        bm.to_mesh(mesh)
        bm.free()
    if bevel > 0.0:
        modifier = obj.modifiers.new("Bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = bevel_segments
        modifier.limit_method = "ANGLE"
        modifier.angle_limit = math.radians(40)
        modifier.harden_normals = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier="Bevel")
        obj.select_set(False)
    mesh = obj.data
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth_angle is not None or bevel > 0.0
    if smooth_angle is not None or bevel > 0.0:
        mesh.set_sharp_from_angle(angle=smooth_angle if smooth_angle is not None else math.radians(40))
    if color_fn is not None:
        colors = mesh.color_attributes["Col"]
        for polygon in mesh.polygons:
            key = mesh.materials[polygon.material_index].name[3:]
            for loop in polygon.loop_indices:
                point = mesh.vertices[mesh.loops[loop].vertex_index].co
                base = tuple(colors.data[loop].color)[:3]
                colors.data[loop].color = (*color_fn(point, polygon.normal, key, base), 1.0)
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    return obj


def triangles(obj):
    return sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)


def bounds(obj):
    """(min, max) of the mesh in Godot axes (X right, Y up, Z towards the viewer)."""
    points = [Vector((v.co.x, v.co.z, -v.co.y)) for v in obj.data.vertices]
    low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    return low, high


def style_a_bounds(asset):
    """Bounds of the Style A piece ("buildings/house_siding"), in Godot axes."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(STYLE_A / (asset + ".glb")))
    made = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in made if obj.type == "MESH"]
    points = []
    for obj in meshes:
        for vertex in obj.data.vertices:
            world = obj.matrix_world @ vertex.co
            points.append(Vector((world.x, world.z, -world.y)))
    low = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    high = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    for obj in made:
        bpy.data.objects.remove(obj, do_unlink=True)
    return low, high


def check_bounds(obj, asset, exact_axes=""):
    """Raise when the piece does not fill the Style A bounding box.

    exact_axes: Godot axes ("x", "y", "z") the client stretches, which must match to 2 mm.
    """
    low, high = bounds(obj)
    wanted_low, wanted_high = style_a_bounds(asset)
    problems = []
    for axis, label in enumerate("xyz"):
        size = wanted_high[axis] - wanted_low[axis]
        allowed = 0.002 if label in exact_axes else max(BOUNDS_TOLERANCE_M, size * BOUNDS_TOLERANCE_FRACTION)
        for mine, theirs, end in ((low[axis], wanted_low[axis], "min"), (high[axis], wanted_high[axis], "max")):
            if abs(mine - theirs) > allowed:
                problems.append(f"{label} {end} {mine:.3f} wanted {theirs:.3f}")
    if problems:
        raise ValueError(f"{asset}: bounds differ from Style A: " + ", ".join(problems))


def export(obj, asset, max_triangles, exact_axes="", check=True):
    """Check the piece and write assets/models/realpilot/env/<asset>.glb. Returns a report line."""
    count = triangles(obj)
    if count > max_triangles:
        raise ValueError(f"{asset}: {count} triangles, budget {max_triangles}")
    if check:
        check_bounds(obj, asset, exact_axes)
    path = ENV / (asset + ".glb")
    path.parent.mkdir(parents=True, exist_ok=True)
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True, export_apply=True,
        export_yup=True, export_image_format="NONE", export_materials="EXPORT",
        export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True,
        export_normals=True, export_tangents=False, export_texcoords=True,
        export_animations=False, export_cameras=False, export_lights=False)
    low, high = bounds(obj)
    slots = ",".join(mat.name for mat in obj.data.materials)
    return f"{asset}: {count} triangles, surfaces {slots}, size {tuple(round(v, 3) for v in (high - low))}"


def remove(obj):
    mesh = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)
