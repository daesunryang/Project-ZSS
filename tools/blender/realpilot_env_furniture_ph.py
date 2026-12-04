"""Realistic furniture pilot, part 4: pieces rebuilt from CC0 Poly Haven scans.

The originals are NOT in the repository (user-approved downloads, md5 checked, kept in
D:/LAST-HAVEN/Project-ZSS-downloads/polyhaven/models; override with ZSS_POLYHAVEN_MODELS).
Each piece is: import the 1K glTF -> join -> collapse-decimate to the triangle budget ->
bake the base colour texture into vertex colour (blurred, the scan's own texture is not
shipped) -> assign the shared texture layers per face -> stretch onto the Style A bounds ->
bake contact shadows -> export through the common exporter (one opaque surface, no new
material, no per-piece texture).

Run after realpilot_env_furniture2/3/4.py: it overwrites the hand-built piece of the same
name. Without the originals it stops with a message and changes nothing.

    blender -b --factory-startup --python tools/blender/realpilot_env_furniture_ph.py
    blender ... --python tools/blender/realpilot_env_furniture_ph.py -- --only sofa
"""
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_env_common as common  # noqa: E402
import realpilot_env_furniture_kit as kit  # noqa: E402
from realpilot_env_furniture2 import PAINT  # noqa: E402

SOURCE = Path(os.environ.get("ZSS_POLYHAVEN_MODELS", "D:/LAST-HAVEN/Project-ZSS-downloads/polyhaven/models"))
BLUR_PX = 96  # the base colour is averaged down to this size before it is sampled
FIT_LIMIT = 0.25  # scans are stretched further than hand-built pieces (PROVISIONAL)


def _linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def _base_colour_image(material):
    if material is None or not material.use_nodes:
        return None
    for node in material.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            socket = node.inputs["Base Color"]
            if socket.is_linked and socket.links[0].from_node.type == "TEX_IMAGE":
                return socket.links[0].from_node.image
    return None


def _small(image):
    """Block-average an image to BLUR_PX squared, linear RGB rows."""
    copy = image.copy()
    copy.scale(BLUR_PX, BLUR_PX)
    pixels = list(copy.pixels)
    bpy.data.images.remove(copy)
    return [(_linear(pixels[i]), _linear(pixels[i + 1]), _linear(pixels[i + 2])) for i in range(0, len(pixels), 4)]


def load(model, scale=1.0, yaw=0.0, offset=(0.0, 0.0, 0.0)):
    """Import one scan as a single object with a "Scan" corner colour (linear base colour)."""
    folder = SOURCE / model
    files = sorted(folder.glob("*.gltf")) if folder.is_dir() else []
    if not files:
        raise FileNotFoundError(f"Poly Haven original missing: {folder}")
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(files[0]))
    meshes = [obj for obj in bpy.context.scene.objects if obj not in before and obj.type == "MESH"]
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    for obj in meshes:
        mesh = obj.data
        colours = mesh.color_attributes.new(name="Scan", type="FLOAT_COLOR", domain="CORNER")
        uv = mesh.uv_layers.active
        cache = {}
        for polygon in mesh.polygons:
            material = mesh.materials[polygon.material_index] if mesh.materials else None
            image = _base_colour_image(material)
            if image is not None and image.name not in cache:
                cache[image.name] = _small(image)
            for loop in polygon.loop_indices:
                tone = (0.5, 0.5, 0.5)
                if image is not None and uv is not None:
                    u, v = uv.data[loop].uv
                    px = min(BLUR_PX - 1, int((u % 1.0) * BLUR_PX))
                    py = min(BLUR_PX - 1, int((v % 1.0) * BLUR_PX))
                    tone = cache[image.name][py * BLUR_PX + px]
                colours.data[loop].color = (*tone, 1.0)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    matrix = Matrix.Translation(offset) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Scale(scale, 4)
    obj.data.transform(matrix)
    for other in list(bpy.context.scene.objects):
        if other not in before and other is not obj:
            bpy.data.objects.remove(other)
    return obj


def finish(name, asset, objects, budget, classify, ao=0.75, smooth=50):
    """Join, decimate to the budget, give every face a shared layer and colour, fit, shade."""
    for other in bpy.context.scene.objects:
        other.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = objects[0]
    obj.name = name
    mesh = obj.data
    mesh.calc_loop_triangles()
    count = len(mesh.loop_triangles)
    if count > budget * 0.94:
        modifier = obj.modifiers.new("Decimate", "DECIMATE")
        modifier.ratio = budget * 0.94 / count
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="Decimate")
    mesh = obj.data
    scan = mesh.color_attributes["Scan"]
    tones = [tuple(item.color)[:3] for item in scan.data]
    faces = []
    for polygon in mesh.polygons:
        total = [0.0, 0.0, 0.0]
        for loop in polygon.loop_indices:
            for i in range(3):
                total[i] += tones[loop][i] / polygon.loop_total
        faces.append(classify(polygon.center, polygon.normal, tuple(total)))
    mesh.materials.clear()
    keys = []
    for key, _fn in faces:
        if key not in keys:
            keys.append(key)
            mesh.materials.append(common.material(key))
    for name_ in [attribute.name for attribute in mesh.color_attributes if attribute.name not in ("Scan",)]:
        mesh.color_attributes.remove(mesh.color_attributes[name_])
    colours = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    scan = mesh.color_attributes["Scan"]
    for polygon, (key, fn) in zip(mesh.polygons, faces):
        polygon.material_index = keys.index(key)
        polygon.use_smooth = True
        for loop in polygon.loop_indices:
            colours.data[loop].color = (*kit.clamp3(fn(tones[loop])), 1.0)
    mesh.color_attributes.remove(mesh.color_attributes["Scan"])
    while len(mesh.uv_layers) > 1:
        mesh.uv_layers.remove(mesh.uv_layers[-1])
    if mesh.uv_layers:
        mesh.uv_layers[0].name = "UVMap"
    mesh.set_sharp_from_angle(angle=math.radians(smooth))
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("Col")
    limit = kit.FIT_LIMIT
    kit.FIT_LIMIT = FIT_LIMIT
    try:
        kit.fit(obj, asset)
    finally:
        kit.FIT_LIMIT = limit
    if ao > 0.0:
        kit.bake_ao(obj, ao)
    return obj


def gain(amount, floor=0.0):
    return lambda tone: tuple(max(floor, channel * amount) for channel in tone)


def sofa(asset):
    """sofa_02 (https://polyhaven.com/a/sofa_02): a worn two-seat couch."""
    obj = load("sofa_02")

    def classify(center, normal, tone):
        if center.z < 0.085:
            return "wood_furniture", gain(2.2)
        return "fabric", gain(1.9)
    return finish("sofa", asset, [obj], 1500, classify)


def school_desk(asset):
    """SchoolDesk_01 + SchoolChair_01: one pupil's desk with its chair pulled out (-Y)."""
    desk = load("SchoolDesk_01", scale=0.88, offset=(0.0, 0.07, 0.0))
    chair = load("SchoolChair_01", scale=0.775, yaw=180.0, offset=(0.0, -0.49, 0.0))

    def classify(center, normal, tone):
        warm = tone[0] > tone[2] * 1.35 and tone[0] > 0.08
        if warm:
            return "wood_furniture", gain(2.4)
        return PAINT, gain(1.6)
    return finish("school_desk", asset, [desk, chair], 1500, classify)


MODELS = {
    "sofa": (("buildings/sofa",), sofa, 1600),
    "school_desk": (("buildings/school_desk",), school_desk, 1600),
}

if __name__ == "__main__":
    kit.run(MODELS, "furniture_ph")
