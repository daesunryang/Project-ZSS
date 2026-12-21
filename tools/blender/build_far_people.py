"""Build the light far model of the realistic generic zombies.

Run from the repository root:
  blender --background --factory-startup --python-exit-code 1 \
    --python tools/blender/build_far_people.py

Reads person_modular.glb and its textures. Writes, next to it:
  person_modular_far.glb         one skinned mesh per sex (far__m, far__f) with
                                 every part in it, on the same skeleton
  person_modular_far_layers.png  the textures it uses as one grid of layers

UV2.x is the part index (PARTS), UV2.y the texture layer (LAYERS). The game
folds the parts away that a zombie does not wear. Brows, glasses and masks are
left out: they are smaller than a pixel where this model is shown.
"""
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from survivor_rig import FORMATS, Glb, Writer, unit  # noqa: E402

FORMATS.update({5121: "u1", 5125: "<u4"})

ROOT = Path("assets/models/realpilot/people")
SOURCE = ROOT / "person_modular.glb"
# Part name without the sex suffix -> triangles to keep. The order is the part
# index in UV2.x: the game has the same list.
PARTS = {
    "body_ankle": 24, "body_collar": 50, "body_foot": 30, "body_forearm": 260,
    "body_shin": 90, "body_thigh": 60, "body_torso": 80, "body_waist": 6,
    "body_head": 330, "body_headaged": 330,
    "top_jacket": 380, "top_hoodie": 340, "top_tee": 260,
    "bottom_pants": 260, "bottom_shorts": 150,
    "shoes_boots": 130, "shoes_sneakers": 130,
    "hair_short": 170, "hair_buzz": 110, "hair_long": 220, "hair_crop": 170,
    "hair_parted": 170, "hair_afro": 200,
    "beard_full": 60, "beard_mustache": 16, "beard_goatee": 40,
}
EYE_TRIANGLES = 24
WOUNDED = ("skin", "jacket", "pants", "shoes")
LAYERS = (["skin", "skin_aged", "jacket", "pants", "shoes", "hair", "brow", "eye"]
          + [f"{pattern}_{atlas}" for pattern in "abc" for atlas in WOUNDED])
GRID = (4, 5)
CELL = 256


def texture(name):
    """Straight sRGB pixels, top row first."""
    file = {"skin_aged": "person_modular_skin_aged_albedo.jpg",
            "eye": "person_modular_zombie_eye_albedo.jpg"}.get(name)
    if file is None:
        file = (f"person_modular_zombie_{name}_albedo.png" if name[1] == "_"
                else f"person_modular_tex_{name}_albedo" + (".png" if name in ("hair", "brow") else ".jpg"))
    image = bpy.data.images.load(str((ROOT / file).resolve()))
    image.colorspace_settings.name = "Non-Color"
    pixels = np.empty(len(image.pixels), np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(image.size[1], image.size[0], 4)[::-1].astype(float)


def linear(c):
    return np.where(c <= .04045, c/12.92, ((c+.055)/1.055)**2.4)


def srgb(c):
    return np.where(c <= .0031308, c*12.92, 1.055*np.maximum(c, 0)**(1/2.4)-.055)


def layer(name):
    """One cell. Wounds hold colour*alpha so that filtering stays correct."""
    pixels = texture(name)
    colour, alpha = linear(pixels[..., :3]), pixels[..., 3:]
    step = len(pixels)//CELL
    mixed, cover = [a.reshape(CELL, step, CELL, step, -1).mean((1, 3)) for a in (colour*alpha, alpha)]
    if name[1] != "_":
        # Strand maps are empty between the strands, the shell has no holes: fill
        # from ever wider surroundings, so that each style keeps its brightness.
        size = 1
        while cover.min() < .999 and size < CELL:
            size *= 2
            wide, share = [np.repeat(np.repeat(a.reshape(CELL//size, size, CELL//size, size, -1).mean((1, 3)), size, 0), size, 1)
                           for a in (mixed, cover)]
            mixed, cover = mixed+(1-cover)*wide, cover+(1-cover)*share
        mixed, cover = mixed/cover, np.ones_like(cover)
    return np.concatenate([srgb(mixed), cover], 2)


def write_layers(path):
    sheet = np.zeros((GRID[1]*CELL, GRID[0]*CELL, 4))
    for index, name in enumerate(LAYERS):
        row, column = divmod(index, GRID[0])
        sheet[row*CELL:(row+1)*CELL, column*CELL:(column+1)*CELL] = layer(name)
    image = bpy.data.images.new("layers", GRID[0]*CELL, GRID[1]*CELL, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.clip(sheet[::-1], 0, 1).astype(np.float32).ravel())
    image.filepath_raw = str(path.resolve())
    image.file_format = "PNG"
    image.save()


def offsets(glb, index):
    """A morph target. The source stores most of them sparse."""
    accessor = glb.doc["accessors"][index]
    if "sparse" not in accessor:
        return glb.array(index).astype(float)
    sparse, out = accessor["sparse"], np.zeros((accessor["count"], 3))
    rows = np.frombuffer(glb.view(sparse["indices"]["bufferView"]), FORMATS[sparse["indices"]["componentType"]],
                         sparse["count"], sparse["indices"].get("byteOffset", 0))
    out[rows] = np.frombuffer(glb.view(sparse["values"]["bufferView"]), "<f4", sparse["count"]*3,
                              sparse["values"].get("byteOffset", 0)).reshape(-1, 3)
    return out


class Surface:
    """One primitive of the source: geometry, skin weights per bone, morphs."""

    def __init__(self, glb, mesh, prim):
        attrs = prim["attributes"]
        self.points = glb.array(attrs["POSITION"]).astype(float)
        self.uv = glb.array(attrs["TEXCOORD_0"]).astype(float)
        self.triangles = glb.array(prim["indices"]).astype(int).reshape(-1, 3)
        joints, weights = glb.array(attrs["JOINTS_0"]).astype(int), glb.array(attrs["WEIGHTS_0"]).astype(float)
        self.weights = np.zeros((len(self.points), len(glb.doc["skins"][0]["joints"])))
        np.add.at(self.weights, (np.arange(len(joints))[:, None], joints), weights)
        moved = dict(zip(mesh["extras"]["targetNames"], prim["targets"]))
        self.shapes = [offsets(glb, moved[key]["POSITION"]) if key in moved else np.zeros_like(self.points)
                       for key in KEYS]
        self.tree = BVHTree.FromPolygons(self.points.tolist(), self.triangles.tolist())

    def at(self, points):
        """Weights, morph offsets and UV of the closest places on the surface."""
        corners, shares = [], []
        for point in points:
            hit, _, index, _ = self.tree.find_nearest(Vector(point))
            a, b, c = self.points[self.triangles[index]]
            edges = np.stack([b-a, c-a], 1)
            s, t = np.linalg.lstsq(edges, np.array(hit)-a, rcond=None)[0]
            share = np.clip([1-s-t, s, t], 0, 1)
            corners.append(self.triangles[index])
            shares.append(share/share.sum())
        corners, shares = np.array(corners), np.array(shares)[..., None]
        weights, uv, *shapes = [(values[corners]*shares).sum(1) for values in (self.weights, self.uv, *self.shapes)]
        return weights, uv, shapes


def decimated(points, uv, triangles, target):
    """Collapsed mesh as vertices (split only at UV seams), UV and triangles."""
    places, weld = np.unique(points.round(6), axis=0, return_inverse=True)
    faces = weld.reshape(-1)[triangles]
    keep = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    faces, triangles = faces[keep], triangles[keep]
    mesh = bpy.data.meshes.new("part")
    mesh.from_pydata(places.tolist(), [], faces.tolist())
    mesh.uv_layers.new().data.foreach_set("uv", uv[triangles].ravel())
    obj = bpy.data.objects.new("part", mesh)
    bpy.context.scene.collection.objects.link(obj)
    if len(faces) > target:
        modifier = obj.modifiers.new("light", "DECIMATE")
        modifier.ratio = target/len(faces)
        modifier.use_collapse_triangulate = True
    work = bmesh.new()
    work.from_object(obj, bpy.context.evaluated_depsgraph_get())
    bmesh.ops.triangulate(work, faces=work.faces)
    channel = work.loops.layers.uv.active
    corners = np.array([[*l.vert.co, *l[channel].uv] for f in work.faces for l in f.loops])
    work.free()
    bpy.data.objects.remove(obj)
    unique, index = np.unique(corners.round(6), axis=0, return_inverse=True)
    return unique[:, :3], unique[:, 3:], index.reshape(-1, 3)


def shell(surface, alpha, centre):
    """Hull of a strand model: the farthest visible strand in each direction
    from the middle of the head, open where there is none."""
    rng, amount = np.random.default_rng(1), 60000
    tri = surface.points[surface.triangles]
    area = np.linalg.norm(np.cross(tri[:, 1]-tri[:, 0], tri[:, 2]-tri[:, 0]), axis=1)
    pick = rng.choice(len(tri), amount, p=area/area.sum())
    a, b = np.sqrt(rng.random(amount)), rng.random(amount)
    share = np.stack([1-a, a*(1-b), a*b], 1)[..., None]
    points = (tri[pick]*share).sum(1)
    uv = (surface.uv[surface.triangles[pick]]*share).sum(1)
    size = len(alpha)
    seen = alpha[(uv[:, 1]*size).astype(int) % size, (uv[:, 0]*size).astype(int) % size] > .45
    points = points[seen]-centre
    ball = bmesh.new()
    bmesh.ops.create_icosphere(ball, subdivisions=4, radius=1)
    ball.verts.ensure_lookup_table()
    ways = np.array([v.co for v in ball.verts])
    faces = np.array([[v.index for v in f.verts] for f in ball.faces])
    links = [[e.other_vert(v).index for e in v.link_edges] for v in ball.verts]
    ball.free()
    radius = np.linalg.norm(points, axis=1)
    owner = np.concatenate([(chunk @ ways.T).argmax(1) for chunk in np.array_split(points/radius[:, None], 30)])
    reach = np.zeros(len(ways))
    np.maximum.at(reach, owner, radius)
    # Close the gaps between strands, then take the spikes off.
    found = reach > 0
    for index in np.where(~found)[0]:
        around = [reach[j] for j in links[index] if found[j]]
        if len(around) >= 4:
            reach[index] = np.mean(around)
    known = reach > 0
    even = reach.copy()
    for index in np.where(known)[0]:
        even[index] = np.mean([reach[index]]+[reach[j] for j in links[index] if known[j]])
    return centre+ways*even[:, None], faces[known[faces].all(1)]


def normals(points, triangles):
    """Smooth over UV seams: same place, same normal."""
    tri = points[triangles]
    face = np.cross(tri[:, 1]-tri[:, 0], tri[:, 2]-tri[:, 0])
    _, weld = np.unique(points.round(5), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    total = np.zeros((weld.max()+1, 3))
    np.add.at(total, weld[triangles].ravel(), np.repeat(face, 3, 0))
    return unit(total[weld])


def build(glb, sex, alphas):
    meshes = {m["name"]: m for m in glb.doc["meshes"]}
    head = glb.array(meshes[f"body_head__{sex}"]["primitives"][0]["attributes"]["POSITION"])
    top = head[:, 1].max()
    centre = np.array([0, top-.115, head[head[:, 1] > top-.2][:, 2].mean()])
    out, base = {k: [] for k in ("points", "normals", "uv", "uv2", "weights", "triangles")}, 0
    moved = [[] for _ in KEYS]
    for index, (part, target) in enumerate(PARTS.items()):
        mesh = meshes.get(f"{part}__{sex}")
        if mesh is None:
            continue
        for prim in mesh["primitives"]:
            name = glb.doc["materials"][prim["material"]]["name"]
            surface = Surface(glb, mesh, prim)
            if name in alphas:
                points, triangles = shell(surface, alphas[name], centre)
                points, uv, triangles = decimated(points, surface.at(points)[1], triangles, target)
            else:
                points, uv, triangles = decimated(surface.points, surface.uv, surface.triangles,
                                                  EYE_TRIANGLES if name == "eye" else target)
            weights, _, shapes = surface.at(points)
            for key, shape in enumerate(shapes):
                moved[key].append(shape)
            for key, values in (("points", points), ("normals", normals(points, triangles)), ("uv", uv),
                                ("uv2", np.tile([index, LAYERS.index(name)], (len(points), 1))),
                                ("weights", weights), ("triangles", triangles+base)):
                out[key].append(values)
            base += len(points)
            print(f"  {part}__{sex} {name}: {len(surface.triangles)} -> {len(triangles)} triangles, {len(points)} vertices")
    return {k: np.concatenate(v) for k, v in out.items()}, [np.concatenate(s) for s in moved]


def four(weights):
    joints = np.argsort(-weights, 1)[:, :4]
    values = np.take_along_axis(weights, joints, 1)
    return joints, values/values.sum(1, keepdims=True)


def write(glb, sexes, path):
    """The skeleton and skin of the source with only the new meshes."""
    writer, source = Writer(), glb.doc
    gone = {i for i, n in enumerate(source["nodes"]) if "mesh" in n}
    kept = [i for i in range(len(source["nodes"])) if i not in gone]
    new = {old: i for i, old in enumerate(kept)}
    parent = next((new[i] for i, n in enumerate(source["nodes"]) if gone & set(n.get("children", []))), None)
    nodes = []
    for old in kept:
        node = {k: v for k, v in source["nodes"][old].items() if k != "children"}
        children = [new[c] for c in source["nodes"][old].get("children", []) if c in new]
        nodes.append(node | ({"children": children} if children else {}))
    skin = source["skins"][0]
    doc = writer.doc
    doc["skins"] = [{"joints": [new[j] for j in skin["joints"]],
                     "inverseBindMatrices": writer.add(glb.array(skin["inverseBindMatrices"]), "MAT4")}]
    if "skeleton" in skin:
        doc["skins"][0]["skeleton"] = new[skin["skeleton"]]
    doc["materials"], doc["meshes"] = [{"name": "far", "doubleSided": True}], []
    roots = [new[i] for i in source["scenes"][source.get("scene", 0)]["nodes"] if i in new]
    for sex, (data, shapes) in sexes.items():
        joints, weights = four(data["weights"])
        attrs = {"POSITION": writer.add(data["points"], "VEC3", bounds=True, target=34962),
                 "NORMAL": writer.add(data["normals"], "VEC3", target=34962),
                 "TEXCOORD_0": writer.add(data["uv"], "VEC2", target=34962),
                 "TEXCOORD_1": writer.add(data["uv2"], "VEC2", target=34962),
                 "JOINTS_0": writer.add(joints, "VEC4", 5123, target=34962),
                 "WEIGHTS_0": writer.add(weights, "VEC4", target=34962)}
        # Normal offsets stay out: too small to see this far away.
        targets = [{"POSITION": writer.add(s, "VEC3", bounds=True, target=34962)} for s in shapes]
        nodes.append({"name": f"far__{sex}", "mesh": len(doc["meshes"]), "skin": 0})
        doc["meshes"].append({"name": f"far__{sex}", "extras": {"targetNames": KEYS}, "weights": [0.0]*len(KEYS),
                              "primitives": [{"attributes": attrs, "material": 0, "targets": targets,
                                              "indices": writer.add(data["triangles"], "SCALAR", 5125, target=34963)}]})
        (roots if parent is None else nodes[parent].setdefault("children", [])).append(len(nodes)-1)
    doc["nodes"], doc["scenes"], doc["scene"] = nodes, [{"nodes": roots}], 0
    writer.save(path)


bpy.ops.wm.read_factory_settings(use_empty=True)
people = Glb(SOURCE)
KEYS = max((m["extras"]["targetNames"] for m in people.doc["meshes"]), key=len)
write_layers(ROOT / "person_modular_far_layers.png")
strands = {name: texture(name)[..., 3] for name in ("hair", "brow")}
models = {sex: build(people, sex, strands) for sex in ("m", "f")}
write(people, models, ROOT / "person_modular_far.glb")
for sex, (data, _) in models.items():
    print(f"far__{sex}: {len(data['triangles'])} triangles, {len(data['points'])} vertices")
print("shapes", KEYS)
