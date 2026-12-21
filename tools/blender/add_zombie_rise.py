"""Append the zombie_rise clip to the finished realistic models.

Run from the repository root:
  blender --background --factory-startup --python-exit-code 1 \
    --python tools/blender/add_zombie_rise.py -- <directory of the Mixamo FBX files>

The existing binary block stays byte for byte; only one animation is added.
The clip starts in the model's own "lie" pose and ends in the first key of its
own "zombie_idle", so the game can switch between them without a jump. The body
lies about 0.9 m behind the actor's origin. That distance is covered while the
source pulls its feet in, so the hips move over the feet instead.
"""
import copy
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import realpilot_mixamo as mixamo  # noqa: E402
import realpilot_people as people  # noqa: E402
from survivor_ground import CLEARANCE, minimum_y, transforms_for  # noqa: E402
from survivor_rig import FORMATS, Glb, smooth  # noqa: E402

FORMATS[5121] = "u1"

CLIP = "zombie_rise"
HIPS = mixamo.bone("Hips")
ROOT = Path("assets/models/realpilot")
PEOPLE = ROOT / "people/person_modular.glb"
# The parts share the grounded clips of the survivor they were cut from.
SURVIVORS = {ROOT / f"survivors/survivor_{sex}.glb": ROOT / f"survivor_parts/parts_{sex}.glb"
             for sex in ("male", "female")}
# Output frames at 30 FPS.
LEAVE_LIE = (0, 12)
OVER_FEET = (37, 61)
REACH_IDLE = (76, 93)
GROUND_PARTS = ("shoes_", "body_", "top_", "bottom_", "hair_crop", "hair_parted")
SHAPES = ("body_muscle1", "body_heavy1")


def tracks(glb, name):
    """Joint rotations and the hip translation of one clip, by node name."""
    clip = next(a for a in glb.doc["animations"] if a["name"] == name)
    rotations, hips = {}, None
    for channel in clip["channels"]:
        node = glb.doc["nodes"][channel["target"]["node"]]["name"]
        values = glb.array(clip["samplers"][channel["sampler"]]["output"]).astype(float)
        if channel["target"]["path"] == "rotation":
            rotations[node] = values
        elif channel["target"]["path"] == "translation" and node == HIPS:
            hips = values
    return rotations, hips


def slerp(a, b, share):
    """Shortest path from each row of `a` to the one quaternion `b`."""
    b = np.where((a @ b)[:, None] < 0, -b, b)
    share = share[:, None]
    angle = np.arccos(np.clip((a*b).sum(1, keepdims=True), 0, 1))
    near = angle < 1e-5
    scale = np.sin(np.where(near, 1, angle))
    out = np.where(near, a+(b-a)*share, (a*np.sin((1-share)*angle)+b*np.sin(share*angle))/scale)
    return out/np.linalg.norm(out, axis=1, keepdims=True)


def ground_surfaces(glb):
    """Bind-pose points that may touch the ground, with the wide body shapes."""
    for mesh in glb.doc["meshes"]:
        if len(glb.doc["meshes"]) > 1 and not mesh["name"].startswith(GROUND_PARTS):
            continue
        names = mesh.get("extras", {}).get("targetNames", [])
        for prim in mesh["primitives"]:
            attrs = prim["attributes"]
            base = glb.array(attrs["POSITION"]).astype(float)
            skin = glb.array(attrs["JOINTS_0"]), glb.array(attrs["WEIGHTS_0"])
            yield base, *skin
            for shape in SHAPES:
                if shape in names:
                    yield base+glb.array(prim["targets"][names.index(shape)]["POSITION"]), *skin


def append(glb, rotations, hips):
    """Add the clip to the document and binary block in memory."""
    doc = glb.doc
    blob = bytearray(glb.blob[:doc["buffers"][0]["byteLength"]])
    nodes = {n["name"]: i for i, n in enumerate(doc["nodes"])}

    def stream(values, kind):
        array = np.ascontiguousarray(values, "<f4")
        if not np.isfinite(array).all():
            raise ValueError("Non-finite rise sampler")
        blob.extend(bytes(-len(blob) % 4))
        accessor = dict(bufferView=len(doc["bufferViews"]), componentType=5126, type=kind, count=len(array))
        if kind == "SCALAR":
            accessor.update(min=[float(array[0])], max=[float(array[-1])])
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(blob), byteLength=array.nbytes))
        doc["accessors"].append(accessor)
        blob.extend(array.tobytes())
        return len(doc["accessors"])-1

    if any(a["name"] == CLIP for a in doc["animations"]):
        raise ValueError("The model already has the rise clip")
    times = stream(np.arange(len(hips))/mixamo.FPS, "SCALAR")
    clip = dict(name=CLIP, channels=[], samplers=[])
    for node, path, values, kind in [*((n, "rotation", v, "VEC4") for n, v in rotations.items()),
                                     (HIPS, "translation", hips, "VEC3")]:
        clip["channels"].append(dict(sampler=len(clip["samplers"]), target=dict(node=nodes[node], path=path)))
        clip["samplers"].append(dict(input=times, output=stream(values, kind)))
    doc["animations"].append(clip)
    doc["buffers"][0]["byteLength"] = len(blob)
    glb.blob = bytes(blob)
    return clip


def fit(glb, raw, raw_hips):
    """Join the retargeted source to this model's own poses and its ground."""
    lie, lie_hips = tracks(glb, "lie")
    idle, idle_hips = tracks(glb, "zombie_idle")
    frame = np.arange(len(raw_hips))
    start, end = 1-smooth(frame, *LEAVE_LIE), smooth(frame, *REACH_IDLE)
    rotations = {}
    for name, values in raw.items():
        values = slerp(slerp(values, lie[name][-1], start), idle[name][0], end)
        # Neighbouring keys stay on the same side for linear interpolation.
        for i in range(1, len(values)):
            if values[i] @ values[i-1] < 0:
                values[i] *= -1
        rotations[name] = values
    over = smooth(frame, *OVER_FEET)[:, None]
    hips = raw_hips+(lie_hips[-1]-raw_hips[0])*(1-over)+(idle_hips[0]-raw_hips[-1])*over
    hips[:, 1] = raw_hips[:, 1]
    trial = copy.copy(glb)
    trial.doc = copy.deepcopy(glb.doc)
    matrices = transforms_for(trial, append(trial, rotations, hips))
    floor = np.min([minimum_y(*surface, matrices) for surface in ground_surfaces(glb)], axis=0)
    hips[:, 1] += CLEARANCE-floor
    hips[:, 1] += (lie_hips[-1, 1]-hips[:, 1])*start
    hips[:, 1] += (idle_hips[0, 1]-hips[:, 1])*end
    return rotations, hips


def main():
    directory = Path(sys.argv[sys.argv.index("--")+1])
    with TemporaryDirectory() as folder:
        baked = Path(folder)/"rise.glb"
        people.add_zombie_clips(PEOPLE, baked, directory, mixamo.RISE_CLIPS)
        source = tracks(Glb(baked), CLIP)
    results = {}
    for path, parts in [(PEOPLE, None), *SURVIVORS.items()]:
        rise = fit(Glb(path), *source)
        for target in filter(None, (path, parts)):
            results[target] = Glb(target)
            append(results[target], *rise)
    # Nothing is written unless every model worked.
    for target, glb in results.items():
        people._write_people(target, glb.doc, glb.blob)
        print("RISE", target, target.stat().st_size, flush=True)


if __name__ == "__main__":
    main()
