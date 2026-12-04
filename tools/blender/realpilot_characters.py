"""Generate the LAST HAVEN "step 2" pilot characters (MPFB2 body, CC0 photo textures).

This is a comparison pilot on branch art-real-pilot. It is not the Style A pipeline.

Needs (see assets/models/realpilot/LICENSES.md for sources and licences):
  * Blender 5.3 with the MPFB 2.0.18 extension installed from extensions.blender.org
      blender --command extension install-file -r user_default -e add-on-mpfb-v2.0.18.zip
  * the extracted MakeHuman system asset pack (makehuman_system_assets_cc0.zip)
  * ambientCG Leaking003, Ground054 and Fabric061 (1K-JPG), each extracted to its own folder

Run Blender in background from the repository root (no --factory-startup: the
extension must load):
  blender -b --python-exit-code 1 --python tools/blender/realpilot_characters.py -- \
      --assets <Project-ZSS-downloads>/makehuman_system_assets/extracted \
      --textures <Project-ZSS-downloads>/ambientcg
      --mixamo <Project-ZSS-downloads>/mixamo
Add --preview <folder> to also write quick front and side PNGs of each model.

Output: assets/models/realpilot/person.glb and zombie.glb. Each has one skinned
mesh "body" with two surfaces (skin, outfit atlas) and a far mesh "lod_body".

With --mixamo the body keeps MPFB's "mixamo" skeleton (mixamorig:* bones with
fingers) and the downloaded Mixamo clips are baked under the game's clip names
(see realpilot_mixamo.py). A palm socket bone b_hand_r holds the weapon.
Without --mixamo the first pilot is rebuilt: eleven or twelve Style A bones and
the Style A procedural clips.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets_style_a_actors as style_a  # noqa: E402
import realpilot_mixamo as mixamo  # noqa: E402

from bl_ext.user_default.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.user_default.mpfb.services.targetservice import TargetService  # noqa: E402

MODEL_HEIGHT = 1.75
TEXTURE_SIZE = 1024
NEAR_TRIANGLES = 14600
FAR_TRIANGLES = 2900
SIDES = (("l", 1), ("r", -1))
SIDES_MIXAMO = (("l", "Left"), ("r", "Right"))
# Outfit atlas cells in pixels: x0, y0, x1, y1 (origin bottom left, like UV space).
CELLS = {
    "suit": (0, 384, 640, 1024),
    "shoes": (640, 640, 1024, 1024),
    "hair": (640, 256, 1024, 640),
    "eyes": (0, 128, 256, 384),
    "brows": (256, 128, 512, 384),
    "lashes": (512, 256, 640, 384),
}
CUTOUT = ("hair", "brows", "lashes")
CELL_BORDER = 4
CHECK_PANEL = (534, 450)
CHARACTERS = {
    "person": {
        "macro": {"gender": 1.0, "age": 0.5, "muscle": 0.62, "weight": 0.52, "height": 0.55},
        "skin": "skins/young_asian_male/young_asian_male.mhmat",
        "suit": "clothes/male_casualsuit05/male_casualsuit05.mhclo",
        "shoes": "clothes/shoes03/shoes03.mhclo",
        "hair": "hair/short04/short04.mhclo",
        "brows": "eyebrows/eyebrow001/eyebrow001.mhclo",
        "budget": {"body": 0.50, "suit": 0.62, "shoes": 0.34},
        "zombie": False,
    },
    "zombie": {
        "macro": {"gender": 1.0, "age": 0.62, "muscle": 0.30, "weight": 0.22, "height": 0.55},
        "skin": "skins/young_asian_male/young_asian_male.mhmat",
        "suit": "clothes/male_casualsuit04/male_casualsuit04.mhclo",
        "shoes": "clothes/shoes02/shoes02.mhclo",
        "hair": "hair/short02/short02.mhclo",
        "brows": "eyebrows/eyebrow006/eyebrow006.mhclo",
        "budget": {"body": 0.44, "suit": 0.80, "shoes": 0.36},
        "zombie": True,
    },
}
EYES = "eyes/low-poly/low-poly.mhclo"
LASHES = "eyelashes/eyelashes01/eyelashes01.mhclo"
# Game-engine rig bone -> Style A bone. Hands are handled per character.
BONE_MAP = {
    "Root": "root", "pelvis": "root",
    "spine_01": "torso", "spine_02": "torso", "spine_03": "torso",
    "clavicle_l": "torso", "clavicle_r": "torso",
    "neck_01": "head", "head": "head",
    "upperarm_l": "arm_l", "upperarm_r": "arm_r",
    "lowerarm_l": "forearm_l", "lowerarm_r": "forearm_r",
    "thigh_l": "leg_l", "thigh_r": "leg_r",
    "calf_l": "shin_l", "calf_r": "shin_r", "foot_l": "shin_l", "foot_r": "shin_r",
    "ball_l": "shin_l", "ball_r": "shin_r",
}
FINGERS = ("index", "middle", "ring", "pinky")
STYLE_A_LIMBS = dict(style_a.LIMBS)
# Rest-pose (MPFB units, metres) tears in the zombie clothes: the body shows through.
TEAR_SHIN_TOP = 0.36
TEAR_BELLY = (Vector((-0.085, -0.10, 1.03)), 0.075)
TEAR_SHOULDER = (Vector((0.15, -0.03, 1.33)), 0.070)
TEAR_BODY_MARGIN = 0.030
TEAR_SINK = 0.012


def log(*values):
    print("[realpilot]", *values, flush=True)


# ---------------------------------------------------------------- textures

def load_pixels(path, size):
    image = bpy.data.images.load(str(path))
    image.scale(size[0], size[1])
    pixels = np.empty(size[0] * size[1] * 4, np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    return pixels.reshape(size[1], size[0], 4)


def new_image(name, pixels):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width, height, alpha=True)
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.clip(pixels, 0, 1).astype(np.float32).ravel())
    image.pack()
    return image


def grey(pixels):
    return pixels[..., :3] @ np.array((0.30, 0.59, 0.11), np.float32)


class Grime:
    """CC0 ambientCG overlays, tiled to any size."""

    def __init__(self, directory):
        def one(folder, suffix):
            return load_pixels(directory / folder / f"{folder}_{suffix}.jpg", (TEXTURE_SIZE, TEXTURE_SIZE))
        self.leak = one("Leaking003_1K-JPG", "Opacity")[..., 0]
        self.mud = one("Ground054_1K-JPG", "Color")[..., :3]
        self.weave = grey(one("Fabric061_1K-JPG", "Color"))

    @staticmethod
    def fit(layer, shape, shift=(0, 0), repeat=1):
        rows = (np.arange(shape[0]) * repeat * layer.shape[0] // shape[0] + shift[0]) % layer.shape[0]
        columns = (np.arange(shape[1]) * repeat * layer.shape[1] // shape[1] + shift[1]) % layer.shape[1]
        return layer[np.ix_(rows, columns)]

    def blotches(self, shape, shift, cells=16):
        """Low-frequency patches made from the leak mask (no visible streaks)."""
        size = self.leak.shape[0]
        coarse = np.roll(self.leak, shift, (0, 1)).reshape(cells, size // cells, cells, size // cells).mean((1, 3))
        coarse = (coarse - coarse.min()) / max(float(coarse.max() - coarse.min()), 1e-4)
        rows = np.linspace(0, cells - 1, shape[0])
        columns = np.linspace(0, cells - 1, shape[1])
        wide = np.stack([np.interp(columns, np.arange(cells), row) for row in coarse])
        return np.stack([np.interp(rows, np.arange(cells), column) for column in wide.T]).T

    def weave_detail(self, pixels, strength):
        weave = self.fit(self.weave, pixels.shape[:2], repeat=6)
        weave = weave / max(float(weave.mean()), 1e-4)
        pixels[..., :3] *= (1 - strength + strength * weave)[..., None]

    def dirty(self, pixels, amount, blood, seed):
        shape = pixels.shape[:2]
        streaks = self.fit(self.leak, shape, (seed * 97, seed * 211))
        blotches = np.clip(self.fit(self.leak, shape, (seed * 389, seed * 53), 2)[::-1, ::-1] * 1.6 - 0.25, 0, 1)
        mud = self.fit(self.mud, shape, (seed * 31, seed * 71), 2)
        mud = mud * np.array((0.62, 0.55, 0.42), np.float32)
        mask = np.clip(streaks * 0.75 + blotches * 0.55, 0, 1)[..., None] * amount
        pixels[..., :3] = pixels[..., :3] * (1 - mask) + pixels[..., :3] * mud * 1.9 * mask
        if blood > 0:
            stain = np.clip(self.fit(self.leak, shape, (seed * 149, seed * 17))[:, ::-1] * 2.2 - 0.95, 0, 1)
            stain = (stain * blood)[..., None]
            dried = np.array((0.30, 0.055, 0.045), np.float32)
            pixels[..., :3] = pixels[..., :3] * (1 - stain) + dried * (0.55 + 0.45 * pixels[..., :3]) * stain


def zombie_skin(pixels, grime):
    tone = grey(pixels)[..., None]
    rgb = pixels[..., :3] * 0.42 + tone * 0.58
    rgb = rgb * np.array((0.80, 0.88, 0.76), np.float32) * 0.86
    # Sunken, bruised look: darker where the photo skin is already darker.
    rgb *= np.clip(0.55 + tone * 0.85, 0.5, 1.05)
    # Bruised, mottled patches and a little soil. Blood is painted per vertex.
    shape = pixels.shape[:2]
    bruise = np.clip(grime.blotches(shape, (130, 610), 32) * 1.9 - 0.75, 0, 1)[..., None]
    rgb = rgb * (1 - bruise * 0.42) + rgb * np.array((0.62, 0.48, 0.58), np.float32) * bruise * 0.42
    soil = np.clip(grime.blotches(shape, (700, 90), 16) * 1.7 - 0.6, 0, 1)[..., None]
    mud = grime.fit(grime.mud, shape, (11, 5), 3) * np.array((0.62, 0.55, 0.42), np.float32)
    rgb = rgb * (1 - soil * 0.5) + rgb * mud * 2.0 * soil * 0.5
    pixels[..., :3] = rgb


def texture_of(obj):
    for material in obj.data.materials:
        for node in material.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image and "normal" not in node.image.name.lower():
                return Path(bpy.path.abspath(node.image.filepath))
    raise RuntimeError("No diffuse texture on " + obj.name)


def build_material(name, image, cutout, painted=False):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    if painted:
        paint = nodes.new("ShaderNodeVertexColor")
        paint.layer_name = "Col"
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        links.new(texture.outputs["Color"], mix.inputs["A"])
        links.new(paint.outputs["Color"], mix.inputs["B"])
        links.new(mix.outputs["Result"], shader.inputs["Base Color"])
    else:
        links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.86 if cutout else 0.62
    shader.inputs["Metallic"].default_value = 0.0
    if cutout:
        # A Round node is exported as glTF alphaMode MASK (alpha scissor in Godot).
        clip = nodes.new("ShaderNodeMath")
        clip.operation = "ROUND"
        links.new(texture.outputs["Alpha"], clip.inputs[0])
        links.new(clip.outputs[0], shader.inputs["Alpha"])
        material.use_backface_culling = False
    else:
        material.use_backface_culling = True
    return material


# ---------------------------------------------------------------- body

def rotate_about_head(rig, bone, rotation):
    world = rig.matrix_world @ bone.matrix
    head = world.to_translation()
    turned = Matrix.Translation(head) @ rotation.to_4x4() @ Matrix.Translation(-head) @ world
    bone.matrix = rig.matrix_world.inverted() @ turned
    bpy.context.view_layer.update()


def aim_bone(rig, name, direction):
    bone = rig.pose.bones[name]
    current = (rig.matrix_world @ bone.matrix).to_3x3() @ Vector((0, 1, 0))
    rotate_about_head(rig, bone, current.rotation_difference(Vector(direction).normalized()).to_matrix())


def head_of(rig, name):
    return (rig.matrix_world @ rig.pose.bones[name].matrix).to_translation()


def palm_normal(rig, side):
    along = head_of(rig, "middle_01_" + side) - head_of(rig, "hand_" + side)
    across = head_of(rig, "index_01_" + side) - head_of(rig, "pinky_01_" + side)
    normal = along.cross(across).normalized()
    return -normal if side == "r" else normal


def pose_like_style_a(rig, zombie):
    """Arms hang like the Style A rest pose; fingers curl enough to hold a handle."""
    for side, sign in SIDES:
        shoulder, elbow, wrist = (Vector(p) for p in STYLE_A_LIMBS[side][:3])
        aim_bone(rig, "upperarm_" + side, elbow - shoulder)
        aim_bone(rig, "lowerarm_" + side, wrist - elbow)
        # Turn the palm towards the thigh.
        forearm = rig.pose.bones["lowerarm_" + side]
        axis = ((rig.matrix_world @ forearm.matrix).to_3x3() @ Vector((0, 1, 0))).normalized()
        inward = Vector((-sign, 0, 0))
        normal = palm_normal(rig, side)
        flat = (normal - axis * normal.dot(axis)).normalized()
        goal = (inward - axis * inward.dot(axis)).normalized()
        angle = math.atan2(axis.dot(flat.cross(goal)), flat.dot(goal))
        log("palm twist", side, round(math.degrees(angle), 1))
        rotate_about_head(rig, forearm, Matrix.Rotation(angle * 0.45, 3, axis))
        rotate_about_head(rig, rig.pose.bones["hand_" + side], Matrix.Rotation(angle * 0.55, 3, axis))
        normal = palm_normal(rig, side)
        along = (head_of(rig, "middle_01_" + side) - head_of(rig, "hand_" + side)).normalized()
        curl_axis = along.cross(normal).normalized()
        grip = side == "r" and not zombie
        for finger_index, finger in enumerate(FINGERS):
            for joint, degrees in ((1, 62 if grip else 22), (2, 72 if grip else 26), (3, 48 if grip else 18)):
                bone = rig.pose.bones[f"{finger}_0{joint}_{side}"]
                rotate_about_head(rig, bone, Matrix.Rotation(math.radians(degrees + finger_index * 3), 3, curl_axis))
        if grip:
            for joint, degrees in ((2, 26), (3, 34)):
                rotate_about_head(rig, rig.pose.bones[f"thumb_0{joint}_{side}"],
                                  Matrix.Rotation(math.radians(degrees), 3, curl_axis))


def torn(point, margin):
    ragged = noise.noise(point * 31) * 0.035
    if point.x > 0 and point.z < TEAR_SHIN_TOP + margin + ragged:
        return True
    for centre, radius in (TEAR_BELLY, TEAR_SHOULDER):
        if (point - centre).length < radius + margin + ragged * 0.6:
            return True
    return False


def tear_clothes(base, suit):
    """Open the delete group under the tears and cut the cloth with a ragged edge."""

    for modifier in base.modifiers:
        if modifier.type != "MASK" or modifier.vertex_group == "body":
            continue
        group = base.vertex_groups[modifier.vertex_group]
        if "casualsuit" not in group.name.lower():
            continue
        opened = [v.index for v in base.data.vertices if torn(v.co, TEAR_BODY_MARGIN)]
        group.remove(opened)
        log("tear: body vertices shown again", len(opened), group.name)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = suit
    suit.select_set(True)
    # Triangles give a ragged edge instead of square steps.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh = suit.data
    doomed = [p.index for p in mesh.polygons if torn(p.center, 0.0)]
    for polygon in mesh.polygons:
        polygon.select = False
    for edge in mesh.edges:
        edge.select = False
    for vertex in mesh.vertices:
        vertex.select = False
    for index in doomed:
        mesh.polygons[index].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")
    log("tear: cloth faces removed", len(doomed))


def freeze(obj, depsgraph_objects):
    """Replace modifiers (masks, MPFB armature) by the mesh they produce."""
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
    depsgraph_objects.append((obj, mesh))


def decimate(obj, ratio):
    if ratio >= 0.999:
        return
    modifier = obj.modifiers.new("Budget", "DECIMATE")
    modifier.ratio = ratio
    modifier.use_collapse_triangulate = True
    with bpy.context.temp_override(object=obj, active_object=obj):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def triangles(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def into_cell(obj, cell):
    x0, y0, x1, y1 = (value / TEXTURE_SIZE for value in CELLS[cell])
    inset = (CELL_BORDER + 1.5) / TEXTURE_SIZE
    for loop in obj.data.uv_layers.active.data:
        u = min(max(loop.uv.x, 0.0), 1.0)
        v = min(max(loop.uv.y, 0.0), 1.0)
        loop.uv = (x0 + inset + u * (x1 - x0 - 2 * inset), y0 + inset + v * (y1 - y0 - 2 * inset))


def merge_weights(obj, zombie):
    mapping = dict(BONE_MAP)
    for side, _ in SIDES:
        target = "hand_r" if side == "r" and not zombie else "forearm_" + side
        mapping["hand_" + side] = target
        for finger in FINGERS + ("thumb",):
            for joint in (1, 2, 3):
                mapping[f"{finger}_0{joint}_{side}"] = target
    index_to_target = {g.index: mapping[g.name] for g in obj.vertex_groups if g.name in mapping}
    weights = []
    for vertex in obj.data.vertices:
        merged = {}
        for element in vertex.groups:
            target = index_to_target.get(element.group)
            if target is not None and element.weight > 0:
                merged[target] = merged.get(target, 0.0) + element.weight
        if not merged:
            merged = {"root": 1.0}
        # glTF keeps four influences. Keep the strongest and normalise.
        strongest = sorted(merged.items(), key=lambda item: -item[1])[:4]
        total = sum(weight for _, weight in strongest)
        weights.append([(name, weight / total) for name, weight in strongest])
    obj.vertex_groups.clear()
    groups = {}
    for index, pairs in enumerate(weights):
        for name, weight in pairs:
            if name not in groups:
                groups[name] = obj.vertex_groups.new(name="b_" + name)
            groups[name].add([index], weight, "REPLACE")


def make_rig(name, joints, zombie):
    skeleton = bpy.data.armatures.new(name + "_skeleton")
    rig = bpy.data.objects.new(name + "_rig", skeleton)
    bpy.context.scene.collection.objects.link(rig)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    add = style_a.add_bone
    add(skeleton, "root", (0, 0, 0), (0, 0, 0.33))
    add(skeleton, "torso", joints["waist"], joints["neck"], "root")
    add(skeleton, "head", joints["neck"], joints["crown"], "torso")
    for side, _ in SIDES:
        add(skeleton, "arm_" + side, joints["shoulder_" + side], joints["elbow_" + side], "torso")
        add(skeleton, "forearm_" + side, joints["elbow_" + side], joints["wrist_" + side], "arm_" + side)
        add(skeleton, "leg_" + side, joints["hip_" + side], joints["knee_" + side], "root")
        add(skeleton, "shin_" + side, joints["knee_" + side], joints["ankle_" + side], "leg_" + side)
    if not zombie:
        add(skeleton, "hand_r", joints["palm_r"], joints["palm_r"] + style_a.GRIP_UP * 0.088, "forearm_r")
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def paint_zombie(obj, joints):
    """Blood at the mouth, chest and hands, grime in patches. Multiplies the textures."""
    layer = obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    obj.data.color_attributes.active_color = layer
    obj.data.color_attributes.render_color_index = obj.data.color_attributes.find("Col")
    mouth = joints["mouth"].copy()
    # The marker sits inside the jaw. Move it to the lips.
    mouth.y = min(v.co.y for v in obj.data.vertices if abs(v.co.x) < 0.03 and abs(v.co.z - mouth.z) < 0.02)
    mouth.z -= 0.012
    blood = Vector((0.40, 0.065, 0.055))
    dirt = Vector((0.60, 0.56, 0.47))
    for vertex in obj.data.vertices:
        point = vertex.co
        offset = point - mouth
        wet = 0.0
        if offset.y < 0.07:
            stretch = 0.30 if offset.z < 0 else 2.2
            reach = math.sqrt(offset.x ** 2 * 1.4 + (offset.z * stretch) ** 2 + offset.y ** 2 * 0.5)
            wet = max(0.0, 1 - reach / 0.105)
            wet *= 0.65 + 0.7 * noise.noise(point * 37)
        for side, _ in SIDES:
            hand = (point - joints["palm_" + side]).length
            wet = max(wet, (1.45 - hand / 0.12) * (0.75 + 0.6 * noise.noise(point * 29)))
        for index in (0, 1):
            wound = (point - joints[f"wound_{index}"]).length
            wet = max(wet, (1 - wound / 0.15) * (1.15 + 0.5 * noise.noise(point * 23)))
        gash = point - joints["shin_tear"]
        if point.x > 0 and abs(gash.z + 0.10) < 0.16:
            wet = max(wet, (1 - abs(gash.z + 0.10) / 0.16) * (0.5 + 0.9 * noise.noise(point * 19)))
        wet = min(1.0, max(0.0, wet)) ** 0.8
        patch = min(1.0, max(0.0, noise.noise(point * 6.5 + Vector((3.1, 0, 0))) * 2.2 - 0.25))
        tone = Vector((1, 1, 1)).lerp(dirt, patch * 0.8)
        tone = Vector(a * b for a, b in zip(tone, Vector((1, 1, 1)).lerp(blood, wet)))
        layer.data[vertex.index].color = (tone.x, tone.y, tone.z, 1.0)


def keep_bone_weights(obj, rig):
    """Drop helper groups, keep four bone influences per vertex and normalise them."""
    bones = {b.name for b in rig.data.bones if b.use_deform}
    names = {g.index: g.name for g in obj.vertex_groups if g.name in bones}
    weights = []
    for vertex in obj.data.vertices:
        found = sorted(((names[e.group], e.weight) for e in vertex.groups if e.group in names and e.weight > 0),
                       key=lambda item: -item[1])[:4]
        if not found:
            found = [(mixamo.bone(mixamo.HIPS), 1.0)]
        total = sum(weight for _, weight in found)
        weights.append([(group, weight / total) for group, weight in found])
    obj.vertex_groups.clear()
    groups = {}
    for index, pairs in enumerate(weights):
        for group, weight in pairs:
            if group not in groups:
                groups[group] = obj.vertex_groups.new(name=group)
            groups[group].add([index], weight, "REPLACE")


def build(name, assets, grime, clips=None):
    spec = CHARACTERS[name]
    zombie = spec["zombie"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
    macro = TargetService.get_default_macro_info_dict()
    macro.update(spec["macro"])
    macro["race"] = {"asian": 1.0, "caucasian": 0.0, "african": 0.0}
    base = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
    mpfb_rig = HumanService.add_builtin_rig(base, "mixamo" if clips else "game_engine")
    HumanService.set_character_skin(str(assets / spec["skin"]), base, skin_type="GAMEENGINE")
    parts = {"body": base}
    for cell, kind, relative in (("suit", "Clothes", spec["suit"]), ("shoes", "Clothes", spec["shoes"]),
                                 ("hair", "Hair", spec["hair"]), ("eyes", "Eyes", EYES),
                                 ("brows", "Eyebrows", spec["brows"]), ("lashes", "Eyelashes", LASHES)):
        parts[cell] = HumanService.add_mhclo_asset(str(assets / relative), base, asset_type=kind,
                                                   subdiv_levels=0, material_type="GAMEENGINE")
    sources = {cell: texture_of(obj) for cell, obj in parts.items()}
    if zombie:
        tear_clothes(base, parts["suit"])

    # The mouth marker is a helper cube that the masks remove later.
    bpy.context.view_layer.update()
    marker = base.vertex_groups["joint-mouth"].index
    for modifier in base.modifiers:
        modifier.show_viewport = modifier.type != "MASK"
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    whole = base.evaluated_get(graph).data
    cube = [v.co.copy() for v in whole.vertices if any(g.group == marker for g in v.groups)]
    mouth = sum(cube, Vector()) / len(cube)
    for modifier in base.modifiers:
        modifier.show_viewport = True

    joints = {"mouth": mouth}
    if clips:
        source, made, actions = mixamo.load_source(clips / (mixamo.PERSON_CLIPS["idle"]["file"] + ".fbx"))
        mixamo.match_rest_pose(mpfb_rig, source)
        mixamo.unload_source(made, actions)
        for side, label in SIDES_MIXAMO:
            wrist = head_of(mpfb_rig, mixamo.bone(label + "Hand"))
            joints["palm_" + side] = wrist.lerp(head_of(mpfb_rig, mixamo.bone(label + "HandMiddle1")), 0.78)
    else:
        pose_like_style_a(mpfb_rig, zombie)
        joints.update(waist=head_of(mpfb_rig, "spine_01"), neck=head_of(mpfb_rig, "neck_01"))
        head = mpfb_rig.pose.bones["head"]
        joints["crown"] = (mpfb_rig.matrix_world @ head.matrix) @ Vector((0, head.length, 0))
        for side, _ in SIDES:
            for label, bone in (("shoulder", "upperarm"), ("elbow", "lowerarm"), ("wrist", "hand"),
                                ("hip", "thigh"), ("knee", "calf"), ("ankle", "foot")):
                joints[f"{label}_{side}"] = head_of(mpfb_rig, f"{bone}_{side}")
            wrist, knuckle = joints["wrist_" + side], head_of(mpfb_rig, "middle_01_" + side)
            joints["palm_" + side] = wrist.lerp(knuckle, 0.78) + palm_normal(mpfb_rig, side) * 0.026

    frozen = []
    for obj in parts.values():
        freeze(obj, frozen)
    for obj, mesh in frozen:
        obj.modifiers.clear()
        obj.parent = None
        if obj.data.shape_keys:
            obj.shape_key_clear()
        obj.data = mesh
    if clips:
        # The T-pose becomes the rest pose that the clips are measured from.
        mixamo.apply_rest_pose(mpfb_rig)
    else:
        bpy.data.objects.remove(mpfb_rig, do_unlink=True)

    # Metres, feet on the ground, Style A height.
    low = min((obj.matrix_world @ v.co).z for obj in parts.values() for v in obj.data.vertices)
    top = max((obj.matrix_world @ v.co).z for obj in parts.values() for v in obj.data.vertices)
    scale = MODEL_HEIGHT / (top - low)
    fit = Matrix.Scale(scale, 4) @ Matrix.Translation((0, 0, -low))
    for obj in parts.values():
        obj.data.transform(fit @ obj.matrix_world)
        obj.matrix_world = Matrix.Identity(4)
    joints = {key: fit @ value for key, value in joints.items()}
    if clips:
        mpfb_rig.data.transform(fit @ mpfb_rig.matrix_world)
        mpfb_rig.matrix_world = Matrix.Identity(4)
    if zombie:
        # Body skin just outside a hole sits under intact cloth: sink it so it cannot poke through.
        unfit = fit.inverted()
        body_mesh = parts["body"].data
        for vertex in body_mesh.vertices:
            rest = unfit @ vertex.co
            if torn(rest, TEAR_BODY_MARGIN + 0.02) and not torn(rest, -0.012) and rest.z > 0.2:
                vertex.co -= vertex.normal * TEAR_SINK
        for index, (centre, radius) in enumerate((TEAR_BELLY, TEAR_SHOULDER)):
            joints[f"wound_{index}"] = fit @ centre
        joints["shin_tear"] = fit @ Vector((0.14, -0.03, TEAR_SHIN_TOP))
    log(name, "height before scaling", round(top - low, 3), "scale", round(scale, 3))

    for cell, ratio in spec["budget"].items():
        before = triangles(parts[cell])
        decimate(parts[cell], ratio)
        log(name, cell, "triangles", before, "->", triangles(parts[cell]))

    # Textures: 1024 skin, 1024 outfit atlas.
    skin = load_pixels(sources["body"], (TEXTURE_SIZE, TEXTURE_SIZE))
    skin[..., 3] = 1
    atlas = np.zeros((TEXTURE_SIZE, TEXTURE_SIZE, 4), np.float32)
    atlas[..., :3] = 0.2
    for cell, (x0, y0, x1, y1) in CELLS.items():
        pixels = load_pixels(sources[cell], (x1 - x0, y1 - y0))
        if cell in CUTOUT:
            # Thin strands survive the alpha scissor; a clear border stops atlas bleeding.
            pixels[..., 3] = np.clip(pixels[..., 3] * {"hair": 0.8, "brows": 2.0, "lashes": 1.2}[cell], 0, 1)
            for edge in (np.s_[:CELL_BORDER], np.s_[-CELL_BORDER:]):
                pixels[edge, :, 3] = 0
                pixels[:, edge, 3] = 0
        else:
            pixels[..., 3] = 1
        if cell == "eyes" and not zombie:
            pixels[..., :3] *= np.array((0.62, 0.58, 0.56), np.float32)
        if cell == "suit":
            grime.weave_detail(pixels, 0.22)
        if zombie:
            if cell in ("suit", "shoes"):
                tone = grey(pixels)[..., None]
                pixels[..., :3] = (pixels[..., :3] * 0.55 + tone * 0.45) * np.array((0.74, 0.76, 0.70), np.float32)
                grime.dirty(pixels, 0.85, 1.0 if cell == "suit" else 0.4, 5 if cell == "suit" else 8)
            elif cell == "eyes":
                tone = grey(pixels)[..., None]
                clouded = np.array((0.52, 0.55, 0.47), np.float32)
                pixels[..., :3] = (pixels[..., :3] * 0.3 + tone * 0.7) * 0.55 + clouded * 0.45
            elif cell == "hair":
                pixels[..., :3] *= np.array((0.62, 0.62, 0.58), np.float32)
                # Thinning, patchy hair.
                pixels[..., 3] *= np.clip(1.25 - grime.blotches(pixels.shape[:2], (300, 420), 8) * 1.1, 0, 1)
        atlas[y0:y1, x0:x1] = pixels
        into_cell(parts[cell], cell)
    if zombie:
        zombie_skin(skin, grime)
    skin_material = build_material("rp_skin", new_image(f"rp_{name}_skin", skin), False, zombie)
    outfit_material = build_material("rp_outfit", new_image(f"rp_{name}_outfit", atlas), True, zombie)
    for cell, obj in parts.items():
        obj.data.materials.clear()
        obj.data.materials.append(skin_material if cell == "body" else outfit_material)
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
        for layer in list(obj.data.color_attributes):
            obj.data.color_attributes.remove(layer)

    body = parts["body"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts.values():
        obj.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = "body"
    body.data.name = name + "_body"
    if clips:
        keep_bone_weights(body, mpfb_rig)
    else:
        merge_weights(body, zombie)
    total = triangles(body)
    if total > NEAR_TRIANGLES:
        decimate(body, NEAR_TRIANGLES / total)
    far = body.copy()
    far.data = body.data.copy()
    far.name = "lod_body"
    bpy.context.scene.collection.objects.link(far)
    decimate(far, FAR_TRIANGLES / triangles(far))
    log(name, "near triangles", triangles(body), "far triangles", triangles(far))

    if clips:
        rig = mpfb_rig
        rig.name = name + "_rig"
        rig.data.name = name + "_skeleton"
        if not zombie:
            mixamo.add_grip_bone(rig, style_a.GRIP_UP)
    else:
        rig = make_rig(name, joints, zombie)
        for side, _ in SIDES:
            style_a.LIMBS[side] = tuple(tuple(joints[f"{label}_{side}"]) for label in
                                        ("shoulder", "elbow", "wrist", "hip", "knee", "ankle"))
    for obj in (body, far):
        if zombie:
            paint_zombie(obj, joints)
        elif not clips:
            style_a.add_prone_foot_shape(obj)
        obj.parent = rig
        deform = obj.modifiers.new("Skeleton", "ARMATURE")
        deform.object = rig
    if clips:
        strides = mixamo.retarget(rig, mixamo.ZOMBIE_CLIPS if zombie else mixamo.PERSON_CLIPS, clips)
        log(name, "stride speeds for StyleAModels.PILOT_STRIDE_MPS", {k: round(v, 2) for k, v in strides.items()})
    else:
        style_a.animate(rig, zombie, -5 if zombie else 0, [body], [body])
    return [rig, body, far]


def export(name, objects, directory, zombie):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    result = bpy.ops.export_scene.gltf(filepath=str(directory / (name + ".glb")), export_format="GLB",
                                       use_selection=True, export_texcoords=True, export_animations=True,
                                       export_vertex_color="MATERIAL" if zombie else "NONE",
                                       export_all_vertex_colors=False,
                                       export_image_format="AUTO", export_tangents=False,
                                       export_animation_mode="NLA_TRACKS", export_frame_range=False)
    if result != {"FINISHED"}:
        raise RuntimeError(f"Export failed for {name}: {result}")


def preview(name, objects, directory):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 900, 1100
    scene.render.image_settings.file_format = "PNG"
    scene.world = bpy.data.worlds.new("Ambient")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.55, 0.6, 1)
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(55), 0, math.radians(-35))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.type = "ORTHO"
    scene.collection.objects.link(camera)
    scene.camera = camera
    rig = objects[0]
    objects[2].hide_render = True
    shots = (("front", (0, -6, 0.9), (90, 0, 0), 2.0, None, 0), ("side", (-6, 0, 0.9), (90, 0, -90), 2.0, None, 0),
             ("face", (0.6, -6, 1.6), (90, 0, 6), 0.45, None, 0), ("walk", (-4, -5, 0.9), (90, 0, -38), 2.0, "walk", 6), ("run", (-4, -5, 0.9), (90, 0, -38), 2.2, "run", 6),
             ("hit", (-4, -5, 0.9), (90, 0, -38), 2.2, "hit", 8), ("prone", (-4, -5, 2.5), (60, 0, -38), 2.6, "prone", 0),
             ("act", (-4, -5, 0.9), (90, 0, -38), 2.2, "attack" if "zombie" in name else "swing", 8),
             ("lie", (0, -3, 5), (32, 0, 0), 2.6, "lie", 0), ("far", (0, -6, 0.9), (90, 0, 0), 2.0, None, 0))
    for label, location, rotation, width, clip, frame in shots:
        camera.location = location
        camera.rotation_euler = tuple(math.radians(v) for v in rotation)
        camera.data.ortho_scale = width
        if clip and clip not in bpy.data.actions:
            continue
        rig.animation_data.action = bpy.data.actions[clip] if clip else None
        if clip is None:
            for bone in rig.pose.bones:
                bone.rotation_euler = (0, 0, 0)
                bone.rotation_quaternion = (1, 0, 0, 0)
                bone.location = (0, 0, 0)
        objects[1].hide_render = label == "far"
        objects[2].hide_render = label != "far"
        scene.frame_set(frame)
        scene.render.filepath = str(directory / f"{name}_{label}.png")
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None


def main():
    arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--assets", type=Path, required=True)
    parser.add_argument("--textures", type=Path, required=True)
    parser.add_argument("--mixamo", type=Path)
    parser.add_argument("--check", type=Path, help="with --mixamo: PNG comparing source skeletons and the baked rig")
    parser.add_argument("--preview", type=Path)
    parser.add_argument("--only", default="")
    options = parser.parse_args(arguments)
    output = Path(__file__).resolve().parents[2] / "assets" / "models" / "realpilot"
    output.mkdir(parents=True, exist_ok=True)
    panels = []
    for name in CHARACTERS:
        if options.only and name != options.only:
            continue
        grime = Grime(options.textures)
        objects = build(name, options.assets, grime, options.mixamo)
        export(name, objects, output, CHARACTERS[name]["zombie"])
        if options.check and options.mixamo:
            zombie = CHARACTERS[name]["zombie"]
            objects[2].hide_render = True
            shots = (("walk", 0), ("walk", 40), ("walk", 80)) if zombie else (("swing", 4), ("swing", 10), ("swing", 14))
            panels.extend(mixamo.check(objects[0], mixamo.ZOMBIE_CLIPS if zombie else mixamo.PERSON_CLIPS,
                                       options.mixamo, shots, CHECK_PANEL, name))
            objects[2].hide_render = False
        if options.preview:
            options.preview.mkdir(parents=True, exist_ok=True)
            preview(name, objects, options.preview)
    if panels:
        # Top row: survivor swing. Bottom row: zombie walk. Left figure = downloaded skeleton.
        rows = [np.concatenate(panels[start:start + 3], axis=1) for start in range(0, len(panels), 3)]
        sheet = np.ascontiguousarray(np.concatenate(rows[::-1], axis=0)[:, :1600])
        image = bpy.data.images.new("realpilot_check", sheet.shape[1], sheet.shape[0], alpha=True)
        image.pixels.foreach_set(sheet.ravel())
        image.filepath_raw = str(options.check)
        image.file_format = "PNG"
        image.save()
    log("done")


if __name__ == "__main__":
    main()
