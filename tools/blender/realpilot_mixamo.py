"""Mixamo motion for the step 2 pilot characters (used by realpilot_characters.py).

The pilot body carries MPFB's "mixamo" rig (mixamorig:* bones, fingers included).
Its rest pose is first turned into the T-pose of the downloaded clips, then every
clip is copied bone by bone as a world-space rotation away from that rest pose.
The Mixamo FBX files stay outside the repository; only the baked clips are kept
in the exported GLB. See assets/models/realpilot/LICENSES.md.
"""

import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

PREFIX = "mixamorig:"
FPS = 30
HIPS = "Hips"
# Bone -> the child whose joint gives the bone its direction.
CHAIN = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head"}
# Source-only end joints for bones that have no child in the pilot rig.
ENDS = {"Head": "HeadTop_End"}
ORDER = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")
for _side in ("Left", "Right"):
    CHAIN.update({_side + "Shoulder": _side + "Arm", _side + "Arm": _side + "ForeArm",
                  _side + "ForeArm": _side + "Hand", _side + "Hand": _side + "HandMiddle1",
                  _side + "UpLeg": _side + "Leg", _side + "Leg": _side + "Foot",
                  _side + "Foot": _side + "ToeBase"})
    ENDS[_side + "ToeBase"] = _side + "Toe_End"
    ORDER += [_side + part for part in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase")]
    for _finger in FINGERS:
        for _joint in (1, 2):
            CHAIN[f"{_side}Hand{_finger}{_joint}"] = f"{_side}Hand{_finger}{_joint + 1}"
        ENDS[f"{_side}Hand{_finger}3"] = f"{_side}Hand{_finger}4"
        ORDER += [f"{_side}Hand{_finger}{_joint}" for _joint in (1, 2, 3)]

# Game clip name -> source. "map" is (output frame, source frame) points, linear between.
# "pose" bakes one source frame as a two-key pose. "step" thins long clips.
# "travel": "pin" keeps the hips over the start point (the game moves the actor itself);
# "keep" is the share of the travel that stays, "from" the source frame a pose travels from.
# "lift" raises the hips (metres) where the thicker pilot body would sink into the ground.
PERSON_CLIPS = {
    "idle": {"file": "Breathing Idle", "step": 3},
    "walk": {"file": "Male Standard Walk", "stride": True},
    "run": {"file": "Unarmed Run Forward", "stride": True},
    # Contact lands on combat_feel_settings.swing_contact_sec (10 frames at 30 FPS).
    "swing": {"file": "Axe Attack Right To Left", "map": ((0, 12), (10, 28), (21, 62))},
    "hit": {"file": "Hit Reaction"},
    "die": {"file": "Dying Falling Backward", "map": ((0, 1), (54, 55))},
    "lie": {"file": "Dying Falling Backward", "pose": 79},
    "prone": {"file": "Prone Forward", "pose": 1, "lift": 0.045},
    "crawl": {"file": "Prone Forward", "stride": True, "lift": 0.045},
    "crouch_walk": {"file": "Crouch Walk Forward", "stride": True},
    "pickup": {"file": "Pick Up One Hand", "step": 2, "travel": "pin"},
}
# Only the modular rig opts in. Keep the main pilot and zombie sources unchanged.
MODULAR_CLIPS = {**PERSON_CLIPS, "idle": {
    **PERSON_CLIPS["idle"],
    "posture": {"knee": (5.2, 7.8), "source_bend": (17., 38.), "chest": 4., "sway": .2,
                "neck": 9., "head": 1., "arm_out": 2., "wrist_clearance": .296, "sole_offset": .007,
                "refine": {"neck": 4., "head": 0., "back": 4., "down": 1., "clearance": 3.}},
}}
ZOMBIE_CLIPS = {
    "idle": {"file": "Zombie Standing Idle", "step": 2},
    "walk": {"file": "Zombie Walk", "step": 2, "stride": True},
    "run": {"file": "Zombie Running", "stride": True},
    "attack": {"file": "Zombie Swipe Attack", "map": ((0, 10), (11, 32), (22, 58))},
    "hit": {"file": "Zombie Reaction Hit Stumble Back", "map": ((0, 10), (18, 46)), "travel": "pin"},
    # The fall carries the body 1.2 m forward. Half of that keeps the corpse near its tile.
    "die": {"file": "Zombie Dying Forward", "map": ((0, 1), (80, 81)), "travel": "pin", "keep": 0.5},
    "lie": {"file": "Zombie Dying Forward", "pose": 101, "travel": "pin", "keep": 0.5, "from": 1},
    "crawl": {"file": "Zombie Crawl", "step": 2, "stride": True},
    "bite": {"file": "Zombie Biting Ground", "step": 2},
}
# The modular patch measures the lowest posed surface across both bodies.
# Leave a sub-mm margin at contact. Keep the flight phase of the running stride.
MODULAR_ZOMBIE_CLIPS = {
    "zombie_" + name: {**spec, "ground_margin": .0005, "flight": name == "run"}
    for name, spec in ZOMBIE_CLIPS.items()
}
# Blend into the resting limb corrections only after the fall. Angles in degrees.
MODULAR_ZOMBIE_CLIPS["zombie_lie"].update(settle={"Leg": 24., "Arm": 28.})
MODULAR_ZOMBIE_CLIPS["zombie_die"].update(settle={"Leg": 24., "Arm": 28.}, blend=(67, 79))
MODULAR_ZOMBIE_CLIPS["zombie_crawl"].update(settle={"Leg": 16., "Arm": 16.})
# Spread measured relative to the shoulders. Extra clearance near the face in bite.
MODULAR_ZOMBIE_CLIPS["zombie_idle"].update(spread=4.)
MODULAR_ZOMBIE_CLIPS["zombie_die"].update(spread=4., fade=(0, 20))
MODULAR_ZOMBIE_CLIPS["zombie_crawl"].update(spread=4.)
MODULAR_ZOMBIE_CLIPS["zombie_bite"].update(spread=4., face_clearance=(.33, .23, 14.))
# Added to the finished models by add_zombie_rise.py, which also fits both ends.
RISE_CLIPS = {"zombie_rise": {"file": "Zombie Stand Up From Back", "ground_margin": .0005, "flight": False, "spread": 4.}}
PIN_KEEP = 0.12
STANCE_HEIGHT = 0.03


def log(*values):
    print("[realpilot]", *values, flush=True)


def bone(name):
    return PREFIX + name


def load_source(path):
    before = set(bpy.data.objects)
    actions = set(bpy.data.actions)
    if bpy.ops.import_scene.fbx(filepath=str(path)) != {"FINISHED"}:
        raise RuntimeError(f"Could not import {path}")
    made = [obj for obj in bpy.data.objects if obj not in before]
    source = next(obj for obj in made if obj.type == "ARMATURE")
    return source, made, [action for action in bpy.data.actions if action not in actions]


def unload_source(made, actions):
    for obj in made:
        bpy.data.objects.remove(obj, do_unlink=True)
    for action in actions:
        bpy.data.actions.remove(action)


def _rotate_about_head(rig, pose_bone, rotation):
    world = rig.matrix_world @ pose_bone.matrix
    head = world.to_translation()
    turned = Matrix.Translation(head) @ rotation.to_4x4() @ Matrix.Translation(-head) @ world
    pose_bone.matrix = rig.matrix_world.inverted() @ turned
    bpy.context.view_layer.update()


def _head(rig, name):
    return (rig.matrix_world @ rig.pose.bones[bone(name)].matrix).to_translation()


def _rest_head(source, name):
    return source.matrix_world @ source.data.bones[bone(name)].head_local


def match_rest_pose(rig, source):
    """Pose the pilot rig so that every bone points like the clips' T-pose rest."""
    for name in ORDER:
        if bone(name) not in rig.pose.bones or bone(name) not in source.data.bones:
            continue
        pose_bone = rig.pose.bones[bone(name)]
        child = CHAIN.get(name)
        if child and bone(child) in rig.pose.bones:
            current = _head(rig, child) - _head(rig, name)
        else:
            current = (rig.matrix_world @ pose_bone.matrix).to_3x3() @ Vector((0, 1, 0))
        target = child if child and bone(child) in source.data.bones else ENDS.get(name)
        if target is None or bone(target) not in source.data.bones:
            continue
        wanted = _rest_head(source, target) - _rest_head(source, name)
        if current.length < 1e-6 or wanted.length < 1e-6:
            continue
        _rotate_about_head(rig, pose_bone, current.normalized().rotation_difference(wanted.normalized()).to_matrix())
        if name.endswith("Hand"):
            # Roll the palm about the hand axis so the knuckle line matches too.
            side = name[:-4]
            axis = wanted.normalized()
            across = _head(rig, side + "HandIndex1") - _head(rig, side + "HandPinky1")
            goal = _rest_head(source, side + "HandIndex1") - _rest_head(source, side + "HandPinky1")
            across = (across - axis * across.dot(axis)).normalized()
            goal = (goal - axis * goal.dot(axis)).normalized()
            angle = math.atan2(axis.dot(across.cross(goal)), across.dot(goal))
            _rotate_about_head(rig, pose_bone, Matrix.Rotation(angle, 3, axis))


def apply_rest_pose(rig):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for pose_bone in rig.pose.bones:
        pose_bone.rotation_mode = "QUATERNION"


def add_grip_bone(rig, grip_up):
    """StyleAActor attaches the weapon to b_hand_r: a socket in the right palm."""
    hand = rig.data.bones[bone("RightHand")].head_local
    middle = rig.data.bones[bone("RightHandMiddle1")].head_local
    across = rig.data.bones[bone("RightHandIndex1")].head_local - rig.data.bones[bone("RightHandPinky1")].head_local
    normal = (middle - hand).cross(across).normalized()
    if normal.z > 0:
        normal.negate()
    palm = hand.lerp(middle, 0.80) + normal * 0.030
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    socket = rig.data.edit_bones.new("b_hand_r")
    socket.head, socket.tail = palm, palm + grip_up * 0.088
    socket.parent = rig.data.edit_bones[bone("RightHand")]
    socket.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return palm


def _keys(spec, first, last):
    if "pose" in spec:
        return [(0, spec["pose"]), (1, spec["pose"])]
    points = spec.get("map") or ((0, first), (last - first, last))
    step = spec.get("step", 1)
    keys = []
    for (out_a, src_a), (out_b, src_b) in zip(points, points[1:]):
        frames = list(range(out_a, out_b, step)) + [out_b]
        for out in frames:
            if keys and keys[-1][0] >= out:
                continue
            keys.append((out, src_a + (src_b - src_a) * (out - out_a) / (out_b - out_a)))
    return keys


SIDES = ("Left", "Right")
POSTURE_CHAIN = {"Hips": None, "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1",
                 "Neck": "Spine2", "Head": "Neck"}
for _side in SIDES:
    for _parent, _child in zip(("", "UpLeg", "Leg", "Foot"), ("UpLeg", "Leg", "Foot", "ToeBase")):
        POSTURE_CHAIN[_side + _child] = _side + _parent if _parent else HIPS
    POSTURE_CHAIN[_side + "Shoulder"] = "Spine2"
    POSTURE_CHAIN[_side + "Arm"] = _side + "Shoulder"
    POSTURE_CHAIN[_side + "ForeArm"] = _side + "Arm"
    POSTURE_CHAIN[_side + "Hand"] = _side + "ForeArm"

POSTURE_INPUTS = ("ForeArm", "Hand")


def refine_standing(spec, across, turns):
    """Apply the same world-space adjustment to baked 9d and fresh retargets."""
    up = Vector((0, 0, 1))
    for name, angle in (("Neck", spec["neck"]), ("Head", spec["neck"] + spec["head"])):
        turns[name] = Quaternion(across, -math.radians(angle)) @ turns[name]
    for side, sign in zip(SIDES, (1, -1)):
        back = Quaternion(up, sign * math.radians(spec["back"]))
        down = Quaternion(up.cross(across), sign * math.radians(spec["down"]))
        key = side + "Shoulder"
        turns[key] = back @ down @ turns[key]
        # Offset the sleeves from the ribs without dragging the hands backwards.
        arm = side + "Arm"
        turns[arm] = Quaternion(across.cross(up), sign * math.radians(spec["clearance"])) @ turns[arm]


def standing_pose(spec, rest, pose, anchors):
    """Return corrected world rotations and pelvis, in metres with Z up.
    rest and pose map each joint to its world point and orientation.
    """
    root, pelvis = pose[HIPS]
    origin = anchors.setdefault(HIPS, root.copy())
    centre = origin.lerp(root, spec["sway"])
    up = Vector((0, 0, 1))
    across = pose["LeftUpLeg"][0] - pose["RightUpLeg"][0]
    across.z = 0
    across.normalize()
    legs = []
    for side in SIDES:
        thigh, shin, foot = (side + suffix for suffix in ("UpLeg", "Leg", "Foot"))
        hip, knee, ankle = (pose[k][0] for k in (thigh, shin, foot))
        upper, lower = knee - hip, ankle - knee
        if side not in anchors:
            target = ankle.copy()
            # One skeleton serves boots and sneakers. Centre their sole height spread.
            target.z = rest[foot][0].z - spec["sole_offset"]
            turn = pose[foot][1] @ rest[foot][1].inverted()
            forward = turn @ Vector((0, -1, 0))
            anchors[side] = target, Quaternion(up, math.atan2(forward.x, -forward.y))
        target, yaw = anchors[side]
        low, high = spec["source_bend"]
        weight = min(1., max(0., (math.degrees(upper.angle(lower)) - low) / (high - low)))
        a, b = spec["knee"]
        bend = math.radians(a + weight * (b - a))
        span = math.sqrt(upper.length_squared + lower.length_squared +
                         2 * upper.length * lower.length * math.cos(bend))
        legs.append((side, hip - root, upper, lower, target, yaw, span))

    # Solve pelvis roll and height together so both leg lengths reach fixed ankles.
    roll = Quaternion()
    for _ in range(4):
        heights = []
        for _, offset, _, _, target, _, span in legs:
            delta = target - (roll @ offset)
            heights.append(delta.z + math.sqrt(span**2 - (delta.x-centre.x)**2 - (delta.y-centre.y)**2))
        roll = Quaternion(across.cross(up), (heights[0]-heights[1]) / (legs[0][1]-legs[1][1]).length) @ roll
    point = Vector((centre.x, centre.y, sum(heights)/2))
    result = {HIPS: roll @ pelvis, "Spine": pose["Spine"][1]}
    for side, offset, upper, lower, target, yaw, span in legs:
        axis = (target - point - roll @ offset).normalized()
        # Keep the knee facing its planted foot during lateral weight shifts.
        forward = yaw @ Vector((0, -1, 0))
        pole = (forward - axis * forward.dot(axis)).normalized()
        along = (span**2 + upper.length_squared - lower.length_squared) / (2 * span)
        first = axis * along + pole * math.sqrt(max(0., upper.length_squared - along**2))
        for part, old, new in (("UpLeg", upper, first), ("Leg", lower, axis * span - first)):
            name = side + part
            # A planted shoe also has shin weights. Don't twist it as the hips sway.
            rotation = pose[name][1]
            if part == "Leg":
                old, rotation = anchors.setdefault(name, (old, rotation))
            result[name] = old.rotation_difference(new) @ rotation
        for part in ("Foot", "ToeBase"):
            name = side + part
            result[name] = yaw @ rest[name][1]

    chest = spec["chest"]
    for name, angle in (("Spine1", chest/2), ("Spine2", chest), ("Neck", chest + spec["neck"]),
                        ("Head", chest + spec["neck"] + spec["head"])):
        result[name] = Quaternion(across, -math.radians(angle)) @ pose[name][1]
    for side, sign in zip(SIDES, (1, -1)):
        extension = Quaternion(across, -math.radians(chest))
        result[side+"Shoulder"] = extension @ pose[side+"Shoulder"][1]
        # Let arms hang under gravity instead of swinging back with the rib cage.
        shoulder = pose[side+"Arm"][0]
        reach = pose[side+"Hand"][0] - shoulder
        pivot = pose["Spine2"][0]
        arm = pivot - root + extension @ (shoulder - pivot)
        angle = math.radians(spec["arm_out"])
        # Limit inward swing only when the wrist approaches the widest jacket.
        for _ in range(3):
            swing = Quaternion(across.cross(up), sign * angle)
            wrist = swing @ reach
            gap = spec["wrist_clearance"] - sign * across.dot(arm + wrist)
            if gap <= 0:
                break
            angle += gap / -wrist.z
        result[side+"Arm"] = swing @ pose[side+"Arm"][1]
    refine_standing(spec["refine"], across, result)
    return point, result


def _bake_standing(rig, spec, last):
    """Sample the original interpolated action before inserting any corrected keys."""
    bones = {k: rig.data.bones[bone(k)] for k in POSTURE_CHAIN}
    rest = {k: (b.head_local.copy(), b.matrix_local.to_quaternion()) for k,b in bones.items()}
    tracks = {k: rig.pose.bones[bone(k)] for k in bones}
    anchors, frames = {}, []
    for frame in range(last + 1):
        bpy.context.scene.frame_set(frame)
        pose = {k: (p.head.copy(), p.matrix.to_quaternion()) for k,p in tracks.items()}
        frames.append(standing_pose(spec, rest, pose, anchors))
    previous = {}
    for frame, (point, rotations) in enumerate(frames):
        for k, parent in POSTURE_CHAIN.items():
            if k.endswith(POSTURE_INPUTS):
                continue
            q = rest[k][1].inverted()
            if parent:
                q = q @ rest[parent][1] @ rotations[parent].inverted()
            q = q @ rotations[k]
            if k in previous and previous[k].dot(q) < 0:
                q.negate()
            previous[k] = q
            tracks[k].rotation_quaternion = q
            tracks[k].keyframe_insert(data_path="rotation_quaternion", frame=frame)
        tracks[HIPS].location = rest[HIPS][1].inverted() @ (point - rest[HIPS][0])
        tracks[HIPS].keyframe_insert(data_path="location", frame=frame)


def retarget(rig, clips, directory):
    """Bake each clip onto the rig as a muted NLA track. Returns stride speeds in m/s."""
    scene = bpy.context.scene
    scene.render.fps = FPS
    data = rig.animation_data_create()
    rest = {b.name: b.matrix_local.to_quaternion() for b in rig.data.bones}
    parents = {b.name: b.parent.name if b.parent else None for b in rig.data.bones}
    ordered = [b.name for b in rig.data.bones]  # parents come first
    hips = bone(HIPS)
    hips_rest = rig.data.bones[hips].head_local.copy()
    hips_frame = rest[hips].inverted()
    strides = {}
    for clip, spec in clips.items():
        source, made, actions = load_source(directory / (spec["file"] + ".fbx"))
        first, last = (int(round(v)) for v in source.animation_data.action.frame_range)
        source_rest = {b.name: (source.matrix_world @ b.matrix_local).to_quaternion() for b in source.data.bones}
        scale = hips_rest.z / (source.matrix_world @ source.data.bones[hips].head_local).z
        action = bpy.data.actions.new(clip)
        keys = _keys(spec, first, last)
        origin = None
        if "from" in spec:
            scene.frame_set(spec["from"])
            origin = (source.matrix_world @ source.pose.bones[hips].matrix).to_translation() * scale
        samples = []
        for out, src in keys:
            whole = int(math.floor(src))
            scene.frame_set(whole, subframe=src - whole)
            world = {}
            for name in ordered:
                if name in source.pose.bones:
                    pose = (source.matrix_world @ source.pose.bones[name].matrix).to_quaternion()
                    world[name] = (pose @ source_rest[name].inverted()) @ rest[name]
                elif parents[name] is None:
                    world[name] = rest[name].copy()
                else:
                    world[name] = world[parents[name]] @ (rest[parents[name]].inverted() @ rest[name])
            basis = {}
            for name in ordered:
                parent = parents[name]
                if parent is None:
                    basis[name] = rest[name].inverted() @ world[name]
                else:
                    local = rest[parent].inverted() @ rest[name]
                    basis[name] = local.inverted() @ (world[parent].inverted() @ world[name])
            point = (source.matrix_world @ source.pose.bones[hips].matrix).to_translation() * scale
            feet = [(source.matrix_world @ source.pose.bones[bone(side + "Foot")].matrix).to_translation() * scale
                    for side in ("Left", "Right")]
            samples.append((out, basis, point, feet))
        unload_source(made, actions)
        start = samples[0][2].copy()
        if "from" in spec:
            start = origin
        previous = {}
        data.action = action
        for out, basis, point, _ in samples:
            if spec.get("travel") == "pin":
                keep = spec.get("keep", PIN_KEEP)
                point = Vector((start.x + (point.x - start.x) * keep, start.y + (point.y - start.y) * keep, point.z))
            for name in ordered:
                if name not in basis or name not in rig.pose.bones or not name.startswith(PREFIX):
                    continue
                pose_bone = rig.pose.bones[name]
                turn = basis[name]
                if name in previous and turn.dot(previous[name]) < 0:
                    turn = Quaternion((-turn.w, -turn.x, -turn.y, -turn.z))
                previous[name] = turn
                pose_bone.rotation_quaternion = turn
                pose_bone.keyframe_insert(data_path="rotation_quaternion", frame=out)
            root = rig.pose.bones[hips]
            root.location = hips_frame @ (point + Vector((0, 0, spec.get("lift", 0.0))) - hips_rest)
            root.keyframe_insert(data_path="location", frame=out)
        if spec.get("posture"):
            _bake_standing(rig, spec["posture"], samples[-1][0])
        data.action = None
        track = data.nla_tracks.new()
        track.name = clip
        track.strips.new(clip, 0, action)
        track.mute = True
        seconds = (samples[-1][0] - samples[0][0]) / FPS
        if spec.get("stride"):
            # A foot on the ground slides back under the hips at the clip's travel speed.
            speeds = []
            for foot in (0, 1):
                floor = min(sample[3][foot].z for sample in samples) + STANCE_HEIGHT
                for (out_a, _, _, a), (out_b, _, _, b) in zip(samples, samples[1:]):
                    if a[foot].z <= floor and b[foot].z <= floor:
                        speeds.append(abs(b[foot].y - a[foot].y) * FPS / (out_b - out_a))
            strides[clip] = sum(speeds) / max(1, len(speeds))
        log("clip", clip, "<-", spec["file"], "keys", len(samples), "seconds", round(seconds, 3),
            "stride m/s", round(strides.get(clip, 0.0), 2))
    for pose_bone in rig.pose.bones:
        pose_bone.rotation_quaternion = (1, 0, 0, 0)
        pose_bone.location = (0, 0, 0)
    return strides


def _source_frame(spec, first, last, out):
    keys = _keys(spec, first, last)
    for (out_a, src_a), (out_b, src_b) in zip(keys, keys[1:]):
        if out_a <= out <= out_b:
            return src_a + (src_b - src_a) * (out - out_a) / max(1e-6, out_b - out_a)
    return keys[-1][1]


def check(rig, clips, directory, shots, panel, label):
    """Compare the downloaded skeleton with the baked rig at the same moments.

    Returns one rendered panel (numpy RGBA, bottom row first) per shot: the source
    joints as an orange stick figure on the left, the pilot on the right. Logs the
    largest angle between matching bone directions.
    """
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = panel
    scene.render.image_settings.file_format = "PNG"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Check")
        scene.world.use_nodes = True
        scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.55, 0.6, 1)
        sun = bpy.data.objects.new("CheckSun", bpy.data.lights.new("CheckSun", "SUN"))
        sun.data.energy = 3.0
        sun.rotation_euler = (math.radians(55), 0, math.radians(-35))
        scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("CheckCamera", bpy.data.cameras.new("CheckCamera"))
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 2.75
    camera.location = (-3.2, -6.0, 0.95)
    camera.rotation_euler = (math.radians(90), 0, math.radians(-28))
    scene.collection.objects.link(camera)
    scene.camera = camera
    ink = bpy.data.materials.new("CheckStick")
    ink.diffuse_color = (1.0, 0.45, 0.05, 1)
    ink.use_nodes = True
    ink.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (1.0, 0.45, 0.05, 1)
    hips = bone(HIPS)
    panels = []
    for clip, out in shots:
        spec = clips[clip]
        source, made, actions = load_source(directory / (spec["file"] + ".fbx"))
        first, last = (int(round(v)) for v in source.animation_data.action.frame_range)
        src = _source_frame(spec, first, last, out)
        whole = int(math.floor(src))
        scene.frame_set(whole, subframe=src - whole)
        scale = rig.data.bones[hips].head_local.z / (source.matrix_world @ source.data.bones[hips].head_local).z
        names = [b.name for b in source.data.bones]
        points = {n: (source.matrix_world @ source.pose.bones[n].matrix).to_translation() * scale for n in names}
        centre = points[hips].copy()
        edges = [(names.index(b.parent.name), names.index(b.name)) for b in source.data.bones if b.parent]
        unload_source(made, actions)
        rig.animation_data.action = bpy.data.actions[clip]
        scene.frame_set(out)
        bpy.context.view_layer.update()
        placed = (rig.matrix_world @ rig.pose.bones[hips].matrix).to_translation()
        worst = (0.0, "")
        for name, child in CHAIN.items():
            if bone(name) not in rig.pose.bones or bone(child) not in rig.pose.bones or bone(child) not in points:
                continue
            want = points[bone(child)] - points[bone(name)]
            have = _head(rig, child) - _head(rig, name)
            if want.length > 1e-5 and have.length > 1e-5:
                worst = max(worst, (math.degrees(want.angle(have)), name))
        log("check", label, clip, "frame", out, "source frame", round(src, 2),
            "largest bone direction error deg", round(worst[0], 2), worst[1])
        # Both figures stand on the same spot, shifted apart sideways along the view.
        side = Vector((0.62, 0.33, 0))
        stick_mesh = bpy.data.meshes.new("CheckStick")
        offset = Vector((placed.x - centre.x, placed.y - centre.y, 0)) - side
        stick_mesh.from_pydata([tuple(points[n] + offset) for n in names], edges, [])
        stick = bpy.data.objects.new("CheckStick", stick_mesh)
        scene.collection.objects.link(stick)
        skin = stick.modifiers.new("Skin", "SKIN")
        for vertex in stick_mesh.skin_vertices[0].data:
            vertex.radius = (0.016, 0.016)
        stick_mesh.materials.append(ink)
        rig.location = side
        camera.location = (-3.2 + placed.x, -6.0 + placed.y, 0.95)
        scene.render.filepath = str(directory.parent / "_realpilot_check.png")
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(scene.render.filepath)
        pixels = np.empty(panel[0] * panel[1] * 4, np.float32)
        image.pixels.foreach_get(pixels)
        panels.append(pixels.reshape(panel[1], panel[0], 4).copy())
        bpy.data.images.remove(image)
        bpy.data.objects.remove(stick, do_unlink=True)
        rig.location = (0, 0, 0)
    rig.animation_data.action = None
    bpy.data.objects.remove(camera, do_unlink=True)
    return panels
